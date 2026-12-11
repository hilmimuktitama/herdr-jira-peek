#!/bin/sh
# Targeted verification for TUI v0.5.0 Rust-primary features.
set -eu
ROOT=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
BRIDGE="$ROOT/bin/jira-peek-tui"
[ -x "$BRIDGE" ] || { printf 'FAIL: jira-peek-tui binary missing\n' >&2; exit 1; }
TMP=$(mktemp -d "${TMPDIR:-/tmp}/herdr-tui-upgrades.XXXXXX")
trap 'rm -rf "$TMP"' 0 1 2 15

sh "$ROOT/tests/manifest.sh" >/dev/null
python3 "$ROOT/scripts/doc-lint.py" >/dev/null
printf 'ok - manifest and doc-lint pass\n'

printf '\377' > "$TMP/unreadable-config.sh"
if "$BRIDGE" config-eval --file "$TMP/unreadable-config.sh" > "$TMP/assignments" 2>"$TMP/config-error"; then
  printf '%s\n' 'FAIL: config-eval accepted invalid UTF-8' >&2
  exit 1
fi
[ ! -s "$TMP/assignments" ]
grep -Fxq 'could not read config.sh as UTF-8' "$TMP/config-error"
printf 'ok - unreadable config reports a read error\n'

# shellcheck disable=SC2016 # Exercise literal shell syntax in a config value.
printf '%s\n' 'JIRA_BASE="$(printf fictional)"' > "$TMP/literal-config.sh"
"$BRIDGE" config-eval --file "$TMP/literal-config.sh" > "$TMP/assignments"
grep -Fxq "JIRA_BASE='\$(printf fictional)'" "$TMP/assignments"
printf 'ok - config-eval emits shell syntax as a literal value\n'

cat > "$TMP/issue.json" <<'EOF'
{
  "key": "DEMO-1042",
  "fields": {
    "summary": "Upgrade Herdr TUI plugin with native Rust rendering and popup layout support",
    "status": {"name": "In Progress"},
    "assignee": {"displayName": "Alex Example"},
    "updated": "2026-04-17T10:30:00.000+0000",
    "description": {
      "type": "doc",
      "content": [{"type": "paragraph", "content": [{"type": "text", "text": "See architecture notes."}]}]
    },
    "issuelinks": [
      {"type": {"outward": "blocks"}, "outwardIssue": {"key": "DEMO-1099", "fields": {"summary": "Release v0.5", "status": {"name": "To Do"}}}},
      {"type": {"inward": "is blocked by"}, "inwardIssue": {"key": "DEMO-1001", "fields": {"summary": "Audit Herdr 0.9.5", "status": {"name": "Done"}}}}
    ],
    "attachment": [
      {"filename": "tui-trace.log", "size": 2048},
      {"filename": "screenshot.png", "size": 1572864}
    ],
    "comments": [
      {"author": {"displayName": "Sam Reviewer"}, "created": "2026-04-17T11:00:00.000+0000", "body": {"type": "doc", "content": [{"type": "paragraph", "content": [{"type": "text", "text": "Looks clean."}]}]}}
    ]
  }
}
EOF

# 1. copy-branch deterministic 60-char word-cut slug
branch=$("$BRIDGE" copy-branch --key DEMO-1042 --file "$TMP/issue.json")
[ "${#branch}" -le 60 ] || { printf 'FAIL: branch too long: %s\n' "$branch" >&2; exit 1; }
case "$branch" in demo-1042-upgrade-herdr-tui-plugin-*) ;; *) printf 'FAIL: unexpected branch: %s\n' "$branch" >&2; exit 1 ;; esac
printf 'ok - copy-branch deterministic 60-char word-cut slug\n'

# 2. copy-markdown
md=$("$BRIDGE" copy-markdown --key DEMO-1042 --file "$TMP/issue.json" --url 'https://jira.example.test/browse/DEMO-1042')
printf '%s\n' "$md" | grep -q '^# DEMO-1042: Upgrade Herdr TUI'
printf '%s\n' "$md" | grep -q '## Linked issues (2)'
printf '%s\n' "$md" | grep -q 'tui-trace.log (2 KB)'
printf 'ok - copy-markdown renders bounded Markdown with links and attachments\n'

# 3. render with opt-in issuelinks & attachment + styled hierarchy vs NO_COLOR
styled=$("$BRIDGE" render --file "$TMP/issue.json" --url 'https://jira.example.test/browse/DEMO-1042' --fields 'status,assignee,updated,description,issuelinks,attachment,comments' --width 80 --style bold)
printf '%s\n' "$styled" | grep -q 'blocks DEMO-1099: Release v0.5 \[To Do\]'
printf '%s\n' "$styled" | grep -q 'screenshot.png (1.5 MB)'
printf '%s\n' "$styled" | grep -q "$(printf '\033\[1mDEMO-1042\033\[0m')"
printf '%s\n' "$styled" | grep -q "$(printf '\033\[2mSam Reviewer  17 Apr 2026, 11:00 +00:00\033\[0m')"
plain=$("$BRIDGE" render --file "$TMP/issue.json" --url 'https://jira.example.test/browse/DEMO-1042' --fields 'status,assignee,updated,description,issuelinks,attachment,comments' --width 80 --style no-color)
if printf '%s\n' "$plain" | grep -q "$(printf '\033')"; then printf 'FAIL: ANSI escape leaked in no-color mode\n' >&2; exit 1; fi
printf 'ok - Rust render supports issuelinks, attachments, bold/dim hierarchy, and NO_COLOR\n'

# 4. picker-rows styled vs NO_COLOR glyphs
mkdir -p "$TMP/rows" "$TMP/failed"
printf 'DEMO-1042\nDEMO-1001\nDEMO-1099\n' > "$TMP/cands"
printf 'DEMO-1042\tIn Progress\tUpgrade TUI\n' > "$TMP/rows/DEMO-1042"
printf 'DEMO-1001\tDone\tAudit Herdr\n' > "$TMP/rows/DEMO-1001"
printf 'DEMO-1099\tTo Do\tRelease v0.5\n' > "$TMP/rows/DEMO-1099"
colored_rows=$("$BRIDGE" picker-rows --candidates "$TMP/cands" --rows-dir "$TMP/rows" --failed-dir "$TMP/failed" --max-candidates 20 --fields 'status,summary' --color)
plain_rows=$("$BRIDGE" picker-rows --candidates "$TMP/cands" --rows-dir "$TMP/rows" --failed-dir "$TMP/failed" --max-candidates 20 --fields 'status,summary')
printf '%s\n' "$colored_rows" | grep -q '● In Progress'
printf '%s\n' "$colored_rows" | grep -q '○ Done'
printf '%s\n' "$colored_rows" | grep -q '· To Do'
if printf '%s\n' "$plain_rows" | grep -q '[●○·]'; then printf 'FAIL: glyph leaked in NO_COLOR picker\n' >&2; exit 1; fi
printf 'ok - picker-rows renders semantic glyphs in color mode and stays plain in NO_COLOR\n'

# 5. Expanded F1 help 7-line budget
mkdir -p "$TMP/state"
: > "$TMP/state/ui-help"
help_lines=$(VIEWER_STATE_DIR="$TMP/state" sh "$ROOT/scripts/viewer-rows.sh" header | wc -l | tr -d ' ')
[ "$help_lines" -eq 7 ] || { printf 'FAIL: expected 7 help lines, got %s\n' "$help_lines" >&2; exit 1; }
printf 'ok - expanded F1 help preserves exact 7-line budget\n'
