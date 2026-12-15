#!/bin/sh
# Optional upstream tools. Keep Python dependencies out of the Swift build.
set -eu
cd "$(dirname "$0")/.."
revision=7709dd5c5a5d68bbaaaa2611b922a22fd5af9868
package="freefall @ git+https://github.com/walidboulanouar/freefall.git@$revision"
case "${1:-}" in
  plan)
    shift
    exec uv run --no-project --python 3.12 --with "$package" python scripts/plan.py "$@"
    ;;
  mcp)
    shift
    exec uv run --no-project --python 3.12 --with "$package" python scripts/companion.py "$@"
    ;;
  replay|serve|models|run|bench|--version|--help)
    exec uv run --no-project --python 3.12 --with "$package" freefall "$@"
    ;;
  *)
    echo 'Usage: scripts/freefall.sh plan "next tab" | mcp | replay | serve | models | run | bench | --version | --help' >&2
    exit 2
    ;;
esac
