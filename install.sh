#!/bin/sh
# One-shot mpv-conf installer for Linux/macOS:
# Downloads the config, backs up conflicting existing files to a timestamped
# directory, then replaces them in place. Unrelated files are left untouched.
set -eu

MPV_CONFIG="${MPV_CONFIG:-$HOME/.config/mpv}"
ZIP_URL="${MPV_CONF_ZIP_URL:-https://github.com/tm0090/mpv-conf/archive/refs/heads/main.zip}"

say() { printf '%s\n' "$*"; }
info() { printf '  %s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

if [ -z "${HOME:-}" ] || [ "$HOME" = "/" ]; then
  die "HOME is not set to a normal user directory."
fi

for cmd in curl unzip; do
  command -v "$cmd" >/dev/null 2>&1 || die "'$cmd' is required but not installed."
done

TMP="$(mktemp -d "${TMPDIR:-/tmp}/mpv-conf.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM

# Back up a conflicting path into a single timestamped directory, preserving
# its path relative to $HOME (for example .config/mpv/mpv.conf).
BACKUP_DIR=""
backup_path() {
  path="$1"
  rel="${path#"$HOME"/}"
  [ "$rel" != "$path" ] || rel="$(basename "$path")"

  if [ -z "$BACKUP_DIR" ]; then
    stamp="$(date +%Y%m%d-%H%M%S)"
    BACKUP_DIR="$HOME/mpv-backup-$stamp"
    n=1
    while [ -e "$BACKUP_DIR" ] || [ -L "$BACKUP_DIR" ]; do
      BACKUP_DIR="$HOME/mpv-backup-$stamp-$n"
      n=$((n + 1))
    done
    mkdir -p "$BACKUP_DIR"
    info "Backing up replaced files to $BACKUP_DIR"
  fi

  dst="$BACKUP_DIR/$rel"
  mkdir -p "$(dirname "$dst")"
  mv "$path" "$dst"
  backed_up=$((backed_up + 1))
  info "backed up: $rel"
}

say ""
say "  mpv-conf installer"
say "  =================="
say ""
info "Installing mpv config files to:"
info "$MPV_CONFIG"
say ""

info "[1/3] Downloading..."
curl -fsSL "$ZIP_URL" -o "$TMP/mpv-conf.zip"
info "      Done."

info "[2/3] Extracting..."
mkdir -p "$TMP/extracted"
unzip -q "$TMP/mpv-conf.zip" -d "$TMP/extracted"
SRC="$TMP/extracted"

# GitHub archives wrap the repo in a single top-level directory.
if [ ! -f "$SRC/mpv.conf" ]; then
  count=0
  first=""
  for entry in "$SRC"/*; do
    [ -e "$entry" ] || continue
    count=$((count + 1))
    first="$entry"
  done
  if [ "$count" -eq 1 ] && [ -d "$first" ]; then
    SRC="$first"
  fi
fi
[ -f "$SRC/mpv.conf" ] || die "Downloaded archive does not contain mpv.conf."
info "      Done."

info "[3/3] Installing files..."
copied=0
backed_up=0
unchanged=0

# If the config path itself is a symlink or non-directory, back it up first.
if [ -L "$MPV_CONFIG" ] || { [ -e "$MPV_CONFIG" ] && [ ! -d "$MPV_CONFIG" ]; }; then
  backup_path "$MPV_CONFIG"
fi
mkdir -p "$MPV_CONFIG"

# Fix conflicting directories first so paths inside them can be written.
find "$SRC" -mindepth 1 -type d | sort > "$TMP/dirs"
while IFS= read -r src; do
  rel="${src#"$SRC"/}"
  dest="$MPV_CONFIG/$rel"
  if [ -L "$dest" ] || { [ -e "$dest" ] && [ ! -d "$dest" ]; }; then
    backup_path "$dest"
    mkdir -p "$dest"
  elif [ ! -d "$dest" ]; then
    mkdir -p "$dest"
  fi
done < "$TMP/dirs"

# Copy new files and replace changed ones; keep identical and unrelated files.
find "$SRC" -type f | sort > "$TMP/files"
while IFS= read -r src; do
  rel="${src#"$SRC"/}"
  dest="$MPV_CONFIG/$rel"
  mkdir -p "$(dirname "$dest")"

  if [ -f "$dest" ] && [ ! -L "$dest" ] && cmp -s "$src" "$dest"; then
    unchanged=$((unchanged + 1))
    continue
  fi

  if [ -e "$dest" ] || [ -L "$dest" ]; then
    backup_path "$dest"
  fi

  cp -p "$src" "$dest"
  copied=$((copied + 1))
  info "copied: $rel"
done < "$TMP/files"

info "      Done."
say ""
say "  mpv config installed successfully!"
info "Done: $copied copied, $backed_up backed up, $unchanged already current"
if [ -n "$BACKUP_DIR" ]; then
  info "Backup: $BACKUP_DIR"
else
  info "Backup: none needed"
fi
info "Location: $MPV_CONFIG"
say ""
