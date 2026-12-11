#!/bin/sh
# shellcheck disable=SC1091,SC2015,SC2086
# shellcheck source=scripts/preferences.sh
set -eu
umask 077
root=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
bridge=$root/bin/jira-peek-tui
[ -x "$bridge" ] || { printf '%s\n' 'Customize Peek: jira-peek-tui bridge is missing; run scripts/install-bridge.sh.' >&2; exit 1; }
. "$root/scripts/preferences.sh"
# shellcheck source=scripts/style.sh
. "$root/scripts/style.sh"
config_dir=${HERDR_PLUGIN_CONFIG_DIR:-${HERDR_PLUGIN_STATE_DIR:-${TMPDIR:-/tmp}/herdr-jira-peek}}
config_file=$config_dir/config.sh
case "$config_dir" in ''|/|.) printf '%s\n' 'Customize Peek: refusing an unsafe config directory.' >&2; exit 1 ;; esac
[ ! -L "$config_dir" ] && [ ! -L "$config_file" ] || { printf '%s\n' 'Customize Peek: config path must not be a symlink.' >&2; exit 1; }
[ ! -e "$config_file" ] || [ -f "$config_file" ] || { printf '%s\n' 'Customize Peek: config.sh must be a regular file.' >&2; exit 1; }
mkdir -p "$config_dir"; chmod 700 "$config_dir"
session_dir=$(mktemp -d "$config_dir/.customize-session.XXXXXX")
session_cleanup() { rm -rf "$session_dir"; }
trap session_cleanup 0; trap 'session_cleanup; trap - 0; exit 1' 1 2 15
[ ! -e "$config_file" ] || cp "$config_file" "$session_dir/original"
printf '%s\n' '{"key":"DEMO-42","summary":"Polish the onboarding panel","status":{"name":"In Progress"},"assignee":{"displayName":"Avery Example"},"reporter":{"displayName":"Riley Example"},"priority":{"name":"High"},"issuetype":{"name":"Task"},"project":{"name":"Demo Project"},"created":"2026-09-22T09:00:00Z","updated":"2026-09-22T10:00:00Z","duedate":"2026-09-30","resolution":null,"labels":["onboarding","polish"],"components":[{"name":"Experience"}],"fixVersions":[{"name":"Next"}],"versions":[],"parent":{"key":"DEMO-7"},"customfield_12345":"8","description":{"type":"doc","content":[{"type":"paragraph","content":[{"type":"text","text":"Improve first-run guidance and make the next step obvious."}]}]},"comments":[{"author":{"displayName":"Avery Example"},"created":"2026-09-22T11:00:00Z","body":{"type":"doc","content":[{"type":"paragraph","content":[{"type":"text","text":"Looks ready for review."}]}]}}]}' > "$session_dir/preview.json"
preferences_defaults
if [ -f "$config_file" ]; then cfg=$("$bridge" config-eval --file "$config_file") || { printf '%s\n' 'Customize Peek: invalid config.sh.' >&2; exit 1; }; eval "$cfg"; fi
preferences_validate_all || { printf '%s\n' 'Customize Peek: current display preferences are invalid; run doctor and fix config.sh.' >&2; exit 1; }
ask() { printf '%s [%s]: ' "$1" "$2" >&2; IFS= read -r ans || exit 1; [ -n "$ans" ] || ans=$2; [ "$ans" != - ] || ans=; printf '%s' "$ans"; }
show_field_help() {
  printf '%s\n' 'Fields: status, assignee, reporter, priority, issuetype, project, created, updated,' \
    'duedate, resolution, labels, components, fixVersions, versions, parent, customfield_N' \
    'Picker also accepts summary; preview and reader also accept description, comments, link, issuelinks, attachment.' \
    'Use commas for order, - for an empty list, and ? to show this help again.' >&2
}
ask_field_list() {
  while :; do
    ans=$(ask "$2" "$3"); [ "$ans" = '?' ] && { show_field_help; continue; }
    [ "$ans" != - ] || ans=; preferences_validate_field_list "$1" "$ans" && { printf '%s' "$ans"; return 0; }
    printf '%s\n' 'Use supported field IDs separated by commas, with no duplicates.' >&2
  done
}
ask_labels() {
  while :; do
    ans=$(ask 'Field labels (field:label pairs, - clears)' "${FIELD_LABELS:--}"); [ "$ans" != - ] || ans=
    preferences_validate_labels "$ans" && { printf '%s' "$ans"; return 0; }
    printf '%s\n' 'Use comma-separated field:label pairs with concise labels.' >&2
  done
}
show_preview() {
  v=$1; peek_style
  case "$v" in picker) t='Picker preview'; l=$PICKER_FIELDS ;; preview) t='Issue preview'; l=$PREVIEW_FIELDS ;; reader) t='Reader preview'; l=$READER_FIELDS ;; esac
  printf '\n%s%s%s\n' "${PEEK_BOLD:-}" "$t" "${PEEK_RESET:-}"
  if [ "$v" = picker ]; then
    mkdir -p "$session_dir/rows" "$session_dir/failed"; printf 'DEMO-42\n' > "$session_dir/cands"
    "$bridge" metadata-row --file "$session_dir/preview.json" --key DEMO-42 --fields "$PICKER_FIELDS" --backend twg > "$session_dir/rows/DEMO-42"
    cf=; [ "$PEEK_COLOR" = 1 ] && cf=--color
    "$bridge" picker-rows --candidates "$session_dir/cands" --rows-dir "$session_dir/rows" --failed-dir "$session_dir/failed" --max-candidates 1 --fields "$PICKER_FIELDS" --labels "$FIELD_LABELS" $cf | cut -f2-
  else
    w=${COLUMNS:-80}; case "$w" in ''|*[!0-9]*) w=80 ;; esac; [ "$w" -gt 2 ] && w=$((w - 2)) || w=1
    st=no-color; [ "$PEEK_STYLE" = 1 ] && st=bold || { [ "$PEEK_COLOR" = 1 ] && st=plain; }
    "$bridge" render --file "$session_dir/preview.json" --url 'https://jira.example.test/browse/DEMO-42' --fields "$l" --labels "$FIELD_LABELS" --width "$w" --style "$st"
  fi
}
printf '%s\n' 'Customize Peek for Jira' 'Offline preview · fictional data'
while :; do
  printf '\n%s\n' 'Presets: 1 balanced · 2 triage · 3 minimal · 4 current · 5 custom'
  while :; do
    preset=$(ask 'Preset' '4')
    case "$preset" in 1|balanced|2|triage|3|minimal|4|current|5|custom) break ;; *) printf '%s\n' 'Choose a preset number from 1 to 5.' >&2 ;; esac
  done
  case "$preset" in
    1|balanced) PICKER_FIELDS='status,summary'; PREVIEW_FIELDS='status,assignee,updated,description,comments'; READER_FIELDS='status,assignee,updated,link,description,comments' ;;
    2|triage) PICKER_FIELDS='priority,status,summary'; PREVIEW_FIELDS='status,priority,assignee,updated,description'; READER_FIELDS='status,priority,assignee,reporter,updated,description,comments,link' ;;
    3|minimal) PICKER_FIELDS='status'; PREVIEW_FIELDS='status'; READER_FIELDS='status,description,comments' ;;
    4|current) : ;;
    5|custom) show_field_help; PICKER_FIELDS=$(ask_field_list picker 'Picker fields' "$PICKER_FIELDS"); PREVIEW_FIELDS=$(ask_field_list preview 'Preview fields' "$PREVIEW_FIELDS"); READER_FIELDS=$(ask_field_list reader 'Reader fields' "$READER_FIELDS") ;;
  esac
  FIELD_LABELS=$(ask_labels)
  preferences_validate_all || { printf '%s\n' 'Invalid preferences. Nothing was saved.' >&2; exit 1; }
  show_preview picker; show_preview preview; save=$(ask 'Save? (y / edit / reader / N)' 'N')
  case "$save" in
    y|Y|yes|YES) break ;;
    r|R|reader) show_preview reader; save=$(ask 'Save these preferences? (y / edit / N)' 'N'); case "$save" in y|Y|yes|YES) break ;; e|E|edit) continue ;; *) printf '%s\n' 'Cancelled. Nothing was changed.'; exit 0 ;; esac ;;
    e|E|edit) continue ;;
    *) printf '%s\n' 'Cancelled. Nothing was changed.'; exit 0 ;;
  esac
done
cand=$session_dir/config.sh
if [ -f "$config_file" ]; then awk '!/^[[:space:]]*(PICKER_FIELDS|PREVIEW_FIELDS|READER_FIELDS|FIELD_LABELS|COLOR_THEME)=/' "$config_file" > "$cand"; else : > "$cand"; fi
printf '%s\n' "PICKER_FIELDS='$PICKER_FIELDS'" "PREVIEW_FIELDS='$PREVIEW_FIELDS'" "READER_FIELDS='$READER_FIELDS'" "FIELD_LABELS='$FIELD_LABELS'" >> "$cand"
chmod 600 "$cand"
if [ -f "$session_dir/original" ]; then [ -f "$config_file" ] && [ ! -L "$config_file" ] && cmp -s "$session_dir/original" "$config_file" || { printf '%s\n' 'Customize Peek cancelled: config.sh changed while editing; rerun customization.' >&2; exit 1; }; else [ ! -e "$config_file" ] && [ ! -L "$config_file" ] || { printf '%s\n' 'Customize Peek cancelled: config.sh appeared while editing; rerun customization.' >&2; exit 1; }; fi
mv "$cand" "$config_file"
printf '%s\n' 'Preferences saved. Reopen Peek for Jira to apply the new view.'
