# mpv-config

My personal [mpv](https://mpv.io/) configuration, including `uosc` and `thumbfast`.

---

## Install (Linux / macOS)

Paste this in your terminal:

```sh
curl -fsSL https://raw.githubusercontent.com/tm0090/mpv-conf/main/install.sh | sh
```

This copies the config files into `~/.config/mpv/`. Existing files that differ are backed up to `~/mpv-backup-YYYYMMDD-HHMMSS/` and replaced automatically. Unrelated files in `~/.config/mpv/` and files that are already identical are left untouched.

### Requirements

- Linux or macOS
- `curl`
- `unzip`
- `mpv`

---

## What's Included

| File / Folder | Description |
|---|---|
| `mpv.conf` | Main mpv settings |
| `input.conf` | Custom keybindings |
| `fonts.conf` | Font configuration |
| `uosc/` | Modern UI for mpv |
| `scripts/` | Lua scripts |
| `script-opts/` | Script options |
| `fonts/` | Bundled fonts |

---

## Third-party Scripts

- [uosc](https://github.com/tomasklaen/uosc) — LGPL-2.1
- [thumbfast](https://github.com/po5/thumbfast) — MPL-2.0

---

## Update

Run the install command again to copy new files and update changed ones. Any existing file that differs from the repo is backed up to `~/mpv-backup-YYYYMMDD-HHMMSS/` before being replaced; unchanged and unrelated files are left untouched.
