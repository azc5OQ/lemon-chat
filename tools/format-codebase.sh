#!/bin/sh
# Server, client and all format C and C++ with tools/.clang-format.
# Choose Java separately to format it or undo Java formatting.
# Use --check to preview changes.
# Before every commit, run format-before-commit, which restores the project rules.
if command -v python3 >/dev/null 2>&1
then
    exec python3 "$(dirname "$0")/format_codebase.py" "$@"
fi
echo 'Python 3 is required to format the sources. No files were changed.' >&2
exit 1
