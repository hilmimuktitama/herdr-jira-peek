#!/bin/sh
# shellcheck disable=SC1007,SC2329
# shellcheck source=scripts/common.sh
set -eu
DIR=${DIR:-$(CDPATH='' cd "${0%/*}" && pwd)}
state=${VIEWER_STATE_DIR:?}
status_line() {
  v=$(sed -n '1p' "$state/status" 2>/dev/null || true)
  case "$v" in *[![:print:]]*) v=;; esac
  if printf '%s\n' "$v" | grep -Eq '^Rescanning source pane\.\.\.$|^Rescanned: [0-9]+ issues$|^(No Jira keys found|Source terminal unavailable|Could not read source terminal); keeping previous [0-9]+$'; then printf '%s\n' "$v"; fi
}
source_status_line() {
  [ -f "$state/highlight-status" ] && [ ! -L "$state/highlight-status" ] || return 0
  v=$(sed -n '1p' "$state/highlight-status" 2>/dev/null || true)
  case "$v" in
    'Source: native highlight requires Herdr update'|'Source: not visible'|'Source: highlight unavailable'|'Source: hidden'|'Source: source unavailable'|'Source: graphics unavailable'|'Source: layout unavailable'|'Source: read unavailable'|'Source: position uncertain'|'Source: row alignment uncertain'|'Source: text width uncertain'|'Source: control text'|'Source: row width uncertain') printf '%s\n' "$v" ;;
    'Source: '* )
      c=${v#Source: }
      case "$c" in *' visible match') c=${c% visible match} ;; *' visible matches') c=${c% visible matches} ;; *) return 0 ;; esac
      case "$c" in ''|*[!0-9]*) return 0 ;; esac
      [ "${#c}" -le 2 ] || return 0; n=matches; [ "$c" = 1 ] && n=match
      printf 'Source: %s visible %s\n' "$c" "$n" ;;
  esac
}
case "${1:-}" in
  rescan-start)
    t=$(mktemp "$state/.status.XXXXXX") || exit 1
    printf '%s\n' 'Rescanning source pane...' > "$t"; mv "$t" "$state/status"; set -- header ;;
esac
case "${1:-}" in
  header)
    if [ -e "$state/ui-help" ]; then
      printf 'Up/Down choose \302\267 Type filters\nEnter full issue (q back) \302\267 Esc close\nCtrl-U clear \302\267 Ctrl-W word \302\267 Ctrl-A/E start/end\nPgUp/PgDn scroll preview \302\267 Ctrl-D half page down\nCtrl-O browser \302\267 Ctrl-Y copy key \302\267 Ctrl-L copy link\nAlt-B copy branch \302\267 Alt-M copy Markdown\nCtrl-G rescan \302\267 Ctrl-R refresh \302\267 F1 compact filter\n'
    elif [ "${VIEWER_HAS_FOOTER:-0}" = 0 ]; then
      if [ -s "$state/ui-message" ]; then printf '%s \302\267 Ctrl-U Clear \302\267 F1 Help \302\267 Esc Close\n' "$(sed -n '1p' "$state/ui-message")"
      else printf 'Enter Read \302\267 Ctrl-U Clear \302\267 Ctrl-G Rescan \302\267 F1 Help \302\267 Esc Close\n'; fi
    fi
    status_line; [ "${VIEWER_HAS_FOOTER:-0}" = 1 ] || source_status_line; exit 0 ;;
  prompt) printf 'Filter > '; exit 0 ;;
  footer)
    cols=${FZF_COLUMNS:-${COLUMNS:-80}}; case "$cols" in ''|*[!0-9]*) cols=80;; esac
    [ -s "$state/ui-message" ] && sed -n '1p' "$state/ui-message"; source_status_line
    if [ "$cols" -lt 24 ]; then printf 'Ctrl-U Clear'
    elif [ "$cols" -lt 34 ]; then printf 'Ctrl-U Clear \302\267 Esc Close'
    elif [ "$cols" -lt 63 ]; then printf 'Ctrl-U Clear \302\267 F1 Help \302\267 Esc Close'
    else printf 'Enter Read \302\267 Ctrl-U Clear \302\267 Ctrl-G Rescan \302\267 F1 Help \302\267 Esc Close'; fi
    exit 0 ;;
  help) if [ -e "$state/ui-help" ]; then rm -f "$state/ui-help"; else : > "$state/ui-help"; fi; sh "$DIR/viewer-rows.sh" header; exit 0 ;;
  status) status_line; exit 0 ;;
  source-status) source_status_line; exit 0 ;;
esac
. "$DIR/common.sh"
mkdir -p "$state/failed"
publish=0; out=
if [ "${1:-}" = publish ]; then
  while ! mkdir "$state/snapshot-lock" 2>/dev/null; do [ -d "$state" ] || exit 1; sleep 0.02; done
  publish=1; out=$state/snapshot
elif [ "${1:-}" = snapshot ]; then out=$2; fi
tmp=
rows_cleanup() { rm -f "$tmp"; [ "$publish" -eq 0 ] || rmdir "$state/snapshot-lock" 2>/dev/null || true; }
trap rows_cleanup 0; trap 'exit 1' 1 2 15
tmp=$(mktemp "$state/.snapshot.XXXXXX") || exit 1
color_flag=; [ -n "${VIEWER_RESET:-}" ] && color_flag=--color
# shellcheck disable=SC2086
"$BRIDGE_BIN" picker-rows --candidates "$CANDIDATES_FILE" --rows-dir "$state/rows" --failed-dir "$state/failed" --max-candidates "$MAX_CANDIDATES" \
  --fields "${PICKER_FIELDS-status,summary}" --labels "${FIELD_LABELS-}" $color_flag > "$tmp"
connection_assert_current || exit 1
if [ "$publish" -eq 1 ]; then
  if cmp -s "$tmp" "$out"; then printf 'unchanged'; else mv "$tmp" "$out"; printf 'changed'; fi
elif [ -n "$out" ]; then mv "$tmp" "$out"; else cat "$tmp"; fi
rows_cleanup; trap - 0 1 2 15
