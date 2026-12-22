#!/bin/bash
# Brain Mini · instalador instalable con un comando:
#   curl -fsSL https://raw.githubusercontent.com/DaybyDay-csv/Brain-Mini/main/install.sh | bash
set -euo pipefail

REPO="${BRAIN_MINI_REPO:-DaybyDay-csv/Brain-Mini}"
REF="${BRAIN_MINI_REF:-main}"
SOURCE_DIR=""

if [ -n "${BASH_SOURCE[0]:-}" ] && [ -f "${BASH_SOURCE[0]}" ]; then
  HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  if [ -d "$HERE/pack" ] && [ -f "$HERE/installer/install.sh" ]; then
    SOURCE_DIR="$HERE"
  fi
fi

if [ -z "$SOURCE_DIR" ]; then
  TMP="$(mktemp -d "${TMPDIR:-/tmp}/brain-mini-src.XXXXXX")"
  trap 'rm -rf "$TMP"' EXIT
  echo "Descargando Brain-Mini ($REPO@$REF)…"
  curl -fsSL "https://github.com/$REPO/archive/refs/heads/$REF.tar.gz" | tar -xz --strip-components 1 -C "$TMP"
  SOURCE_DIR="$TMP"
fi

exec bash "$SOURCE_DIR/installer/install.sh" --source "$SOURCE_DIR" "$@"
