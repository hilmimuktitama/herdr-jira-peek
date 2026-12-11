#!/bin/sh
# shellcheck disable=SC2034,SC2086
PREF_BRIDGE=${BRIDGE_BIN:-$(CDPATH='' cd "$(dirname "${0:-scripts/preferences.sh}")/.." 2>/dev/null && pwd)/bin/jira-peek-tui}
preferences_defaults() {
  PICKER_FIELDS=${PICKER_FIELDS-'status,summary'}
  PREVIEW_FIELDS=${PREVIEW_FIELDS-'status,assignee,updated,description,comments'}
  READER_FIELDS=${READER_FIELDS-'status,assignee,updated,link,description,comments'}; FIELD_LABELS=${FIELD_LABELS-}
  TEXT_STYLE=${TEXT_STYLE-'bold'}
}
preferences_is_field_id() { "$PREF_BRIDGE" validate-prefs fields picker "${1:-}" 2>/dev/null; }
preferences_is_detail_field() { "$PREF_BRIDGE" validate-prefs fields reader "${1:-}" 2>/dev/null; }
preferences_validate_field_list() { "$PREF_BRIDGE" validate-prefs fields "${1:-}" "${2-}" 2>/dev/null; }
preferences_validate_labels() { "$PREF_BRIDGE" validate-prefs labels "${1-}" 2>/dev/null; }
preferences_validate_text_style() { case "${1:-}" in plain|bold) return 0 ;; *) return 1 ;; esac; }
preferences_validate_all() {
  PREFERENCES_ERROR='PICKER_FIELDS must contain unique supported field IDs separated by commas'; preferences_validate_field_list picker "${PICKER_FIELDS-}" || return 1
  PREFERENCES_ERROR='PREVIEW_FIELDS must contain unique supported detail fields separated by commas'; preferences_validate_field_list preview "${PREVIEW_FIELDS-}" || return 1
  PREFERENCES_ERROR='READER_FIELDS must contain unique supported detail fields separated by commas'; preferences_validate_field_list reader "${READER_FIELDS-}" || return 1
  PREFERENCES_ERROR='FIELD_LABELS must contain unique field:Label pairs separated by commas'; preferences_validate_labels "${FIELD_LABELS-}" || return 1
  PREFERENCES_ERROR='TEXT_STYLE must be plain or bold'; preferences_validate_text_style "${TEXT_STYLE-}" || return 1
  PREFERENCES_ERROR=
}
preferences_label_for() {
  _t=${1:-}; _f=${2:-$_t}; _l=${FIELD_LABELS-}; [ -n "$_l" ] || { printf '%s' "$_f"; return 0; }
  _o=$IFS; IFS=,; set -- $_l; IFS=$_o
  for _p do [ "${_p%%:*}" = "$_t" ] && { printf '%s' "${_p#*:}"; return 0; }; done
  printf '%s' "$_f"
}
