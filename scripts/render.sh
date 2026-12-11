#!/bin/sh
# shellcheck source=scripts/common.sh
set -eu
SCRIPT_DIR=$(CDPATH='' cd "$(dirname "$0")" && pwd)
. "$SCRIPT_DIR/common.sh"
# shellcheck source=scripts/style.sh
. "$SCRIPT_DIR/style.sh"
peek_style
viewer_preview=0
if [ "${1:-}" = --viewer-preview ]; then viewer_preview=1; shift; fi
key=${1:-}
validate_key "$key" || die 'invalid Jira issue key'
if [ "$viewer_preview" -eq 1 ] && [ -n "${VIEWER_STATE_DIR:-}" ]; then
  if [ ! -s "$VIEWER_STATE_DIR/rows/$key" ]; then
    if ! awk -v k="$key" -v max="$MAX_CANDIDATES" '$0 == k { found=(NR > max); exit } END { exit !found }' "$CANDIDATES_FILE"; then printf '%s\n' 'Fetching issue...'; exit 0; fi
  elif [ -e "$VIEWER_STATE_DIR/failed/$key" ]; then printf 'Could not load %s: %s\n' "$key" "$(fetch_error_detail "$key" 2>/dev/null || printf '%s' "$FETCH_ERROR_GENERIC")"; exit 1; fi
fi
f=
cleanup() { [ -z "$f" ] || fetch_cleanup "$f"; fetch_work_cleanup; }
trap cleanup 0
trap 'cleanup; trap - 0; exit 1' 1 2 15
if [ "${JIRA_PEEK_RENDER_PUBLISHED:-}" = 1 ] && [ -s "$CACHE/$key.json" ] && [ ! -L "$CACHE/$key.json" ] && cache_entry_valid "$key"; then
  f=$CACHE/$key.json
elif fetch "$key" >/dev/null; then
  f=$FETCHED_FILE
else
  detail=$(fetch_error_detail "$key" 2>/dev/null || printf '%s' "$FETCH_ERROR_GENERIC")
  [ "$JIRA_BACKEND" = rest ] && die "Jira could not read $key: $detail"; die "TWG could not read $key: $detail"
fi
preview=false; columns=${FZF_PREVIEW_COLUMNS:-}
case "$columns" in ''|0*|*[!0-9]*) columns='' ;; *) preview=true ;; esac
[ -n "$columns" ] || { columns=${COLUMNS:-}; case "$columns" in ''|0*|*[!0-9]*) columns='' ;; esac; }
[ -n "$columns" ] || ! command -v tput >/dev/null 2>&1 || { columns=$(tput cols 2>/dev/null || true); case "$columns" in ''|0*|*[!0-9]*) columns='' ;; esac; }
wrap_width=$((${columns:-80} - 2)); [ "$wrap_width" -gt 0 ] || wrap_width=1
[ "$viewer_preview" -eq 0 ] || wrap_width=80
canonical_url=$(issue_url "$key") || die 'could not determine the issue URL'
fields_csv=${READER_FIELDS-status,assignee,updated,link,description,comments}
[ "$preview" = true ] && fields_csv=${PREVIEW_FIELDS-status,assignee,updated,description,comments}
bridge_style=no-color
if [ "$PEEK_STYLE" = 1 ]; then bridge_style=bold; elif [ "$PEEK_COLOR" = 1 ]; then bridge_style=plain; fi
connection_assert_current || die 'Connection changed; close and reopen Peek.'
set --
[ "$viewer_preview" -eq 0 ] || set -- --bounded-preview
"$BRIDGE_BIN" render --file "$f" --url "$canonical_url" --fields "$fields_csv" --labels "${FIELD_LABELS:-}" --width "$wrap_width" --style "$bridge_style" \
  "$@" \
  || die 'could not render issue content'
fetch_cleanup "$f"; f=; trap - 0 1 2 15
