#!/usr/bin/env bash
# Runs the pgTAP tests against the linked Supabase project without Docker.
# `supabase test db` needs Docker, so this script sends each test file
# through `supabase db query`, collects every TAP line in a temp table, and
# ends with a deliberate error that carries the summary. The error aborts the
# transaction, so nothing a test writes is ever kept.
#
# Usage (from the repo root):  bash supabase/tests/run-remote.sh
set -euo pipefail

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
status=0

for file in supabase/tests/database/*.test.sql; do
  plan_line="$(grep -m1 -E '^select plan\([0-9]+\);' "$file")"
  # Drop the trailing "select * from finish(); rollback;" and capture results.
  head -n -2 "$file" \
    | sed -E 's/^select (is|ok|isnt|matches|doesnt_match|throws_ok|lives_ok|results_eq|has_table)\(/insert into tap_out(line) select \1(/' \
    | sed -E "s/^select plan\(([0-9]+)\);/create temp table tap_out(n serial, line text); grant all on tap_out to public; grant all on sequence tap_out_n_seq to public;\n${plan_line}/" \
    > "$tmp/run.sql"
  cat >> "$tmp/run.sql" <<'EOF'
select set_config('role', 'postgres', true);
do $$
begin
  raise exception 'SUMMARY total=% failed=% | %',
    (select count(*) from tap_out),
    (select count(*) from tap_out where line like 'not ok%'),
    (select coalesce(string_agg(line, ' ; ' order by n), 'none') from tap_out where line like 'not ok%');
end;
$$;
EOF
  summary="$(supabase db query --remote --yes -f "$tmp/run.sql" 2>&1 | tail -1 | grep -o 'SUMMARY[^\\]*' || true)"
  echo "$file: ${summary:-no summary (query error, run with --debug)}"
  [[ "$summary" == *"failed=0 "* ]] || status=1
done

exit $status
