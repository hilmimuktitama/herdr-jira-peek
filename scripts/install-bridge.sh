#!/bin/sh
set -eu
ROOT=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
BIN_DIR=$ROOT/bin
OUT=$BIN_DIR/jira-peek-tui
TARGET=$ROOT/rust-bridge/target
if ! command -v cargo >/dev/null 2>&1; then
  printf '%s\n' 'Cargo is required to build the Peek for Jira Rust bridge. Install Rust and retry.' >&2
  exit 1
fi
cargo build --locked --release --manifest-path "$ROOT/rust-bridge/Cargo.toml" --target-dir "$TARGET"
mkdir -p "$BIN_DIR"
tmp=$(mktemp "$BIN_DIR/.jira-peek-tui.XXXXXX")
trap 'rm -f "$tmp"' 0
trap 'exit 1' 1 2 15
cp "$TARGET/release/jira-peek-tui" "$tmp"
chmod 755 "$tmp"
mv "$tmp" "$OUT"
printf 'Built native Rust bridge: %s\n' "$OUT"
