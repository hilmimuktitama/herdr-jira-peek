#!/bin/sh
# shellcheck source=scripts/common.sh
set -eu
cached_copy=0
case "${1:-}" in
  --copy-branch|--copy-markdown)
    [ -z "${VIEWER_CONNECTION_ID:-}" ] || cached_copy=1
    ;;
esac
. "$(dirname "$0")/common.sh"
mode=open
if [ "$#" -eq 0 ]; then
  if [ -z "${HERDR_VIEWER_SOURCE_TERMINAL:-}" ]; then lock_acquire; resolve_action_source; lock_release; fi
  [ -s "$KEY_FILE" ] || die 'nothing peeked yet'; key=$(sed -n '1p' "$KEY_FILE")
elif [ "$#" -eq 2 ]; then mode=$1; key=$2; else die 'invalid browser action arguments'; fi
validate_key "$key" || die 'invalid Jira issue key'
case "$mode" in
  --key) save_key "$key"; open_url "$(issue_url "$key")" ;;
  --select) save_key "$key" ;;
  --copy-key) copy_text "$key" ;;
  --copy-link) copy_text "$(issue_url "$key")" ;;
  --copy-branch)
    cf=$CACHE/$key.json
    if cache_entry_valid "$key"; then branch=$("$BRIDGE_BIN" copy-branch --key "$key" --file "$cf" 2>/dev/null || true)
    else branch=$("$BRIDGE_BIN" copy-branch --key "$key" 2>/dev/null || true); fi
    [ -n "$branch" ] || branch=$(printf '%s' "$key" | tr '[:upper:]' '[:lower:]')
    connection_assert_current || die 'Connection changed; close and reopen Peek.'
    copy_text "$branch" ;;
  --copy-markdown)
    cf=$CACHE/$key.json; cache_entry_valid "$key" || die 'issue is not cached yet'
    md=$("$BRIDGE_BIN" copy-markdown --key "$key" --file "$cf" --url "$(issue_url "$key" || true)" 2>/dev/null) || die 'could not format issue as Markdown'
    [ -n "$md" ] || die 'could not format issue as Markdown'
    connection_assert_current || die 'Connection changed; close and reopen Peek.'
    copy_text "$md" ;;
  --refresh) invalidate_cache "$key" ;;
  open) open_url "$(issue_url "$key")" ;;
  *) die 'unknown browser action' ;;
esac
