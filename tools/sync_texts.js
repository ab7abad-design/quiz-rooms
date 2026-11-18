#!/usr/bin/env node
// Adds the app's default texts (app/assets/texts/<locale>.json) to the
// dashboard's ui_texts table so the owner can edit them. Existing rows are
// never overwritten: dashboard edits always win.
//
// Usage (repo root):
//   node tools/sync_texts.js app/assets/texts/ar.json > texts.sql
//   supabase db query --remote --yes -f texts.sql
'use strict';
const fs = require('fs');
const path = require('path');

const file = process.argv[2];
if (!file) {
  console.error('usage: node tools/sync_texts.js <texts.json>');
  process.exit(2);
}
const locale = path.basename(file, '.json');
const texts = JSON.parse(fs.readFileSync(file, 'utf8'));
let n = 0;
const lit = (s) => {
  const tag = `t${n++}x`;
  return `$${tag}$${s}$${tag}$`;
};
const rows = Object.entries(texts).map(
  ([k, v]) => `(${lit(k)}, ${lit(locale)}, ${lit(v)}, ${lit('app default')})`,
);
process.stdout.write(
  `insert into public.ui_texts (key, locale, value, note) values\n${rows.join(',\n')}\n` +
    `on conflict (key, locale) do nothing\nreturning key;\n`,
);
