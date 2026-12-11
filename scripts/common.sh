# shellcheck shell=sh
# shellcheck disable=SC2329,SC2034 # Cleanup is trap-indirect; sourced functions expose caller variables.
umask 077
HERDR="${HERDR_BIN_PATH:-herdr}"; TWG="${TWG_BIN_PATH:-twg}"
DIR=${DIR:-$(CDPATH='' cd "$(dirname "${0:-scripts/common.sh}")" 2>/dev/null && pwd)}
BRIDGE_BIN=$DIR/../bin/jira-peek-tui; STATE="${HERDR_PLUGIN_STATE_DIR:-${TMPDIR:-/tmp}/herdr-jira-peek}"
CONFIG_DIR="${HERDR_PLUGIN_CONFIG_DIR:-$STATE}"; CACHE="$STATE/cache"
# shellcheck source=scripts/preferences.sh
. "$DIR/preferences.sh"
die() { printf 'jira-peek: %s\n' "$*" >&2; exit 1; }
require_fzf() { command -v fzf >/dev/null 2>&1 || die 'fzf is required; install it with brew install fzf (macOS) or your Linux package manager, and make sure it is on the PATH used by Herdr. Then rerun the doctor action.'; }
require_backend() {
  if [ "$JIRA_BACKEND" = rest ]; then command -v "${CURL_BIN_PATH:-curl}" >/dev/null 2>&1 || die 'curl is required for the REST backend; install curl and rerun the doctor action.'; return 0; fi
  command -v "$TWG" >/dev/null 2>&1 || die 'TWG CLI is required; run the setup action for dependency installation instructions, then complete twg setup yourself in a terminal.'
}
action_feedback() { "$HERDR" notification show "$1" --body "$2" --sound none >/dev/null 2>&1 || true; }
JIRA_BASE=; JIRA_SITE=
JIRA_BACKEND=twg; JIRA_CLOUD_ID=
JIRA_NETRC_FILE=; JIRA_PROJECTS=
CACHE_TTL_MIN=10; MAX_CANDIDATES=20
PICKER_LAYOUT=bottom; VIEWER_PLACEMENT='split'
KEY_RE=; SOURCE_HIGHLIGHT=off
unset PICKER_FIELDS PREVIEW_FIELDS READER_FIELDS FIELD_LABELS TEXT_STYLE
preferences_defaults
load_config() {
  config_file=$CONFIG_DIR/config.sh
  case "$CONFIG_DIR" in ''|/|.) die 'refusing unsafe plugin config directory path' ;; esac
  [ ! -L "$CONFIG_DIR" ] || die 'plugin config directory must not be a symlink'
  [ ! -L "$config_file" ] || die 'config.sh must not be a symlink'; [ -f "$config_file" ] || return 0
  [ -x "$BRIDGE_BIN" ] || die 'jira-peek-tui binary missing; run scripts/install-bridge.sh'
  cfg_out=$("$BRIDGE_BIN" config-eval --file "$config_file") || die "${cfg_out:-invalid config.sh}"
  eval "$cfg_out"
}
# shellcheck source=scripts/connection.sh
. "$DIR/connection.sh"
CONNECTION_CONFIG_DIGEST=$(connection_config_hash) || die 'could not fingerprint config; SHA-256 tooling is required'
[ -z "${VIEWER_CONFIG_DIGEST:-}" ] || [ "$VIEWER_CONFIG_DIGEST" = "$CONNECTION_CONFIG_DIGEST" ] || die 'Configuration changed; close and reopen Peek.'
load_config
[ "$(connection_config_hash)" = "$CONNECTION_CONFIG_DIGEST" ] || die 'configuration changed while loading; retry'
JIRA_BASE=${JIRA_BASE:-}
while [ "${JIRA_BASE%/}" != "$JIRA_BASE" ]; do JIRA_BASE=${JIRA_BASE%/}; done
[ -n "${JIRA_BASE:-}" ] || die 'JIRA_BASE is required in config.sh'
case "$JIRA_BASE" in
  *[[:space:]]*) die 'JIRA_BASE must not contain whitespace' ;;
esac
printf '%s\n' "$JIRA_BASE" | grep -Eq '^https://(\[[0-9A-Fa-f:.]+\]|[A-Za-z0-9.-]+)(:[0-9]+)?$' \
  || die 'JIRA_BASE must be a bare HTTPS origin without credentials, path, query, or fragment'
case "$JIRA_BACKEND" in twg|rest) ;; *) die 'JIRA_BACKEND must be twg or rest' ;; esac
if [ "$JIRA_BACKEND" = twg ]; then
  [ -n "${JIRA_SITE:-}" ] || die 'JIRA_SITE is required in config.sh for the TWG backend'
  case "$JIRA_SITE" in *[!ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._:-]*) die 'JIRA_SITE must be an Atlassian site prefix or bare cloud ID' ;; esac
else
  [ -n "${JIRA_NETRC_FILE:-}" ] || die 'JIRA_NETRC_FILE is required in config.sh for the REST backend'
  case "$JIRA_NETRC_FILE" in /*) ;; *) die 'JIRA_NETRC_FILE must be an absolute path' ;; esac
  [ ! -L "$JIRA_NETRC_FILE" ] || die 'JIRA_NETRC_FILE must not be a symlink'
  [ -f "$JIRA_NETRC_FILE" ] || die 'JIRA_NETRC_FILE must be a regular file'
  # shellcheck source=scripts/jira-rest.sh
  . "$DIR/jira-rest.sh"
  rest_validate_netrc || die 'JIRA_NETRC_FILE must be owner-readable and inaccessible to group/world (mode 400 or 600)'
  case "$JIRA_CLOUD_ID" in *[!A-Za-z0-9_-]*) die 'JIRA_CLOUD_ID contains unsafe characters' ;; esac
fi
[ -n "${JIRA_PROJECTS:-}" ] || die 'JIRA_PROJECTS must not be empty'
printf '%s\n' "$JIRA_PROJECTS" | grep -Eq '^[A-Z][A-Z0-9_]*(\|[A-Z][A-Z0-9_]*)*$' || die 'JIRA_PROJECTS must be an explicit allowlist such as ABC|DEF'
case "${CACHE_TTL_MIN:-}" in
  ''|*[!0-9]*) die 'CACHE_TTL_MIN must be a non-negative integer' ;;
esac
case "${MAX_CANDIDATES:-}" in
  ''|*[!0-9]*) die 'MAX_CANDIDATES must be a positive integer' ;;
esac
[ "$MAX_CANDIDATES" -gt 0 ] || die 'MAX_CANDIDATES must be greater than zero'
[ "$MAX_CANDIDATES" -le 100 ] || die 'MAX_CANDIDATES must not exceed 100'
case "$PICKER_LAYOUT" in
  top|bottom) ;;
  *) die 'PICKER_LAYOUT must be top or bottom' ;;
esac
case "$VIEWER_PLACEMENT" in
  split|popup) ;;
  *) die 'VIEWER_PLACEMENT must be split or popup' ;;
esac
case "$SOURCE_HIGHLIGHT" in
  off|auto) ;;
  *) die 'SOURCE_HIGHLIGHT must be off or auto' ;;
esac
preferences_validate_all || die "$PREFERENCES_ERROR"
# shellcheck source=scripts/field-plan.sh
. "$DIR/field-plan.sh"
regex_status=0
printf '\n' | grep -Eq "^(${JIRA_PROJECTS})-[0-9]+$" >/dev/null 2>&1 || regex_status=$?
[ "$regex_status" -ne 2 ] || die 'JIRA_PROJECTS is not a valid regular expression'
if [ -z "${KEY_RE:-}" ]; then KEY_RE="(${JIRA_PROJECTS})-[0-9]+"; fi
regex_status=0
printf '\n' | grep -oE "$KEY_RE" >/dev/null 2>&1 || regex_status=$?
[ "$regex_status" -ne 2 ] || die 'KEY_RE is not a valid regular expression'
ensure_private_dir() {
  private_dir=${1:-}; private_label=${2:-directory}
  case "$private_dir" in
    ''|/|.) die "refusing unsafe $private_label path" ;;
  esac
  [ ! -L "$private_dir" ] || die "$private_label must not be a symlink"
  if [ -e "$private_dir" ] && [ ! -d "$private_dir" ]; then die "$private_label must be a directory"; fi
  mkdir -p "$private_dir" || die "could not create $private_label"
  chmod 700 "$private_dir" || die "could not protect $private_label"
}
ensure_private_dir "$STATE" 'plugin state directory'
ensure_private_dir "$CACHE" 'issue cache directory'
cleanup_abandoned_temps() {
  for stale_temp in "$@"; do
    [ -f "$stale_temp" ] && [ ! -L "$stale_temp" ] || continue; stale_name=${stale_temp##*/}
    stale_stem=${stale_name%.*}; stale_owner=${stale_stem##*.}
    case "$stale_owner" in
      ''|0|*[!0-9]*) continue ;;
    esac
    if ! kill -0 "$stale_owner" 2>/dev/null; then rm -f "$stale_temp" || die 'could not remove an abandoned temporary file'; fi
  done
}
cleanup_abandoned_temps "$STATE"/.identity.*.* "$STATE"/.twg-json.*.* "$STATE"/.twg-stderr.*.* \
  "$STATE"/.twg-normalized.*.* "$STATE"/.twg-error.*.* "$STATE"/.issue-*.*.*
connection_cleanup_abandoned
for stale_rest_dir in "$STATE"/.rest-fetch.*.* "$STATE"/.rest-metadata.*.*; do
  [ -d "$stale_rest_dir" ] && [ ! -L "$stale_rest_dir" ] || continue
  stale_rest_owner=${stale_rest_dir%.*}; stale_rest_owner=${stale_rest_owner##*.}
  case "$stale_rest_owner" in ''|0|*[!0-9]*) continue ;; esac
  if ! kill -0 "$stale_rest_owner" 2>/dev/null; then rm -rf "$stale_rest_dir" || die 'could not remove abandoned REST request data'; fi
done
purge_cache() {
  if [ "$CACHE_TTL_MIN" -eq 0 ]; then
    find "$CACHE/." ! -name . -prune -type f -exec rm -f {} +
  else
    find "$CACHE/." ! -name . -prune -type f ! -mmin -"$CACHE_TTL_MIN" -exec rm -f {} +
  fi || die 'could not purge issue cache files'
}
purge_cache
CACHE_GENERATION_DIR="$STATE/cache-generations"
ensure_private_dir "$CACHE_GENERATION_DIR" 'cache generation directory'
cache_generation_path() { printf '%s/%s' "$CACHE_GENERATION_DIR" "$1"; }
cache_generation_read() {
  cache_generation_file=$(cache_generation_path "$1"); [ ! -L "$cache_generation_file" ] || return 1
  if [ ! -e "$cache_generation_file" ]; then printf '0'; return 0; fi
  [ -f "$cache_generation_file" ] || return 1
  cache_generation_value=$(sed -n '1p' "$cache_generation_file" 2>/dev/null || true)
  case "$cache_generation_value" in ''|*[!0-9]*) return 1;; esac
  [ "$(printf '%s\n' "$cache_generation_value" | wc -c | tr -d ' ')" = "$(wc -c < "$cache_generation_file" | tr -d ' ')" ] || return 1
  printf '%s' "$cache_generation_value"
}
cache_generation_increment_locked() {
  cache_generation_key=$1; cache_generation_file=$(cache_generation_path "$cache_generation_key")
  cache_generation_value=$(cache_generation_read "$cache_generation_key") || return 1
  cache_generation_value=$((cache_generation_value + 1))
  cache_generation_tmp=$(mktemp "$CACHE_GENERATION_DIR/.$cache_generation_key.XXXXXX") || { return 1; }
  printf '%s\n' "$cache_generation_value" > "$cache_generation_tmp" && mv "$cache_generation_tmp" "$cache_generation_file"
  cache_generation_status=$?; rm -f "$cache_generation_tmp"; return "$cache_generation_status"
}
cache_generation_bump() {
  cache_generation_key=$1; cache_publish_lock "$cache_generation_key" || return 1
  cache_generation_increment_locked "$cache_generation_key"; cache_generation_status=$?; cache_publish_unlock
  return "$cache_generation_status"
}
cache_publish_lock() {
  cache_publish_key=$1; cache_publish_lock_dir="$CACHE_GENERATION_DIR/.$cache_publish_key.lock"
  [ ! -L "$cache_publish_lock_dir" ] || return 1
  cache_publish_owner=$(mktemp "$CACHE_GENERATION_DIR/.owner.$$.XXXXXX") || return 1
  printf '%s\n' "$$" > "$cache_publish_owner" || { rm -f "$cache_publish_owner"; return 1; }; cache_lock_wait=0
  while ! mkdir "$cache_publish_lock_dir" 2>/dev/null; do
    cache_lock_tokens="$cache_publish_lock_dir/.owner.*"; cache_lock_token_count=0; cache_lock_token=
    for cache_lock_candidate in $cache_lock_tokens; do [ -f "$cache_lock_candidate" ] && [ ! -L "$cache_lock_candidate" ] || continue; cache_lock_token_count=$((cache_lock_token_count + 1)); cache_lock_token=$cache_lock_candidate; done
    if [ "$cache_lock_token_count" -eq 1 ]; then
      cache_lock_owner=${cache_lock_token##*/}; cache_lock_owner=${cache_lock_owner#.owner.}; cache_lock_owner=${cache_lock_owner%%.*}
      case "$cache_lock_owner" in ''|*[!0-9]*) ;; *)
        if ! kill -0 "$cache_lock_owner" 2>/dev/null; then
          rm "$cache_lock_token" && rmdir "$cache_publish_lock_dir" 2>/dev/null || true
        fi ;;
      esac
    fi
    cache_lock_wait=$((cache_lock_wait + 1))
    [ "$cache_lock_wait" -lt 1000 ] || { rm -f "$cache_publish_owner"; return 1; }; sleep 0.01
  done
  mv "$cache_publish_owner" "$cache_publish_lock_dir/" || { rm -f "$cache_publish_owner"; rmdir "$cache_publish_lock_dir"; return 1; }
  cache_publish_owner="$cache_publish_lock_dir/${cache_publish_owner##*/}"; CACHE_PUBLISH_LOCK_HELD=1
}
cache_publish_unlock() {
  [ "${CACHE_PUBLISH_LOCK_HELD:-0}" -eq 1 ] || return 0
  [ -f "$cache_publish_owner" ] && [ ! -L "$cache_publish_owner" ] || return 1
  rm "$cache_publish_owner" && rmdir "$cache_publish_lock_dir" || return 1; CACHE_PUBLISH_LOCK_HELD=0
}
cache_invalidate() {
  cache_invalidate_key=$1; cache_publish_lock "$cache_invalidate_key" || return 1
  cache_generation_increment_locked "$cache_invalidate_key" || { cache_publish_unlock; return 1; }
  rm -f "$CACHE/$cache_invalidate_key.json" || { cache_publish_unlock; return 1; }; cache_publish_unlock
}
HANDOFF_STATE_DIR="$STATE"
if [ -n "${HERDR_SOCKET_PATH:-}" ]; then
  command -v cksum >/dev/null 2>&1 || die 'cksum is required for socket-scoped state'
  session_id=$(printf '%s' "$HERDR_SOCKET_PATH" | cksum | awk '{print $1}')
  case "$session_id" in
    ''|*[!0-9]*) die 'could not derive a safe Herdr session id' ;;
  esac
  HANDOFF_STATE_DIR="$STATE/session-$session_id"
  ensure_private_dir "$HANDOFF_STATE_DIR" 'session state directory'
fi
cleanup_abandoned_viewers() {
  for stale_viewer in "$@"; do
    [ -d "$stale_viewer" ] && [ ! -L "$stale_viewer" ] || continue; stale_viewer_name=${stale_viewer##*/}
    stale_viewer_stem=${stale_viewer_name%.*}; stale_viewer_owner=${stale_viewer_stem##*.}
    case "$stale_viewer_owner" in
      ''|0|*[!0-9]*) continue ;;
    esac
    if ! kill -0 "$stale_viewer_owner" 2>/dev/null; then rm -rf "$stale_viewer" || die 'could not remove abandoned viewer state'; fi
  done
}
cleanup_abandoned_viewers "$HANDOFF_STATE_DIR"/.viewer.*.*
KEY_FILE="$HANDOFF_STATE_DIR/key"; CANDIDATES_FILE="${VIEWER_STATE_DIR:-$HANDOFF_STATE_DIR}/candidates"
VIEWER_PANE_FILE="$HANDOFF_STATE_DIR/viewer-pane"; LOCK_DIR="$HANDOFF_STATE_DIR/.lock"
LOCK_HELD=0; FETCH_ERROR_DIR="$HANDOFF_STATE_DIR/fetch-errors"
ensure_private_dir "$FETCH_ERROR_DIR" 'fetch diagnostic state directory'
cleanup_abandoned_temps "$FETCH_ERROR_DIR"/.fetch-error-*.*.*
FETCH_ERROR_GENERIC='TWG request failed'
FETCH_ERROR_TWG='TWG is not authenticated or configured; run twg setup, then retry'
FETCH_ERROR_JIRA='Jira request failed'
FETCH_ERROR_MISSING='TWG CLI unavailable; install the official Atlassian TWG CLI, ensure it is on PATH, then run twg setup'
if [ "$JIRA_BACKEND" = rest ]; then FETCH_ERROR_GENERIC='Jira request failed'; FETCH_ERROR_MISSING='curl is unavailable; install curl and retry'; fi
FETCH_ERROR_REST_AUTH='Jira authentication failed (HTTP 401/403)'
FETCH_ERROR_REST_NOT_FOUND='Jira issue or endpoint was not found (HTTP 404)'
FETCH_ERROR_REST_RATE='Jira rate limit reached (HTTP 429)'
FETCH_ERROR_REST_INVALID='Jira response was not valid issue JSON'
for fetch_error_parent in "$STATE" "$STATE"/session-*; do
  [ -e "$fetch_error_parent" ] || continue
  [ -d "$fetch_error_parent" ] && [ ! -L "$fetch_error_parent" ] || die 'refusing symlinked or invalid session state directory'
  fetch_error_dir="$fetch_error_parent/fetch-errors"; [ -e "$fetch_error_dir" ] || continue
  [ -d "$fetch_error_dir" ] && [ ! -L "$fetch_error_dir" ] || die 'refusing symlinked or invalid fetch diagnostic directory'
  for fetch_error_file in "$fetch_error_dir"/fetch-error-*; do
    [ -f "$fetch_error_file" ] && [ ! -L "$fetch_error_file" ] || continue
    fetch_error_value=$(sed -n '1p' "$fetch_error_file" 2>/dev/null || true)
    fetch_error_bytes=$(wc -c < "$fetch_error_file" | tr -d ' '); fetch_error_valid=1
    case "$fetch_error_value" in
      "$FETCH_ERROR_GENERIC") fetch_error_expected=$(printf '%s\n' "$FETCH_ERROR_GENERIC" | wc -c | tr -d ' ') ;;
      "$FETCH_ERROR_TWG") fetch_error_expected=$(printf '%s\n' "$FETCH_ERROR_TWG" | wc -c | tr -d ' ') ;;
      "$FETCH_ERROR_JIRA") fetch_error_expected=$(printf '%s\n' "$FETCH_ERROR_JIRA" | wc -c | tr -d ' ') ;;
      "$FETCH_ERROR_MISSING") fetch_error_expected=$(printf '%s\n' "$FETCH_ERROR_MISSING" | wc -c | tr -d ' ') ;;
      "$FETCH_ERROR_REST_AUTH"|"$FETCH_ERROR_REST_NOT_FOUND"|"$FETCH_ERROR_REST_RATE"|"$FETCH_ERROR_REST_INVALID") fetch_error_expected=$(printf '%s\n' "$fetch_error_value" | wc -c | tr -d ' ') ;;
      *) fetch_error_valid=0 ;;
    esac
    [ "$fetch_error_bytes" = "${fetch_error_expected:-}" ] || fetch_error_valid=0
    if [ "$fetch_error_valid" -eq 1 ] && ! LC_ALL=C printf '%s\n' "$fetch_error_value" | cmp -s - "$fetch_error_file"; then fetch_error_valid=0; fi
    [ "$fetch_error_valid" -eq 1 ] || rm -f "$fetch_error_file" || die 'could not remove obsolete fetch diagnostic'
  done
done
FETCHED_FILE=
fetch_error_path() { fetch_error_key=${1:-}; validate_key "$fetch_error_key" || return 1; printf '%s/fetch-error-%s' "$FETCH_ERROR_DIR" "$fetch_error_key"; }
clear_fetch_error() { fetch_error_file=$(fetch_error_path "${1:-}") || return 1; rm -f "$fetch_error_file"; }
sanitize_fetch_error_file() { [ -r "${1:-}" ] && "$BRIDGE_BIN" error-extract --file "$1" 2>/dev/null; }
extract_fetch_json_error() { [ -r "${1:-}" ] && "$BRIDGE_BIN" error-extract --file "$1" --json 2>/dev/null; }
is_twg_auth_error() {
  _re='(twg[^[:cntrl:]]*(not[[:space:]]+authenticated|authentication[[:space:]]+(required|failed|not[[:space:]]+configured)|credentials?[[:space:]].*(missing|not[[:space:]]+configured)|setup|login)|run[^[:alnum:]]+twg[[:space:]]+(setup|login)|auth\.conf|no[[:space:]]+(default[[:space:]]+)?site|configure[[:space:]]+twg)'
  { [ -n "${1:-}" ] && grep -Eiq "$_re" "$1" 2>/dev/null; } || { [ -n "${2:-}" ] && grep -Eiq "$_re" "$2" 2>/dev/null; }
}
save_fetch_error() {
  fetch_error_key=${1:-}; fetch_error_message=${2:-}
  fetch_error_file=$(fetch_error_path "$fetch_error_key") || return 1
  fetch_error_tmp=$(mktemp "$FETCH_ERROR_DIR/.fetch-error-$fetch_error_key.$$.XXXXXX") || return 1
  if printf '%s\n' "$fetch_error_message" > "$fetch_error_tmp" && mv "$fetch_error_tmp" "$fetch_error_file"; then return 0; fi
  rm -f "$fetch_error_tmp"; return 1
}
record_fetch_error() {
  fetch_error_key=${1:-}; fetch_error_prefix=${2:-$FETCH_ERROR_GENERIC}
  fetch_error_source=${3:-}; fetch_error_fallback_source=${4:-}; fetch_error_message=$FETCH_ERROR_GENERIC
  case "$fetch_error_prefix" in
    "$FETCH_ERROR_GENERIC"|"$FETCH_ERROR_TWG"|"$FETCH_ERROR_JIRA"|"$FETCH_ERROR_MISSING"|"$FETCH_ERROR_REST_AUTH"|"$FETCH_ERROR_REST_NOT_FOUND"|"$FETCH_ERROR_REST_RATE"|"$FETCH_ERROR_REST_INVALID") fetch_error_message=$fetch_error_prefix ;;
  esac
  save_fetch_error "$fetch_error_key" "$fetch_error_message"
}
fetch_error_detail() {
  fetch_error_file=$(fetch_error_path "${1:-}") || return 1; [ -s "$fetch_error_file" ] || return 1
  fetch_error_detail=$(sed -n '1p' "$fetch_error_file" 2>/dev/null || true)
  case "$fetch_error_detail" in
    "$FETCH_ERROR_GENERIC"|"$FETCH_ERROR_TWG"|"$FETCH_ERROR_JIRA"|"$FETCH_ERROR_MISSING"|"$FETCH_ERROR_REST_AUTH"|"$FETCH_ERROR_REST_NOT_FOUND"|"$FETCH_ERROR_REST_RATE"|"$FETCH_ERROR_REST_INVALID") printf '%s' "$fetch_error_detail" ;;
    *) printf '%s' "$FETCH_ERROR_GENERIC" ;;
  esac
}
validate_key() {
  key=${1:-}; [ -n "$key" ] || return 1
  case "$key" in
    *[!ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-]*) return 1 ;;
  esac
  printf '%s\n' "$key" | grep -Eq "^(${JIRA_PROJECTS})-[0-9]+$"
}
cache_entry_valid() {
  cache_key=${1:-}; validate_key "$cache_key" || return 1; cache_file="$CACHE/$cache_key.json"
  [ -s "$cache_file" ] && [ ! -L "$cache_file" ] && [ "$CACHE_TTL_MIN" -gt 0 ] \
    && [ -n "$(find "$cache_file" -mmin -"$CACHE_TTL_MIN" -print 2>/dev/null)" ] && jq -s -e --arg requested_key "$cache_key" \
      --arg request "$FIELD_REQUEST_SIGNATURE" --argjson legacy "$LEGACY_FIELD_REQUEST" \
      'length == 1 and ((.[0] | type) == "object") and .[0].key == $requested_key
       and (.[0]._peek_request == $request or ($legacy == 1 and (.[0] | has("_peek_request") | not)))' \
      "$cache_file" >/dev/null 2>&1
}
clear_cache() {
  clear_cache_key=${1:-}
  if [ -n "$clear_cache_key" ]; then
    validate_key "$clear_cache_key" || die 'invalid Jira issue key'
    cache_invalidate "$clear_cache_key" || return 1; clear_fetch_error "$clear_cache_key" || true; return 0
  fi
  for clear_cache_file in "$CACHE"/* "$CACHE"/.[!.]* "$CACHE"/..?*; do [ -f "$clear_cache_file" ] && [ ! -L "$clear_cache_file" ] || continue; rm -f "$clear_cache_file" || return 1; done
  for clear_error_file in "$FETCH_ERROR_DIR"/* "$FETCH_ERROR_DIR"/.[!.]* "$FETCH_ERROR_DIR"/..?*; do [ -f "$clear_error_file" ] && [ ! -L "$clear_error_file" ] || continue; rm -f "$clear_error_file" || return 1; done
}
fetch_cleanup() {
  fetch_cleanup_file=${1:-}; [ "$CACHE_TTL_MIN" -eq 0 ] || return 0
  case "$fetch_cleanup_file" in
    "$STATE"/.issue-*) rm -f "$fetch_cleanup_file" ;;
  esac
}
fetch_work_cleanup() {
  for fetch_work_file in "${raw:-}" "${stderr:-}" "${normalized:-}" "${json_error:-}"; do
    case "$fetch_work_file" in
      "$STATE"/.twg-json.*|"$STATE"/.twg-stderr.*| "$STATE"/.twg-normalized.*|"$STATE"/.twg-error.*) rm -f "$fetch_work_file" ;;
    esac
  done
  case "${rest_dir:-}" in "$STATE"/.rest-fetch.*) [ -d "$rest_dir" ] && rm -rf "$rest_dir" ;; esac
  case "${rest_metadata_dir:-}" in "$STATE"/.rest-metadata.*) [ -d "$rest_metadata_dir" ] && rm -rf "$rest_metadata_dir" ;; esac
  connection_unlock || true; cache_publish_unlock || true
}
fetch_failure() {
  connection_assert_current || return 1; fetch_failure_key=${1:-}
  fetch_failure_prefix=${2:-$FETCH_ERROR_GENERIC}; fetch_failure_source=${3:-}
  fetch_failure_fallback_source=${4:-}
  record_fetch_error "$fetch_failure_key" "$fetch_failure_prefix" "$fetch_failure_source" "$fetch_failure_fallback_source" || true
  if cache_entry_valid "$fetch_failure_key"; then
    if clear_fetch_error "$fetch_failure_key"; then FETCHED_FILE=$CACHE/$fetch_failure_key.json; printf '%s' "$CACHE/$fetch_failure_key.json"; return 0; fi
  fi
  return 1
}
save_key() {
  connection_assert_current || die 'Connection changed; close and reopen Peek.'; key=${1:-}
  validate_key "$key" || die "invalid Jira issue key"
  key_tmp=$(mktemp "${KEY_FILE%/*}/.key.XXXXXX") || die 'could not save selected issue'
  if ! { printf '%s\n' "$key" > "$key_tmp" && mv "$key_tmp" "$KEY_FILE"; }; then rm -f "$key_tmp"; die 'could not save selected issue'; fi
}
lock_is_stale() {
  [ -d "$LOCK_DIR" ] || return 1; lock_owner=$(sed -n '1p' "$LOCK_DIR/pid" 2>/dev/null || true)
  case "$lock_owner" in
    ''|0|*[!0-9]*)
      [ -n "$(find "$LOCK_DIR" -prune -mmin +0 -print 2>/dev/null)" ]
      return ;;
  esac
  kill -0 "$lock_owner" 2>/dev/null && return 1; return 0
}
lock_release() {
  if [ "${LOCK_HELD:-0}" -eq 1 ]; then
    lock_owner=$(sed -n '1p' "$LOCK_DIR/pid" 2>/dev/null || true)
    if [ "$lock_owner" = "$$" ]; then rm -f "$LOCK_DIR/pid"; rmdir "$LOCK_DIR" 2>/dev/null || true; fi
  fi
  LOCK_HELD=0
}
lock_acquire() {
  lock_wait=0
  while ! mkdir "$LOCK_DIR" 2>/dev/null; do
    if lock_is_stale; then rm -f "$LOCK_DIR/pid"; rmdir "$LOCK_DIR" 2>/dev/null || true; continue; fi
    lock_wait=$((lock_wait + 1)); [ "$lock_wait" -lt 65 ] || die 'could not acquire Peek for Jira state lock'
    sleep 1
  done
  if ! printf '%s\n' "$$" > "$LOCK_DIR/pid"; then rm -f "$LOCK_DIR/pid"; rmdir "$LOCK_DIR" 2>/dev/null || true; die 'could not initialize Peek for Jira state lock'; fi
  LOCK_HELD=1; trap 'lock_release' 0; trap 'lock_release; exit 1' 1 2 15
}
issue_url() {
  connection_assert_current || return 1; key=${1:-}; validate_key "$key" || return 1; cached="$CACHE/$key.json"
  if [ -s "$cached" ] && [ ! -L "$cached" ] && jq -e --arg requested_key "$key" 'type == "object" and .key == $requested_key' "$cached" >/dev/null 2>&1; then
    url=$(jq -r '.url // empty' "$cached" 2>/dev/null || true)
    url_key=$(key_from_url "$url" 2>/dev/null || true)
    if [ "$url_key" = "$key" ]; then
      safe_url=$(jq -r 'if (.url | type) == "string" then (.url | gsub("[\u0000-\u001f\u007f-\u009f]"; "")) else empty end' "$cached" 2>/dev/null || true)
      if [ -n "$safe_url" ]; then printf '%s' "$safe_url"; return 0; fi
    fi
  fi
  printf '%s/browse/%s' "$JIRA_BASE" "$key"
}
key_from_url() {
  url=${1:-}; prefix="$JIRA_BASE/browse/"
  case "$url" in
    "$prefix"*) rest=${url#"$prefix"} ;;
    *) return 1 ;;
  esac
  case "$rest" in
    *\?*) rest=${rest%%\?*} ;;
  esac
  case "$rest" in
    *\#*) rest=${rest%%\#*} ;;
  esac
  key=$rest
  case "$key" in
    */*) return 1 ;;
  esac
  validate_key "$key" || return 1; printf '%s\n' "$key"
}
open_url() {
  url=$1
  case "$(uname -s 2>/dev/null || printf 'unknown')" in
    Darwin) command -v open >/dev/null 2>&1 || die 'open is unavailable on macOS'; open "$url" ;;
    Linux) command -v xdg-open >/dev/null 2>&1 || die 'xdg-open is unavailable on Linux'; xdg-open "$url" ;;
    *) die 'browser opening is supported on macOS and Linux only' ;;
  esac
}
copy_text() {
  text=$1
  case "$(uname -s 2>/dev/null || printf 'unknown')" in
    Darwin) command -v pbcopy >/dev/null 2>&1 || die 'pbcopy is unavailable on macOS'; printf '%s' "$text" | pbcopy ;;
    Linux)
      if command -v wl-copy >/dev/null 2>&1; then
        printf '%s' "$text" | wl-copy
      elif command -v xclip >/dev/null 2>&1; then
        printf '%s' "$text" | xclip -selection clipboard
      elif command -v xsel >/dev/null 2>&1; then printf '%s' "$text" | xsel --clipboard --input; else die 'no Linux clipboard command found (install wl-copy, xclip, or xsel)'; fi
      ;;
    *) die 'clipboard copying is supported on macOS and Linux only' ;;
  esac
}
invalidate_cache() { key=${1:-}; validate_key "$key" || die 'invalid Jira issue key'; cache_invalidate "$key" || die 'could not invalidate issue cache'; }
pane_id() {
  if [ -n "${HERDR_PANE_ID:-}" ]; then printf '%s' "$HERDR_PANE_ID"; return; fi
  printf '%s' "${HERDR_PLUGIN_CONTEXT_JSON:-}" | sed -n 's/.*"focused_pane_id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p'
}
scan_source() (
  scan_pane_arg=${1:?}; scan_source_arg=${2:?}
  scan_dir=$(mktemp -d "$HANDOFF_STATE_DIR/.scan.$$.XXXXXX") || exit 2; scan_cleanup() { rm -rf "$scan_dir"; }
  trap scan_cleanup 0; trap 'scan_cleanup; trap - 0; exit 2' 1 2 15; scan_status=0
  "$HERDR" pane read "$scan_pane_arg" --source "$scan_source_arg" >"$scan_dir/raw" 2>/dev/null || scan_status=$?
  [ "$scan_status" -eq 0 ] || exit 2
  grep -oE "$KEY_RE" "$scan_dir/raw" | LC_ALL=C awk -v projects="$JIRA_PROJECTS" '
      $0 !~ /[^ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-]/ && $0 ~ "^(" projects ")-[0-9]+$" { a[n++]=$0 }
      END { for (i=n-1; i>=0; i--) if (!seen[a[i]]++) print a[i] }
    ' >"$scan_dir/keys"
  cat "$scan_dir/keys"; [ -s "$scan_dir/keys" ] && exit 0 || exit 1
)
scan_candidates() (
  scan_pane=${1:?}; scan_out=${2:?}; scan_dir=$(mktemp -d "$HANDOFF_STATE_DIR/.scan-all.$$.XXXXXX") || exit 2
  scan_cleanup() { rm -rf "$scan_dir"; }; trap scan_cleanup 0; trap 'scan_cleanup; trap - 0; exit 2' 1 2 15
  scan_visible="$scan_dir/visible"; scan_context="$scan_dir/context"; scan_tmp="$scan_dir/candidates"
  scan_info="$scan_dir/pane-info"; "$HERDR" pane get "$scan_pane" >"$scan_info" 2>/dev/null || exit 2
  scan_context_source=$(jq -er '
    .result.pane |
    if type != "object" then error("missing pane")
    elif (.agent | type == "string" and length > 0) then "detection"
    else "recent-unwrapped" end
  ' "$scan_info" 2>/dev/null) || exit 2
  scan_status=0; scan_source "$scan_pane" visible >"$scan_visible" || scan_status=$?
  [ "$scan_status" -lt 2 ] || exit 2
  context_status=0; scan_source "$scan_pane" "$scan_context_source" >"$scan_context" || context_status=$?
  [ "$context_status" -lt 2 ] || exit 2
  if [ -s "$scan_visible" ] || [ -s "$scan_context" ]; then
    { cat "$scan_visible"; cat "$scan_context"; } | awk '!seen[$0]++' >"$scan_tmp"
  else
    if [ "$scan_context_source" != detection ]; then
      detection_file="$scan_dir/detection"
      detection_status=0; scan_source "$scan_pane" detection >"$detection_file" || detection_status=$?
      [ "$detection_status" -lt 2 ] || exit 2; awk '!seen[$0]++' "$detection_file" >"$scan_tmp"
    fi
  fi
  if [ -s "$scan_tmp" ]; then cp "$scan_tmp" "$scan_out"; exit 0; else exit 1; fi
)
validate_pane_id() {
  pane=${1:-}; [ -n "$pane" ] || return 1
  case "$pane" in
    -*|*[!ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.:-]*) return 1 ;;
  esac
}
validate_terminal_id() { validate_pane_id "${1:-}"; }
select_source_state() {
  scope_terminal=${1:-}; validate_terminal_id "$scope_terminal" || die 'invalid source terminal ID'
  ensure_private_dir "$HANDOFF_STATE_DIR/sources" 'source registry directory'
  SOURCE_STATE_DIR="$HANDOFF_STATE_DIR/sources/source-$scope_terminal"
  ensure_private_dir "$SOURCE_STATE_DIR" 'source state directory'; KEY_FILE="$SOURCE_STATE_DIR/key"
  CANDIDATES_FILE="${VIEWER_STATE_DIR:-$SOURCE_STATE_DIR}/candidates"; VIEWER_PANE_FILE="$SOURCE_STATE_DIR/viewer-pane"
}
pane_terminal() {
  validate_pane_id "${1:-}" || return 1; pane_response=$("$HERDR" pane get "$1" 2>/dev/null) || return 1
  printf '%s\n' "$pane_response" | jq -er '.result.pane.terminal_id | select(type == "string" and length > 0)'
}
check_legacy_viewer() {
  legacy_file="$HANDOFF_STATE_DIR/viewer-pane"; [ -f "$legacy_file" ] && [ ! -L "$legacy_file" ] || return 0
  legacy_terminal=$(sed -n '2p' "$legacy_file")
  if validate_terminal_id "$legacy_terminal"; then
    legacy_status=0; legacy_pane=$(resolve_terminal_pane "$legacy_terminal") || legacy_status=$?
    if [ "$legacy_status" -eq 0 ]; then
      if [ "$action_terminal" = "$legacy_terminal" ]; then "$HERDR" plugin pane close "$legacy_pane" || die 'could not close pre-upgrade Peek viewer'; rm -f "$legacy_file"; exit 0; fi
      die 'close the pre-upgrade Peek viewer with Esc, then invoke Peek again'
    fi
    [ "$legacy_status" -eq 1 ] || die 'could not inspect pre-upgrade Peek viewer'
  fi
  rm -f "$legacy_file"
}
resolve_action_source() {
  source_pane=$(pane_id); validate_pane_id "$source_pane" || die 'no valid pane in context'
  action_terminal=$(pane_terminal "$source_pane") || die 'could not inspect source pane'
  validate_terminal_id "$action_terminal" || die 'Herdr returned no valid source terminal ID'
  source_terminal=$action_terminal; ACTION_IS_VIEWER=0
  for source_record in "$HANDOFF_STATE_DIR"/sources/source-*/viewer-pane; do
    [ -f "$source_record" ] && [ ! -L "$source_record" ] || continue
    [ "$(wc -l < "$source_record" | tr -d ' ')" = 2 ] || continue
    [ "$(sed -n '2p' "$source_record")" = "$action_terminal" ] || continue
    source_owner=${source_record%/viewer-pane}; source_owner=${source_owner##*/source-}
    validate_terminal_id "$source_owner" || continue; source_terminal=$source_owner; ACTION_IS_VIEWER=1; break
  done
  select_source_state "$source_terminal"
}
clear_viewer_tracking() { rm -f "$VIEWER_PANE_FILE" || die 'could not remove viewer pane tracking'; }
save_viewer_tracking() {
  viewer_pane=${1:-}; terminal=${2:-}
  validate_terminal_id "$terminal" || die 'Herdr returned an invalid viewer terminal ID'
  validate_pane_id "$viewer_pane" || die 'Herdr returned an invalid viewer pane ID'
  pane_tmp=$(mktemp "$HANDOFF_STATE_DIR/.viewer-pane.XXXXXX") || die 'could not create viewer pane tracking file'
  if printf '%s\n%s\n' "$viewer_pane" "$terminal" > "$pane_tmp" && mv "$pane_tmp" "$VIEWER_PANE_FILE"; then return 0; fi
  rm -f "$pane_tmp" "$VIEWER_PANE_FILE"; die 'could not save viewer pane tracking'
}
resolve_terminal_pane() {
  resolve_terminal=${1:-}; validate_terminal_id "$resolve_terminal" || return 2
  resolve_workspaces=$(mktemp "$HANDOFF_STATE_DIR/.viewer-workspaces.XXXXXX") || return 2
  resolve_panes=$(mktemp "$HANDOFF_STATE_DIR/.viewer-panes.XXXXXX") || { rm -f "$resolve_workspaces"; return 2; }
  resolve_status=0; "$HERDR" workspace list > "$resolve_workspaces" || resolve_status=$?
  if [ "$resolve_status" -ne 0 ]; then rm -f "$resolve_workspaces" "$resolve_panes"; return 2; fi
  resolve_workspace_ids=$(jq -r 'if (.result.workspaces | type) != "array"
     then error("unexpected Herdr workspace response")
     else .result.workspaces[] | .workspace_id
     end
     | select(type == "string" and length > 0)' \
    "$resolve_workspaces" 2>/dev/null) || { rm -f "$resolve_workspaces" "$resolve_panes"; return 2; }
  for resolve_workspace in $resolve_workspace_ids; do
    validate_pane_id "$resolve_workspace" || { rm -f "$resolve_workspaces" "$resolve_panes"; return 2; }
    resolve_status=0
    "$HERDR" pane list --workspace "$resolve_workspace" > "$resolve_panes" || resolve_status=$?
    if [ "$resolve_status" -ne 0 ]; then rm -f "$resolve_workspaces" "$resolve_panes"; return 2; fi
    resolve_match=$(jq -r --arg terminal "$resolve_terminal" 'if (.result.panes | type) != "array"
       then error("unexpected Herdr pane response")
       else .result.panes[]
       end | select(type == "object" and .terminal_id == $terminal
         and (.pane_id | type) == "string" and (.pane_id | length) > 0)
       | .pane_id' "$resolve_panes" 2>/dev/null) || { rm -f "$resolve_workspaces" "$resolve_panes"; return 2; }
    if [ -n "$resolve_match" ]; then
      validate_pane_id "$resolve_match" || { rm -f "$resolve_workspaces" "$resolve_panes"; return 2; }
      rm -f "$resolve_workspaces" "$resolve_panes"; printf '%s\n' "$resolve_match"; return 0
    fi
  done
  rm -f "$resolve_workspaces" "$resolve_panes"; return 1
}
close_viewer_pane() {
  pane=${1:-}; validate_pane_id "$pane" || die 'invalid viewer pane ID'
  close_status=0; "$HERDR" plugin pane close "$pane" || close_status=$?
  if [ "$close_status" -ne 0 ]; then die "could not close Jira viewer pane (Herdr exited $close_status)"; fi
  clear_viewer_tracking
}
toggle_viewer() {
  [ -s "$VIEWER_PANE_FILE" ] || return 1
  [ "$(wc -l < "$VIEWER_PANE_FILE" | tr -d ' ')" = 2 ] || { clear_viewer_tracking; return 1; }
  toggle_pane=$(sed -n '1p' "$VIEWER_PANE_FILE" 2>/dev/null || true)
  toggle_terminal=$(sed -n '2p' "$VIEWER_PANE_FILE" 2>/dev/null || true)
  validate_pane_id "$toggle_pane" || { clear_viewer_tracking; return 1; }
  if [ "$(pane_terminal "$toggle_pane" || true)" = "$toggle_terminal" ] && validate_terminal_id "$toggle_terminal"; then close_viewer_pane "$toggle_pane"; return 0; fi
  validate_terminal_id "$toggle_terminal" || { clear_viewer_tracking; return 1; }
  toggle_resolve_tmp=$(mktemp "$HANDOFF_STATE_DIR/.toggle-resolve.XXXXXX") || die 'could not create viewer pane resolution file'
  toggle_status=0; resolve_terminal_pane "$toggle_terminal" >"$toggle_resolve_tmp" || toggle_status=$?
  if [ "$toggle_status" -eq 0 ]; then
    toggle_moved=$(sed -n '1p' "$toggle_resolve_tmp"); rm -f "$toggle_resolve_tmp"
    validate_pane_id "$toggle_moved" || die 'Herdr returned an invalid moved viewer pane ID'
    close_viewer_pane "$toggle_moved"; return 0
  fi
  rm -f "$toggle_resolve_tmp"; [ "$toggle_status" -eq 1 ] || die 'could not resolve the moved Jira viewer pane'
  clear_viewer_tracking; return 1
}
show() {
  connection_assert_current --identity || die 'Connection changed; reopen Peek.'
  if [ "$(pane_terminal "$source_pane" || true)" != "$source_terminal" ]; then source_pane=$(resolve_terminal_pane "$source_terminal") || die 'source terminal is no longer available'; fi
  save_key "$1"
  open_tmp=$(mktemp "$HANDOFF_STATE_DIR/.viewer-open.XXXXXX") || die 'could not create viewer open response file'
  open_status=0; candidate_env=$(while IFS= read -r candidate_key || [ -n "$candidate_key" ]; do
    validate_key "$candidate_key" && printf '%s\n' "$candidate_key"
  done < "$CANDIDATES_FILE" | awk '!seen[$0]++')
  if [ "${VIEWER_PLACEMENT:-split}" = popup ]; then
    "$HERDR" plugin pane open --plugin "$HERDR_PLUGIN_ID" --entrypoint viewer-popup --placement popup \
      --env "HERDR_VIEWER_SOURCE_PANE=$source_pane" --env "HERDR_VIEWER_SOURCE_TERMINAL=$source_terminal" \
      --env "HERDR_VIEWER_CANDIDATES=$candidate_env" --env "VIEWER_CONNECTION_ID=$CONNECTION_ID" \
      --env "VIEWER_CONNECTION_EPOCH=$CONNECTION_EPOCH" > "$open_tmp" || open_status=$?
    rm -f "$open_tmp"
    if [ "$open_status" -ne 0 ]; then die "could not open Jira viewer popup (Herdr exited $open_status; requires Herdr 0.9.5+)"; fi
    connection_assert_current || die 'Connection changed while opening Peek; reopen with the current connection.'
    return 0
  fi
  "$HERDR" plugin pane open --plugin "$HERDR_PLUGIN_ID" --entrypoint viewer --placement split \
    --target-pane "$source_pane" --direction right --env "HERDR_VIEWER_SOURCE_PANE=$source_pane" --env "HERDR_VIEWER_SOURCE_TERMINAL=$source_terminal" \
    --env "HERDR_VIEWER_CANDIDATES=$candidate_env" --env "VIEWER_CONNECTION_ID=$CONNECTION_ID" \
    --env "VIEWER_CONNECTION_EPOCH=$CONNECTION_EPOCH" --focus > "$open_tmp" || open_status=$?
  if [ "$open_status" -ne 0 ]; then rm -f "$open_tmp"; die "could not open Jira viewer pane (Herdr exited $open_status)"; fi
  opened_pane=$(jq -er '.result.plugin_pane.pane.pane_id | select(type == "string" and length > 0)' "$open_tmp" 2>/dev/null || true)
  opened_terminal=$(jq -er '.result.plugin_pane.pane.terminal_id | select(type == "string" and length > 0)' "$open_tmp" 2>/dev/null || true)
  rm -f "$open_tmp"; validate_pane_id "$opened_pane" || die 'Herdr returned no valid viewer pane ID'
  if ! validate_terminal_id "$opened_terminal"; then "$HERDR" plugin pane close "$opened_pane" >/dev/null 2>&1 || true; die 'Herdr returned no valid viewer terminal ID'; fi
  if ! connection_assert_current; then "$HERDR" plugin pane close "$opened_pane" >/dev/null 2>&1 || true; die 'Connection changed while opening Peek; reopen with the current connection.'; fi
  save_viewer_tracking "$opened_pane" "$opened_terminal"
  "$HERDR" pane resize --pane "$opened_pane" --direction right --amount 0 >/dev/null 2>&1 || true
}
run_twg_metadata_batch() {
  metadata_keys_file=${1:-}; metadata_raw=${2:-}
  metadata_stderr=${3:-}; [ -r "$metadata_keys_file" ] || return 1
  [ -n "$metadata_raw" ] && [ -n "$metadata_stderr" ] || return 1
  command -v "$TWG" >/dev/null 2>&1 || return 127; set --
  while IFS= read -r metadata_key || [ -n "$metadata_key" ]; do
    validate_key "$metadata_key" || continue; set -- "$@" "$metadata_key"
  done < "$metadata_keys_file"
  [ "$#" -gt 0 ] || return 1; metadata_status=0
  "$TWG" --mode user --api-version v2 --site "$JIRA_SITE" --output json jira workitem get "$@" --fields "$METADATA_FIELDS" \
    > "$metadata_raw" 2> "$metadata_stderr" || metadata_status=$?
  return "$metadata_status"
}
run_rest_metadata_batch() (
  metadata_keys_file=$1; metadata_raw=$2; metadata_stderr=$3
  rest_dir=$(mktemp -d "$STATE/.rest-metadata.$$.XXXXXX") || return 1; trap 'rm -rf "$rest_dir"' 0
  trap 'exit 1' 1 2 15; rest_metadata_dir=$rest_dir
  rest_payload="$rest_dir/payload"; rest_status="$rest_dir/status"
  jq -Rn --arg fields "$METADATA_FIELDS" '[inputs | select(length > 0)] | {issueIdsOrKeys: ., fields:($fields | split(","))}' "$metadata_keys_file" > "$rest_payload" || { rm -rf "$rest_dir"; return 1; }
  # shellcheck source=scripts/jira-rest.sh
  . "$DIR/jira-rest.sh"
  rest_validate_auth || { rest_status_code=$?; rm -rf "$rest_dir"; return "$rest_status_code"; }
  rest_post "$(rest_origin)/rest/api/3/issue/bulkfetch" "$rest_payload" "$metadata_raw" "$rest_status" "$metadata_stderr" || { rm -rf "$rest_dir"; return 1; }
  rest_code=$(sed -n '1p' "$rest_status" 2>/dev/null || true)
  [ "$rest_code" = 200 ] || { rest_http_failure "$rest_status"; rest_rc=$?; rm -rf "$rest_dir"; return "$rest_rc"; }
  jq -s -e 'length == 1 and (.[0] | type) == "object" and (.[0].issues | type) == "array"' "$metadata_raw" >/dev/null 2>&1 || return 20
  rm -rf "$rest_dir"
)
run_metadata_batch() {
  connection_assert_current || return 1; batch_connection_status=0
  if [ "$JIRA_BACKEND" = rest ]; then run_rest_metadata_batch "$@" || batch_connection_status=$?; else run_twg_metadata_batch "$@" || batch_connection_status=$?; fi
  connection_assert_current --identity || return 1
  if { [ "$JIRA_BACKEND" = rest ] && [ "$batch_connection_status" -eq 10 ]; } \
    || { [ "$JIRA_BACKEND" = twg ] && [ "$batch_connection_status" -ne 0 ] && is_twg_auth_error "$3" "$2"; }; then
    connection_revoke || true
  fi
  return "$batch_connection_status"
}
picker_row() { [ -r "${1:-}" ] || return 1; "$BRIDGE_BIN" metadata-row --file "$1" --fields "$PICKER_FIELDS" --backend twg; }
metadata_row() { [ -r "${1:-}" ] || return 1; "$BRIDGE_BIN" metadata-row --file "$1" --key "${2:-}" --fields "$PICKER_FIELDS" --backend "$JIRA_BACKEND"; }
fetch() {
  connection_assert_current || return 1; key=${1:-}
  validate_key "$key" || return 1; fetch_generation=$(cache_generation_read "$key") || return 1
  out=; [ "$CACHE_TTL_MIN" -gt 0 ] && out="$CACHE/$key.json"
  if [ "$CACHE_TTL_MIN" -gt 0 ] && cache_entry_valid "$key"; then
    clear_fetch_error "$key" || { fetch_failure "$key" "$FETCH_ERROR_GENERIC"; return; }
    FETCHED_FILE=$out; printf '%s' "$out"; return 0
  fi
  if [ "$JIRA_BACKEND" = twg ] && ! command -v "$TWG" >/dev/null 2>&1; then
    fetch_failure "$key" 'TWG CLI unavailable; install the official Atlassian TWG CLI, ensure it is on PATH, then run twg setup'; return
  fi
  raw=$(mktemp "$STATE/.twg-json.$$.XXXXXX") || { fetch_failure "$key" "$FETCH_ERROR_GENERIC"; return; }
  stderr=$(mktemp "$STATE/.twg-stderr.$$.XXXXXX") || { rm -f "$raw"; fetch_failure "$key" "$FETCH_ERROR_GENERIC"; return; }
  normalized=$(mktemp "$STATE/.twg-normalized.$$.XXXXXX") || { rm -f "$raw" "$stderr"; fetch_failure "$key" "$FETCH_ERROR_GENERIC"; return; }
  twg_status=0
  if [ "$JIRA_BACKEND" = rest ]; then
    # shellcheck source=scripts/jira-rest.sh
    . "$DIR/jira-rest.sh"; rest_dir=$(mktemp -d "$STATE/.rest-fetch.$$.XXXXXX") || twg_status=1
    if [ "$twg_status" -eq 0 ]; then rest_fetch_issue "$key" "$rest_dir" > "$raw" 2> "$stderr" || twg_status=$?; rm -rf "$rest_dir"; fi
  else
    set --; [ "$LEGACY_FIELD_REQUEST" -eq 0 ] && set -- --fields "$DETAIL_FIELDS"; [ "$FETCH_COMMENTS" -eq 1 ] && set -- "$@" --comments
    "$TWG" --mode user --api-version v2 --site "$JIRA_SITE" --output json jira workitem get "$key" "$@" > "$raw" 2> "$stderr" || twg_status=$?
  fi
  connection_assert_current --identity || { rm -f "$raw" "$stderr" "$normalized"; return 1; }
  if { [ "$JIRA_BACKEND" = rest ] && [ "$twg_status" -eq 10 ]; } || { [ "$JIRA_BACKEND" = twg ] && [ "$twg_status" -ne 0 ] && is_twg_auth_error "$stderr" "$raw"; }; then
    if [ "$JIRA_BACKEND" = rest ]; then record_fetch_error "$key" "$FETCH_ERROR_REST_AUTH"; else record_fetch_error "$key" "$FETCH_ERROR_TWG"; fi
    connection_revoke || true; rm -f "$raw" "$stderr" "$normalized"; return 1
  fi
  if [ "$twg_status" -ne 0 ]; then
    json_error=$(mktemp "$STATE/.twg-error.$$.XXXXXX") || { fetch_failure "$key" 'Jira request failed' '' "$stderr"; r=$?; rm -f "$raw" "$stderr" "$normalized"; return "$r"; }
    r=1
    if [ "$JIRA_BACKEND" = rest ]; then
      case "$twg_status" in 10) m=$FETCH_ERROR_REST_AUTH ;; 11) m=$FETCH_ERROR_REST_NOT_FOUND ;; 12) m=$FETCH_ERROR_REST_RATE ;; 20) m=$FETCH_ERROR_REST_INVALID ;; 127) m=$FETCH_ERROR_MISSING ;; *) m=$FETCH_ERROR_JIRA ;; esac
      fetch_failure "$key" "$m" && r=0
    else
      je=; extract_fetch_json_error "$raw" > "$json_error" && je=$json_error
      m='Jira request failed'; is_twg_auth_error "$stderr" "$je" && m='TWG is not authenticated or configured; run twg setup, then retry'
      fetch_failure "$key" "$m" "$je" "$stderr" && r=0
    fi
    rm -f "$raw" "$stderr" "$normalized" "$json_error"; return "$r"
  fi
  if ! "$BRIDGE_BIN" normalize-issue --file "$raw" --key "$key" --request "$FIELD_REQUEST_SIGNATURE" > "$normalized" 2>/dev/null; then
    fetch_failure "$key" 'Jira response was not valid issue JSON' '' "$stderr"; r=$?; rm -f "$raw" "$stderr" "$normalized"; return "$r"
  fi
  if ! connection_assert_current || ! cache_publish_lock "$key"; then
    rm -f "$raw" "$stderr" "$normalized"
    return 1
  fi
  pub_gen=$(cache_generation_read "$key") && [ "$pub_gen" = "$fetch_generation" ] || { cache_publish_unlock || true; rm -f "$raw" "$stderr" "$normalized"; return 1; }
  if [ "$CACHE_TTL_MIN" -eq 0 ]; then out=$(mktemp "$STATE/.issue-$key.$$.XXXXXX") || { cache_publish_unlock; rm -f "$raw" "$stderr" "$normalized"; return 1; }; fi
  connection_lock || { cache_publish_unlock; rm -f "$raw" "$stderr" "$normalized"; return 1; }
  connection_assert_current || { connection_unlock; cache_publish_unlock; rm -f "$raw" "$stderr" "$normalized"; return 1; }
  if ! mv "$normalized" "$out"; then connection_unlock; cache_publish_unlock; rm -f "$raw" "$stderr" "$normalized"; fetch_failure "$key" "$FETCH_ERROR_GENERIC"; return; fi
  if ! connection_unlock || ! cache_publish_unlock; then
    rm -f "$raw" "$stderr"
    return 1
  fi
  rm -f "$raw" "$stderr"
  clear_fetch_error "$key" || { fetch_failure "$key" "$FETCH_ERROR_GENERIC"; return; }
  FETCHED_FILE=$out; printf '%s' "$out"; return 0
}
if [ -n "${HERDR_VIEWER_SOURCE_TERMINAL:-}" ]; then select_source_state "$HERDR_VIEWER_SOURCE_TERMINAL"; fi
require_backend
if [ "${cached_copy:-0}" -eq 1 ]; then
  # Clipboard callbacks use the already-open viewer's identity and never probe TWG.
  if [ "${CONNECTION_ID:-}" != "$VIEWER_CONNECTION_ID" ] ||
    [ "${CONNECTION_EPOCH:-}" != "${VIEWER_CONNECTION_EPOCH:-}" ] ||
    ! connection_assert_current; then
    die 'Connection changed; close and reopen Peek.'
  fi
else
  connection_initialize || die 'Connection changed or identity is unavailable; close Peek, verify authentication with setup/doctor, and reopen.'
fi
