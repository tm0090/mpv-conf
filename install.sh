#!/bin/sh
# One-shot mpv-conf installer/reverter for Linux/macOS:
#   interactive menu by default (install/update, revert latest backup, exit)
#   --install: install/update noninteractively (backs up conflicts first)
#   --revert [BACKUP_DIR]: restore from latest/given backup noninteractively
# Does not uninstall mpv or any packages.
set -eu

MPV_CONFIG="${MPV_CONFIG:-$HOME/.config/mpv}"
ZIP_URL="${MPV_CONF_ZIP_URL:-https://github.com/tm0090/mpv-conf/archive/refs/heads/main.zip}"
PAYLOAD_FILES="mpv.conf input.conf"
PAYLOAD_DIRS="script-opts scripts fonts"
MODE="menu"
REVERT_DIR=""
LATEST_BACKUP=""
INPUT_MODE=""

say() { printf '%s\n' "$*"; }
info() { printf '  %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
Usage: install.sh [--install | --revert [BACKUP_DIR]]

With no options, shows an interactive menu:
  1) Install / update mpv config
  2) Revert latest backup
  3) Exit

Noninteractive options:
  --install               Install/update without showing the menu
  --revert [BACKUP_DIR]   Restore from BACKUP_DIR (default: latest backup),
                          removing files added by that install
  -h, --help              Show this help

Installing backs up differing existing files to ~/mpv-backup-YYYYMMDD-HHMMSS/
and replaces them. Unrelated and identical files are left alone.
Revert/install only touch mpv config files; packages are never uninstalled.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --install|install)
      MODE="install"
      shift
      ;;
    --revert|revert)
      MODE="revert"
      shift
      if [ $# -gt 0 ]; then
        case "$1" in
          -*) die "Unknown option: $1" ;;
          *) REVERT_DIR="$1"; shift ;;
        esac
      fi
      ;;
    --revert=*)
      MODE="revert"
      REVERT_DIR="${1#*=}"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'ERROR: unknown option: %s\n\n' "$1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [ -z "${HOME:-}" ] || [ "$HOME" = "/" ]; then
  die "HOME is not set to a normal user directory."
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/mpv-conf.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT HUP INT TERM

validate_rel() {
  case "$1" in
    ""|/*|.|..|../*|*/..|*/../*) return 1 ;;
  esac
  return 0
}

remove_path() {
  rm_path="$1"
  if [ -e "$rm_path" ] || [ -L "$rm_path" ]; then
    rm -rf "$rm_path"
    return 0
  fi
  return 1
}

latest_backup() {
  LATEST_BACKUP=""
  for dir in "$HOME"/mpv-backup-*; do
    [ -d "$dir" ] || continue
    LATEST_BACKUP="$dir"
  done
}

backup_path() {
  bp_path="$1"
  bp_rel="${bp_path#"$HOME"/}"
  if [ "$bp_rel" = "$bp_path" ]; then
    bp_rel="external/$(basename "$bp_path")"
  fi
  bp_dst="$BACKUP_DIR/$bp_rel"
  mkdir -p "$(dirname "$bp_dst")"
  mv "$bp_path" "$bp_dst"
  BACKUP_REL="$bp_rel"
  backed_up=$((backed_up + 1))
  info "backed up: $bp_rel"
}

# The old installer copied every repository file into ~/.config/mpv. Remove
# those repository-only leftovers on upgrade, but only when their marker
# matches so unrelated user files are never touched.
remove_legacy_file() {
  rlf_rel="$1"
  rlf_marker="$2"
  rlf_path="$MPV_CONFIG/$rlf_rel"
  [ -f "$rlf_path" ] || return 0
  [ -L "$rlf_path" ] && return 0
  grep -Fq -- "$rlf_marker" "$rlf_path" 2>/dev/null || return 0
  rm -f -- "$rlf_path"
  legacy_removed=$((legacy_removed + 1))
  info "removed legacy: $rlf_rel"
}

cleanup_legacy_files() {
  legacy_removed=0
  remove_legacy_file "fonts.conf" "WINDOWSFONTDIR"
  remove_legacy_file "uosc.txt" "timeline_style="
  remove_legacy_file "install.sh" "MPV_CONF_ZIP_URL"
  remove_legacy_file "README.md" "# mpv-config"
  remove_legacy_file "instruction.txt" "copy all of the folder to .config/mpv"
  remove_legacy_file "mpv(backup file. rename this to .conf in case of recovery).txt" "# === General and Video ==="

  if [ -d "$MPV_CONFIG/uosc" ] && [ ! -L "$MPV_CONFIG/uosc" ] && \
     [ -f "$MPV_CONFIG/uosc/scripts/uosc/main.lua" ] && \
     [ -f "$MPV_CONFIG/uosc/fonts/uosc_icons.otf" ]; then
    rm -rf -- "$MPV_CONFIG/uosc"
    legacy_removed=$((legacy_removed + 1))
    info "removed legacy: uosc/"
  fi
}

revert_backup() {
  backup_dir="$1"
  [ -d "$backup_dir" ] || die "Backup directory not found: $backup_dir"
  manifest="$backup_dir/.mpv-conf-manifest"

  say ""
  say "  mpv-conf revert"
  say "  ==============="
  say ""
  info "Backup: $backup_dir"

  if [ ! -f "$manifest" ]; then
    # Backups created before manifests existed only contain replaced files.
    info "No manifest found; restoring backed-up files only."
    find "$backup_dir" \( -type f -o -type l \) -print | sort > "$TMP/revert-files"
    restored=0
    while IFS= read -r src; do
      [ -n "$src" ] || continue
      rel="${src#"$backup_dir"/}"
      case "$rel" in
        .mpv-conf-manifest) continue ;;
      esac
      dest="$HOME/$rel"
      mkdir -p "$(dirname "$dest")"
      remove_path "$dest" || true
      cp -a "$src" "$dest"
      restored=$((restored + 1))
      info "restored: $rel"
    done < "$TMP/revert-files"
    say ""
    say "  mpv config restored from backup!"
    info "Done: $restored restored"
    info "Backup kept: $backup_dir"
    info "No packages were uninstalled."
    say ""
    return 0
  fi

  config_root="$MPV_CONFIG"
  root_action="existing"
  root_backup_rel=""
  while IFS="$(printf '\t')" read -r kind action rel extra; do
    case "$kind" in
      config_root)
        config_root="$action"
        ;;
      root)
        root_action="$action"
        root_backup_rel="$rel"
        ;;
    esac
  done < "$manifest"

  [ -n "$config_root" ] || die "Invalid manifest: missing config_root."
  if [ "$config_root" = "/" ] || [ "$config_root" = "$HOME" ]; then
    die "Refusing unsafe config_root in manifest: $config_root"
  fi
  info "Config: $config_root"

  removed=0
  restored=0
  dirs_removed=0

  # 1. Remove files that this install added.
  while IFS="$(printf '\t')" read -r kind action rel extra; do
    [ "$kind" = "file" ] && [ "$action" = "added" ] || continue
    validate_rel "$rel" || { warn "Skipping unsafe manifest path: $rel"; continue; }
    dest="$config_root/$rel"
    if remove_path "$dest"; then
      removed=$((removed + 1))
      info "removed: $rel"
    fi
  done < "$manifest"

  # 2. Restore files that this install replaced.
  while IFS="$(printf '\t')" read -r kind action rel extra; do
    [ "$kind" = "file" ] && [ "$action" = "replaced" ] || continue
    if ! validate_rel "$rel" || ! validate_rel "$extra"; then
      warn "Skipping unsafe manifest path: $rel"
      continue
    fi
    src="$backup_dir/$extra"
    if [ ! -e "$src" ] && [ ! -L "$src" ]; then
      warn "Missing backup entry: $extra"
      continue
    fi
    dest="$config_root/$rel"
    remove_path "$dest" || true
    mkdir -p "$(dirname "$dest")"
    cp -a "$src" "$dest"
    restored=$((restored + 1))
    info "restored: $rel"
  done < "$manifest"

  # 3. Restore directories that were replaced by conflicts.
  while IFS="$(printf '\t')" read -r kind action rel extra; do
    [ "$kind" = "dir" ] && [ "$action" = "replaced" ] || continue
    if ! validate_rel "$rel" || ! validate_rel "$extra"; then
      warn "Skipping unsafe manifest path: $rel"
      continue
    fi
    src="$backup_dir/$extra"
    if [ ! -e "$src" ] && [ ! -L "$src" ]; then
      warn "Missing backup entry: $extra"
      continue
    fi
    dest="$config_root/$rel"
    remove_path "$dest" || true
    mkdir -p "$(dirname "$dest")"
    cp -a "$src" "$dest"
    restored=$((restored + 1))
    info "restored: $rel"
  done < "$manifest"

  # 4. Remove now-empty directories that this install created.
  awk -F '\t' '$1 == "dir" && $2 == "created" { print $3 }' "$manifest" | sort -r > "$TMP/revert-dirs"
  while IFS= read -r rel; do
    validate_rel "$rel" || continue
    dest="$config_root/$rel"
    if [ -d "$dest" ] && [ ! -L "$dest" ] && rmdir "$dest" 2>/dev/null; then
      dirs_removed=$((dirs_removed + 1))
      info "removed dir: $rel"
    fi
  done < "$TMP/revert-dirs"

  # 5. Restore or clean up the config root itself.
  case "$root_action" in
    created)
      if [ -d "$config_root" ] && [ ! -L "$config_root" ] && rmdir "$config_root" 2>/dev/null; then
        dirs_removed=$((dirs_removed + 1))
        info "removed dir: $config_root"
      fi
      ;;
    replaced)
      if [ -n "$root_backup_rel" ] && [ "$root_backup_rel" != "-" ] && validate_rel "$root_backup_rel"; then
        src="$backup_dir/$root_backup_rel"
        if [ -e "$src" ] || [ -L "$src" ]; then
          remove_path "$config_root" || true
          mkdir -p "$(dirname "$config_root")"
          cp -a "$src" "$config_root"
          restored=$((restored + 1))
          info "restored: $config_root"
        else
          warn "Missing backup entry: $root_backup_rel"
        fi
      fi
      ;;
  esac

  say ""
  say "  mpv config reverted!"
  info "Done: $restored restored, $removed removed, $dirs_removed dirs removed"
  info "Backup kept: $backup_dir"
  info "No packages were uninstalled."
  say ""
}

payload_dirs() {
  for dir in $PAYLOAD_DIRS; do
    printf '%s\n' "$SRC/$dir"
    find "$SRC/$dir" -mindepth 1 -type d
  done | sort
}

payload_files() {
  {
    for file in $PAYLOAD_FILES; do
      if [ -f "$SRC/$file" ]; then
        printf '%s\n' "$SRC/$file"
      fi
    done
    for dir in $PAYLOAD_DIRS; do
      find "$SRC/$dir" -type f
    done
  } | sort
}

install_mpv_conf() {
  for cmd in curl unzip; do
    command -v "$cmd" >/dev/null 2>&1 || die "'$cmd' is required but not installed."
  done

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
  for file in $PAYLOAD_FILES; do
    [ -f "$SRC/$file" ] || die "Downloaded archive does not contain $file."
  done
  for dir in $PAYLOAD_DIRS; do
    [ -d "$SRC/$dir" ] || die "Downloaded archive does not contain $dir/."
  done
  info "      Done."

  info "[3/3] Installing files..."
  copied=0
  backed_up=0
  unchanged=0

  # Every install with changes gets a backup directory containing a manifest so
  # --revert can remove newly added files as well as restore replaced ones.
  stamp="$(date +%Y%m%d-%H%M%S)"
  BACKUP_DIR="$HOME/mpv-backup-$stamp"
  n=1
  while [ -e "$BACKUP_DIR" ] || [ -L "$BACKUP_DIR" ]; do
    BACKUP_DIR="$HOME/mpv-backup-$stamp-$n"
    n=$((n + 1))
  done
  mkdir -p "$BACKUP_DIR"
  MANIFEST="$BACKUP_DIR/.mpv-conf-manifest"
  printf 'config_root\t%s\n' "$MPV_CONFIG" > "$MANIFEST"
  BACKUP_REL=""

  # Record/back up the config root itself if it is not a normal directory.
  # A symlink to a directory is left in place so files are written through it
  # and other files in the linked directory remain visible to mpv.
  if [ ! -d "$MPV_CONFIG" ] && { [ -e "$MPV_CONFIG" ] || [ -L "$MPV_CONFIG" ]; }; then
    backup_path "$MPV_CONFIG"
    printf 'root\treplaced\t%s\n' "$BACKUP_REL" >> "$MANIFEST"
  elif [ -d "$MPV_CONFIG" ]; then
    printf 'root\texisting\t-\n' >> "$MANIFEST"
  else
    printf 'root\tcreated\t-\n' >> "$MANIFEST"
  fi
  [ -d "$MPV_CONFIG" ] || mkdir -p "$MPV_CONFIG"

  # Clean up files copied by the pre-runtime-payload installer.
  cleanup_legacy_files

  # Fix conflicting directories first so paths inside them can be written.
  payload_dirs > "$TMP/dirs"
  while IFS= read -r src; do
    rel="${src#"$SRC"/}"
    dest="$MPV_CONFIG/$rel"
    if [ -L "$dest" ] || { [ -e "$dest" ] && [ ! -d "$dest" ]; }; then
      backup_path "$dest"
      printf 'dir\treplaced\t%s\t%s\n' "$rel" "$BACKUP_REL" >> "$MANIFEST"
      mkdir -p "$dest"
    elif [ ! -d "$dest" ]; then
      mkdir -p "$dest"
      printf 'dir\tcreated\t%s\n' "$rel" >> "$MANIFEST"
    fi
  done < "$TMP/dirs"

  # Copy new files and replace changed ones; keep identical and unrelated files.
  payload_files > "$TMP/files"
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
      printf 'file\treplaced\t%s\t%s\n' "$rel" "$BACKUP_REL" >> "$MANIFEST"
    else
      printf 'file\tadded\t%s\n' "$rel" >> "$MANIFEST"
    fi

    cp -p "$src" "$dest"
    copied=$((copied + 1))
    info "copied: $rel"
  done < "$TMP/files"

  # Ensure helper binaries are executable even if archive extraction lost modes.
  for bin in scripts/uosc/bin/ziggy-linux scripts/uosc/bin/ziggy-darwin; do
    if [ -f "$MPV_CONFIG/$bin" ]; then
      chmod +x "$MPV_CONFIG/$bin"
    fi
  done

  # Do not leave an empty backup around to become the "latest" revert target.
  if [ "$copied" -eq 0 ] && [ "$backed_up" -eq 0 ]; then
    rm -rf "$BACKUP_DIR"
    BACKUP_DIR=""
  fi

  info "      Done."
  say ""
  say "  mpv config installed successfully!"
  info "Done: $copied copied, $backed_up backed up, $unchanged already current"
  if [ "$legacy_removed" -gt 0 ]; then
    info "Legacy files removed: $legacy_removed"
  fi
  if [ -n "$BACKUP_DIR" ]; then
    info "Backup: $BACKUP_DIR"
  else
    info "Backup: none needed"
  fi
  info "Location: $MPV_CONFIG"
  if [ -n "$BACKUP_DIR" ]; then
    info "Revert with: curl -fsSL https://raw.githubusercontent.com/tm0090/mpv-conf/main/install.sh | sh -s -- --revert"
  fi
  say ""
}

read_answer() {
  if [ "$INPUT_MODE" = "tty" ]; then
    IFS= read -r REPLY < /dev/tty || REPLY=""
  else
    IFS= read -r REPLY || REPLY=""
  fi
}

confirm_action() {
  printf '  Proceed? [y/N]: '
  read_answer
  case "$REPLY" in
    y|Y|yes|YES) return 0 ;;
    *) return 1 ;;
  esac
}

interactive_menu() {
  if { true </dev/tty; } 2>/dev/null; then
    INPUT_MODE="tty"
  elif [ -t 0 ]; then
    INPUT_MODE="stdin"
  else
    die "Interactive menu needs a terminal. Use --install or --revert."
  fi

  while true; do
    latest_backup
    say ""
    say "  mpv-conf"
    say "  ========"
    say ""
    if [ -n "$LATEST_BACKUP" ]; then
      info "Latest backup: $LATEST_BACKUP"
    else
      info "Latest backup: none"
    fi
    say ""
    say "  1) Install / update mpv config"
    say "  2) Revert latest backup"
    say "  3) Exit"
    say ""
    printf '  Select [1-3]: '
    read_answer
    case "$REPLY" in
      1)
        say ""
        info "Install / update mpv config:"
        info "$MPV_CONFIG"
        info "Existing differing files are backed up first, then replaced."
        say ""
        if confirm_action; then
          install_mpv_conf
        else
          say "  Cancelled."
        fi
        exit 0
        ;;
      2)
        latest_backup
        if [ -z "$LATEST_BACKUP" ]; then
          warn "No mpv backup directory found (~/mpv-backup-*)."
          continue
        fi
        say ""
        info "Revert from latest backup:"
        info "$LATEST_BACKUP"
        info "Files added by that install will be removed; replaced files restored."
        say ""
        if confirm_action; then
          revert_backup "$LATEST_BACKUP"
        else
          say "  Cancelled."
        fi
        exit 0
        ;;
      3)
        say ""
        say "  Bye."
        exit 0
        ;;
      *)
        say "  Invalid choice. Enter 1, 2, or 3."
        ;;
    esac
  done
}

case "$MODE" in
  menu)
    interactive_menu
    ;;
  install)
    install_mpv_conf
    ;;
  revert)
    if [ -z "$REVERT_DIR" ]; then
      latest_backup
      [ -n "$LATEST_BACKUP" ] || die "No mpv backup directory found (~/mpv-backup-*)."
      REVERT_DIR="$LATEST_BACKUP"
    fi
    revert_backup "$REVERT_DIR"
    ;;
esac
