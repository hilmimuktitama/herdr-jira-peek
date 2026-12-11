#!/bin/sh
set -eu
exec sh "${0%/*}/render.sh" --viewer-preview "$@"
