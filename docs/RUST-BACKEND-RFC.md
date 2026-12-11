# RFC: Shared Rust Backend (`jira-peek-bridge`) for Herdr TUI

The current TUI plugin builds its own required `jira-peek-tui` binary from
source. The proposal below covers a future shared bridge with the desktop app.
It describes planned distribution and transport changes.

## Context

Peek for Jira uses a Rust bridge for configuration and rendering, with shell
and `jq` handling transport and cache coordination. Herdr runs the build
hook in `herdr-plugin.toml` on GitHub installs.

## Recommended Architecture (Hybrid — Option B)

Keep `fzf` + `less` for the interactive TUI shell (plus `placement = "popup"` on Herdr `0.9.5+`), and replace the shell/`jq`/`awk` data, transport, caching, and projection layer with the shared `jira-peek-bridge` Rust binary.

### Why Hybrid over Full `ratatui` Rewrite
- Eliminates ~2,300 lines of shell/`jq`/`awk` and drops `jq` as a hard runtime dependency.
- Unifies 100% of security, scoped-token Cloud ID verification (`/_edge/tenant_info`), ADF projection, and connection-epoch caching logic with `herdr-app-jira-peek`.
- Cuts per-preview latency to sub-10ms without reimplementing fuzzy search, scrollback, PTY resize reflow, or clipboard edge cases.

### Distribution via `[[build]]`
```toml
[[build]]
command = ["sh", "scripts/install-bridge.sh"]
```
`scripts/install-bridge.sh`:
1. Detects OS/arch (`darwin-arm64`, `darwin-x86_64`, `linux-x86_64`, `linux-aarch64`).
2. Downloads the pinned `jira-peek-bridge` release tarball from GitHub Releases and verifies its SHA-256 against a checked-in manifest (`scripts/bridge-checksums.txt`).
3. Falls back to `cargo build --release` when building from a local checkout or when `--from-source` is requested.
4. Stores the binary inside `$HERDR_PLUGIN_ROOT/bin/jira-peek-bridge` (cleaned up automatically by Herdr on plugin update/uninstall).

### Proposed CLI Surface Extension on `jira-peek-bridge`
- `jira-peek-bridge picker-rows --candidates <file> --format ansi|plain`
- `jira-peek-bridge render --key <KEY> --mode preview|reader --width <cols> --style bold|plain|no-color`
- `jira-peek-bridge copy-branch --key <KEY>` (cached-only, 60-char word-cut slug)
- `jira-peek-bridge copy-markdown --key <KEY>` (cached-only bounded Markdown)
- `jira-peek-bridge doctor --json`

### Phased Migration Plan
1. **Phase 1**: Ship the TUI bridge, `Alt-B`/`Alt-M` copy, `issuelinks`/`attachment`, opt-in popups, and batched picker rendering.
2. **Phase 2**: Publish `jira-peek-bridge` as a shared crate/binary release with `--format=ansi|plain|markdown|branch` flags.
3. **Phase 3**: Update installation to use the shared bridge.
4. **Phase 4**: Move shell transport and cache coordination into the shared bridge once parity is verified across macOS and Linux CI.
