<div align="center">

# keepawake

**Keep your MacBook awake with the lid closed — safely and efficiently.**  
*A lightweight macOS CLI + Swift IOKit/CoreWLAN watcher with automatic Low Power Mode and Wi-Fi safety shutoff.*

[![Platforms](https://img.shields.io/badge/Platform-macOS-111111?style=flat-square&logo=apple&logoColor=white)](#installation)
[![Swift](https://img.shields.io/badge/Watcher-Swift%20%2B%20IOKit-F05138?style=flat-square&logo=swift&logoColor=white)](src/keepawake-watch.swift)
[![License](https://img.shields.io/github/license/Twil3akine/keepawake?style=flat-square&color=blue)](LICENSE)

**English** · [日本語](README.ja.md)

</div>

---

## Why keepawake

Keeping a MacBook awake in clamshell mode with `pmset disablesleep 1` or `caffeinate -dimsu` usually leaves the display pipeline and full-power CPU burning battery — and risks overheating your Mac if you toss it in a bag offline.

**keepawake** wraps `launchd`, `caffeinate -is`, and a tiny native Swift watcher (`CoreWLAN` + `IOKit`) to handle clamshell mode cleanly:

- **Lid closed + Wi-Fi connected**: Keeps background tasks alive (SSH, builds, [Kagamina](https://github.com/Twil3akine/Kagamina), etc.), immediately sleeps the display (`pmset displaysleepnow`), and switches macOS into **Low Power Mode**.
- **Lid reopened**: Automatically restores Low Power Mode to its previous state.
- **Lid closed + Wi-Fi off**: Automatically stops `keepawake` and re-enables sleep so your MacBook never cooks in your backpack.
- **Crash-safe**: Managed via `launchctl` + `lockf` locks with guaranteed `pmset` cleanup on exit.

---

## Usage

```bash
keepawake open    # Keep Mac awake in the background (even with the lid closed)
keepawake status  # Show whether keepawake is running
keepawake close   # Stop keepawake and allow sleep again
```

---

## Installation

### 1. Allow passwordless `pmset` (required)

Create `/etc/sudoers.d/keepawake` via `sudo visudo -f /etc/sudoers.d/keepawake` (replace `<username>` with your macOS username):

```text
<username> ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1
<username> ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0
<username> ALL=(root) NOPASSWD: /usr/bin/pmset -a lowpowermode 1
<username> ALL=(root) NOPASSWD: /usr/bin/pmset -a lowpowermode 0
```

### 2. Build & Install

#### Standard macOS (`make`)

```bash
git clone https://github.com/Twil3akine/keepawake.git
cd keepawake
make install
```

Make sure `~/.local/bin` is in your `PATH`. Fish completions are available in `completions/keepawake.fish`.

#### Nix / nix-darwin

Import `nix/keepawake.nix` with `pkgs.callPackage`:

```nix
keepawake = pkgs.callPackage ./nix/keepawake.nix {
  homeDirectory = "/Users/<username>";
};
```

---

## License

Licensed under the [MIT License](LICENSE).
