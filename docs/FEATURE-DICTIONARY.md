# Feature Dictionary — Peek for Jira (Herdr TUI)

Stable behavioral contracts (`JT-001`–`JT-018`) for `herdr-jira-peek`. Update this file alongside any intentional behavior change and keep `tests/` aligned.

| ID | Surface | Contract |
| :--- | :--- | :--- |
| **JT-001** | Security / Scope | Strictly read-only Jira Cloud previews. Never create, edit, transition, comment on, or download attachments from Jira. |
| **JT-002** | Manifest | No implicit `[[link_handlers]]` in `herdr-plugin.toml`; Ctrl+click browser links remain unintercepted (`tests/manifest.sh`). |
| **JT-003** | Config Safety | `config.sh` is parsed declaratively as data, never executed as shell. REST credentials live only in a mode `400`/`600` `.netrc` file. |
| **JT-004** | Connection Isolation | Backend, site, or account switches bump connection epoch, invalidate flat cache, and fence stale viewer callbacks (`docs/connection-lifecycle-plan.md`). |
| **JT-005** | Picker Layout | `PICKER_LAYOUT='bottom'` is default (newest key + filter at bottom, preview above); `'top'` remains supported. |
| **JT-006** | Viewer Placement | `VIEWER_PLACEMENT='split'` is default (right split); `'popup'` opens `viewer-popup` on Herdr `0.9.5+` without shifting tiled splits. |
| **JT-007** | Color & NO_COLOR | Uses host terminal ANSI palette only. `NO_COLOR` is authoritative and disables all color, bold, dim, and status-glyph prefixes. |
| **JT-008** | Picker Status Cues | In colored mode, status uses semantic glyphs (`○` done/closed/resolved, `●` active/review/blocked, `·` default) in an aligned 18-col slot. |
| **JT-009** | Detail Typography | In `TEXT_STYLE='bold'` + color mode, headings are bold and metadata bylines, `UPDATED`/`LINK`, and comment author/date lines are dimmed. |
| **JT-010** | Reader Contract | Default plain-text reader preserves `KEY · Status`, summary, byline, exact `UPDATED` ISO timestamp, `LINK`, description, and comments. |
| **JT-011** | Keybindings | Never bind `Ctrl-B` (Herdr default prefix) or `Ctrl-M` (terminal Enter). Use `Alt-B` (copy branch) and `Alt-M` (copy Markdown). |
| **JT-012** | Expanded F1 Help | Expanded F1 Help stays at exactly 7 lines so `viewer-ui.sh` layout budgeting (`header_lines=7`) remains deterministic. |
| **JT-013** | Cached-Only Copy | `--copy-branch` (`KEY-summary-slug`, 60-char word-cut, git-ref safe) and `--copy-markdown` read only cached data with zero extra network calls. |
| **JT-014** | Opt-In Rich Fields | `issuelinks` and `attachment` (filenames + human-readable byte sizes only) are opt-in detail fields without expanding the default field plan. |
| **JT-015** | Snapshot Batching | `viewer-rows.sh` formats all cached picker rows with one Rust bridge invocation. |
| **JT-016** | Resize Stability | Pane resizes reflow the retained preview buffer without restarting Jira fetches or losing scroll position. |
| **JT-017** | Source Highlight | `SOURCE_HIGHLIGHT` defaults to `'off'`; native `pane.highlight.*` remains opt-in for patched Herdr builds until upstream lands decorators. |
| **JT-018** | Public Data Policy | All docs, tests, fixtures, and screenshots use strictly fictional keys, domains (`*.example.test`), and names. |
