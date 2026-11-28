#!/usr/bin/env node
// Turns a question batch (JSON) into SQL that saves each question through
// public.admin_save_question, the same server function the dashboard uses,
// so every question passes the same per-format checks.
//
// Usage (repo root):
//   node content/questions/import.js content/questions/batch-01.json > /tmp/batch.sql
//   supabase db query --remote --yes -f /tmp/batch.sql
//   add --check to end with a forced error: validates everything, saves nothing.
//
// Batch format (see README.md): {"c": "تصنيف/فئة", "f": format, "l": level,
// "q": prompt, "a": answers, "m"?: [mode keys], "n"?: media note}
// An answer is "text|alias|alias"; in multiple choice the correct one starts with "*".
// Questions already in the same category with the same text are skipped.
'use strict';
const fs = require('fs');

const [, , file, flag] = process.argv;
if (!file) {
  console.error('usage: node import.js <batch.json> [--check]');
  process.exit(2);
}
const batch = JSON.parse(fs.readFileSync(file, 'utf8'));

// Which modes take a format by default (a question may override with "m").
const defaultModes = {
  top_ten: ['quick', 'by_format', 'board'],
  order: ['quick', 'by_format', 'board'],
  mcq: ['quick', 'by_format', 'board'],
  typed: ['quick', 'by_format', 'board'],
  bluff: ['quick', 'by_format'],
};

let tag = 0;
// Dollar-quoted literal with a tag that cannot appear in the text.
function lit(text) {
  const t = `q${tag++}x`;
  if (String(text).includes(`$${t}$`)) throw new Error('quote tag collision');
  return `$${t}$${text}$${t}$`;
}

function answers(q) {
  return q.a.map((raw) => {
    const correct = raw.startsWith('*');
    const [text, ...aliases] = (correct ? raw.slice(1) : raw).split('|').map((s) => s.trim());
    return {
      text,
      aliases: aliases.filter(Boolean),
      is_correct: q.f === 'mcq' ? correct : true,
    };
  });
}

const problems = [];
const lines = ['begin;', 'create temp table import_log(prompt text, saved boolean);'];
for (const [i, q] of batch.questions.entries()) {
  const [group, category] = q.c.split('/');
  if (!group || !category || !q.f || !q.q || !Array.isArray(q.a)) {
    problems.push(`#${i + 1}: missing c/f/q/a`);
    continue;
  }
  const modes = q.m || defaultModes[q.f];
  if (!modes) {
    problems.push(`#${i + 1}: unknown format ${q.f}`);
    continue;
  }
  const catSql =
    `(select c.id from public.question_categories c join public.question_groups g on g.id = c.group_id ` +
    `where g.mode_id is null and g.name ->> 'ar' = ${lit(group)} and c.name ->> 'ar' = ${lit(category)})`;
  const prompt = lit(q.q);
  lines.push(
    `do $do$ declare cat uuid := ${catSql}; begin`,
    `  if cat is null then raise exception 'category not found: %', ${lit(q.c)}; end if;`,
    `  if exists (select 1 from public.questions where category_id = cat and prompt = ${prompt}) then`,
    `    insert into import_log values (${prompt}, false);`,
    `  else`,
    `    perform public.admin_save_question(jsonb_build_object(`,
    `      'category_id', cat, 'format_key', ${lit(q.f)}, 'level', ${Number(q.l) || 1},`,
    `      'prompt', ${prompt}, 'media_note', ${lit(q.n || '')},`,
    `      'mode_ids', (select jsonb_agg(id) from public.game_modes where key = any (array[${modes.map(lit).join(', ')}])),`,
    `      'answers', ${lit(JSON.stringify(answers(q)))}::jsonb));`,
    `    insert into import_log values (${prompt}, true);`,
    `  end if;`,
    `end $do$;`,
  );
}
if (problems.length) {
  console.error(problems.join('\n'));
  process.exit(1);
}
// Last statement: report (and, with --check, abort so nothing is kept).
const newCount = '(select count(*) from import_log where saved)';
const skipped = '(select count(*) from import_log where not saved)';
if (flag === '--check') {
  lines.push(
    `do $r$ begin raise exception 'CHECK OK new=% skipped=% (nothing saved)', ${newCount}, ${skipped}; end $r$;`,
  );
} else {
  // The temp table outlives the commit, so the report can follow it.
  lines.push('commit;', `select ${newCount} as new, ${skipped} as skipped;`);
}
process.stdout.write(lines.join('\n') + '\n');
