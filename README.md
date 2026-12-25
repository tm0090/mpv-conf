# mpv-config

My personal [mpv](https://mpv.io/) configuration, including `uosc` and `thumbfast`.

---

## Install

Paste this in your terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/tm0090/mpv-conf/main/install.sh | sh
```

This shows an interactive menu:

```text
1) Install / update mpv config
2) Revert latest backup
3) Exit
```

Pick an option and confirm with `y`.

For noninteractive installation:

```sh
curl -fsSL https://raw.githubusercontent.com/tm0090/mpv-conf/main/install.sh | sh -s -- --install
```

This copies the runtime mpv config files into `~/.config/mpv/`. Existing files that differ are backed up to `~/mpv-backup-YYYYMMDD-HHMMSS/` and replaced automatically. Unrelated files in `~/.config/mpv/` and files that are already identical are left untouched.

Upgrading from the older installer automatically removes the repository-only files it copied (`README.md`, `install.sh`, `fonts.conf`, `uosc.txt`, `instruction.txt`, the old mpv backup text file, and the duplicate `uosc/` folder).

### Requirements

- Linux or macOS
- `curl`
- `unzip`
- `mpv`

---

## Revert

To undo the latest install and restore your previous config:

```sh
curl -fsSL https://raw.githubusercontent.com/tm0090/mpv-conf/main/install.sh | sh -s -- --revert
```

This removes files added by the latest install and restores replaced files from the newest `~/mpv-backup-*` directory. To use a specific backup:

```sh
curl -fsSL https://raw.githubusercontent.com/tm0090/mpv-conf/main/install.sh | sh -s -- --revert ~/mpv-backup-YYYYMMDD-HHMMSS
```

Revert only touches mpv config files; it does not uninstall mpv or any packages.

---

## What's Included

Only these runtime files are installed. Repo docs, `install.sh`, and other
repository files are not copied into `~/.config/mpv/`.

| File / Folder | Description |
|---|---|
| `mpv.conf` | Main mpv settings |
| `input.conf` | Custom keybindings |
| `script-opts/` | Script options for uosc |
| `scripts/` | Lua scripts (uosc, thumbfast, endtime) |
| `fonts/` | Bundled fonts for uosc |

---

## Third-party Scripts

- [uosc](https://github.com/tomasklaen/uosc) — LGPL-2.1
- [thumbfast](https://github.com/po5/thumbfast) — MPL-2.0

---

## Update

Run the install command again to copy new files and update changed ones. Any existing file that differs from the repo is backed up to `~/mpv-backup-YYYYMMDD-HHMMSS/` before being replaced; unchanged and unrelated files are left untouched.
