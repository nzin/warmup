#!/bin/sh
# Run the tracker by hand, with outgoing network limited to this machine.
dir=$(cd "$(dirname "$0")" && pwd)
exec /usr/bin/sandbox-exec -f "$dir/local-only.sb" "$dir/.venv/bin/python" "$dir/main.py" "$@"
