<div align="center">

<img src="docs/logo.svg" width="96" alt="Ry Optimizer logo">

# Ry Optimizer

**Kernel-level background freezer, game booster and deep cleaner for rooted Android**

Only the app you are using gets to run. Everything else is frozen until you need it. Comes with a lightweight home-screen app and a WebUI.

[![Release](https://img.shields.io/github/v/release/Ryhandd/Ry-Optimizer?style=for-the-badge&color=67e8f9&labelColor=0b0f14)](https://github.com/Ryhandd/Ry-Optimizer/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/Ryhandd/Ry-Optimizer/total?style=for-the-badge&color=c6ff4a&labelColor=0b0f14)](https://github.com/Ryhandd/Ry-Optimizer/releases)
[![Release build](https://img.shields.io/github/actions/workflow/status/Ryhandd/Ry-Optimizer/release.yml?style=for-the-badge&labelColor=0b0f14&label=build)](https://github.com/Ryhandd/Ry-Optimizer/actions/workflows/release.yml)
![Android](https://img.shields.io/badge/Android-10%2B-3ddc84?style=for-the-badge&logo=android&logoColor=white&labelColor=0b0f14)
![Root](https://img.shields.io/badge/Magisk%20%C2%B7%20KernelSU%20%C2%B7%20APatch-supported-a9b5c1?style=for-the-badge&labelColor=0b0f14)

[**Download the latest version**](https://github.com/Ryhandd/Ry-Optimizer/releases/latest) · [Changelog](CHANGELOG.md) · [Report an issue](https://github.com/Ryhandd/Ry-Optimizer/issues)

<br>

<img src="docs/preview.png" width="100%" alt="Ry Optimizer app in light and dark theme, with game mode">

<sub>Real app UI with demo data. The app icon follows your phone's Material You colors.</sub>

</div>

---

## ✨ Features

| | Feature | What it does |
|---|---|---|
| ❄️ | **Background freezer** | Apps that are not on screen are frozen at kernel level. Split screen, floating windows, PiP and foldable screens are detected, so every app you can see keeps running. |
| 🛡️ | **Protected apps** | Pick apps that must keep running in the background (WhatsApp, Discord, music, alarms, VPN) with one tap. |
| 🎮 | **Game profile** | Games are detected automatically. While one is in use, the scheduler prioritizes it, background apps are frozen instantly and Android's performance mode is requested. Everything is restored when you leave the game. A floating window over the game keeps game mode on. |
| 🌡️ | **Heat protection** | The Max profile drops to Balanced when the battery gets hot (43°C by default) and returns after it cools down. |
| 🎵 | **Smart protection** | Apps playing audio or showing media controls, voice calls, the keyboard, launcher, accessibility, autofill, default dialer/SMS, live wallpaper, active VPN, assistant, NFC payment, watch companion, screen recorder, apps with an alarm set and your root manager are never frozen. |
| ⚡ | **Boost RAM** | Stops background apps, then `drop_caches` and `compact_memory`. Protected apps are left alone. |
| 🧹 | **Deep cache clean** | Cache of every app for every user (except protected apps), WebView caches, `Android/data/*/cache`, thumbnails, logs, tombstones, ANR traces and unused dexopt files. dalvik-cache is never touched. |
| ⏱️ | **Automation** | Clears RAM when it runs low and clears cache on a schedule while the screen is off. |
| 🧩 | **Light kernel tweaks** | Limits background CPU and turns off unneeded kernel logging. Every original value is backed up and restored. |
| 📊 | **Live monitor** | CPU, temperature, RAM, per-core frequency, GPU, battery and the list of frozen apps. |
| 📱 | **Home-screen app** | A tiny app (about 60 KB) is installed with the module. Its icon follows your Material You colors, and the UI has Auto, Light and Dark themes. |
| 🔘 | **Quick Settings tiles** | Focus Mode and Boost RAM right from the notification panel. |
| 💾 | **Backup & restore** | Settings and app lists in one file in your Download folder. |
| 🌐 | **English & Indonesian** | Switch in Settings → Language. |
| 🔄 | **One-tap updates** | Supports `updateJson`, so new versions show up right in your root manager. |

Nothing in your system UI, overlays or the `/system` partition is changed.

## 📱 Screens

<div align="center">

| Home | Apps | Monitor | Settings |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/home.png" width="200" alt="Home"> | <img src="docs/screenshots/apps.png" width="200" alt="Apps"> | <img src="docs/screenshots/mon.png" width="200" alt="Monitor"> | <img src="docs/screenshots/set.png" width="200" alt="Settings"> |

</div>

## 📦 Install

1. Download `Ry-Optimizer-vX.Y.Z.zip` from [Releases](https://github.com/Ryhandd/Ry-Optimizer/releases/latest).
2. Open your root manager → **Modules** → **Install from storage** → pick the ZIP.
3. The **Ry Optimizer** app appears on your home screen right away.
4. Reboot.
5. Open the app and protect the apps whose notifications matter to you.

To update later, tap **Update** on Ry Optimizer in your root manager, then reboot.

### Compatibility

| Root | Install | App | WebUI | Action button |
|---|:---:|:---:|:---:|:---:|
| KernelSU | ✅ | ✅ | ✅ built in | ✅ |
| KernelSU Next | ✅ | ✅ | ✅ built in | ✅ |
| SukiSU Ultra | ✅ | ✅ | ✅ built in | ✅ |
| APatch | ✅ | ✅ | ✅ built in | ✅ |
| Magisk 20.4+ | ✅ | ✅ | via [WebUI X](https://github.com/MMRLApp/WebUI-X-Portable) / MMRL / KsuWebUI | ✅ (Magisk 28+) |

- **Android:** 10 (API 29) or newer. The best freeze method needs Android 14+.
- **Kernel:** any. Features your kernel doesn't support are skipped automatically.
- The app needs **no root permission** of its own, so there is nothing to grant in your root manager.

## ⚙️ How it works

```mermaid
flowchart LR
    A[App switch event<br/>wm_set_resumed_activity] --> C{Daemon}
    B[Periodic tick] --> C
    C --> D[Read apps<br/>on screen]
    D --> E{Visible / protected /<br/>playing media?}
    E -- yes --> F[Thaw]
    E -- no, after grace --> G[Freeze]
    D --> H{Game in use?}
    H -- yes --> I[Game profile ON]
    H -- no --> J[Profile restored]
```

The daemon picks the safest freeze method your device supports:

| Method | Used on | Notes |
|---|---|---|
| **ActivityManager** | Android 14+ | Android's own freezer (`cmd activity freeze --sticky`): cgroup + binder freeze. Safest. |
| **cgroup v2** | Kernels with `cgroup.freeze` | Freezes the app's `uid_X` cgroup. |
| **SIGSTOP** | Fallback | `SIGSTOP` / `SIGCONT` per process. |

A watchdog restarts the daemon if anything ever kills it, and the app talks to the module through a tiny local service that only accepts Ry Optimizer commands from the Ry Optimizer app.

## 🕹️ Usage

### App and WebUI

| Page | What's there |
|---|---|
| **Home** | Focus Mode switch, frozen app count, app in use, CPU/RAM/temperature, battery, quick actions |
| **Apps** | Search, filters (running, frozen, protected, games), protect 🛡️ or mark as game 🎮 |
| **Monitor** | Live charts, per-core frequency, memory, frozen processes, device info |
| **Settings** | Every option below, theme, restart daemon, view log |

The WebUI button in KernelSU / KSU Next / APatch opens the app. Turn on **Stay in this WebUI** in Settings if you prefer the WebUI.

### Terminal

```sh
su -c sh /data/adb/modules/ry_optimizer/scripts/ctl.sh <command>
```

| Command | Does |
|---|---|
| `start` / `stop` / `restart` | Control the daemon (`stop` thaws every app) |
| `ram` / `cache` / `all` | Boost RAM, clear cache, or both |
| `freeze-now` / `thaw-now` | Freeze now / thaw briefly |
| `wl-add <pkg>` / `wl-del <pkg>` | Add / remove a protected app |
| `game-add <pkg>` / `game-del <pkg>` | Add / remove a game |
| `sys-add <pkg>` / `sys-del <pkg>` | Allow / stop freezing a system app (`sysapps` lists them) |
| `backup` / `restore` | Save / load `Download/RyOptimizer-backup.txt` |
| `set <KEY> <value>` | Change a setting |
| `live` / `info` / `apps` / `conf` | Status as JSON |
| `log` | Show the daemon log |

## 🔧 Configuration

Stored in `/data/adb/ry_optimizer/config.conf` and kept across module updates.

| Key | Default | Meaning |
|---|---|---|
| `ENABLED` | `1` | Focus Mode master switch |
| `FREEZE_MODE` | `always` | `always`, `game` (only while gaming), `off` |
| `FREEZE_METHOD` | `auto` | `auto`, `am`, `cgroup`, `signal` |
| `GRACE` | `8` | Seconds before a left app is frozen (0 while gaming) |
| `TICK` | `4` | Fallback check interval, seconds |
| `PROTECT_MEDIA` | `1` | Never freeze apps playing audio or showing media controls |
| `PROTECT_FGS` | `0` | Never freeze apps with a foreground service |
| `THAW_INTERVAL` | `0` | Thaw everything every N minutes so notifications arrive (0 = off) |
| `GAME_PROFILE` | `balanced` | `off`, `balanced`, `max` |
| `GAME_BOOST_RAM` | `1` | Boost RAM when a game starts |
| `THERMAL_LIMIT` | `43` | Battery temperature (°C) that turns Max into Balanced (0 = off) |
| `AUTO_GAME` | `1` | Detect games automatically |
| `KERNEL_TWEAK` | `1` | Light kernel tweaks |
| `AUTO_RAM` | `1` | Auto clear RAM |
| `RAM_THRESHOLD` | `15` | Available RAM (%) that triggers auto clear |
| `AUTO_CACHE_HOURS` | `12` | Auto clear cache every N hours while the screen is off (0 = off) |

Other files: `whitelist.txt` (protected apps), `games.txt` (games), `games-ignore.txt` (games you unmarked), `sysapps.txt` (system apps you allowed to freeze), `ryopt.log` (log).

## ⚠️ Good to know

> [!IMPORTANT]
> A frozen app **does not receive notifications** until you open it. Protect your chat apps, or turn on **Periodic thaw**.

> [!WARNING]
> Apps with an **alarm clock** set are protected automatically. **Reminders and timers** of other apps can still be late while the app is frozen, so protect the apps you rely on.

- Freezing saves **CPU and battery**, not RAM. For RAM, use **Boost RAM**.
- The **Max** game profile uses the `performance` governor, so the phone runs hotter and may throttle sooner. **Balanced** is better for long sessions.
- The `cgroup` / `SIGSTOP` methods (Android 13 and older) don't freeze binder. If an app hangs while talking to a frozen app, protect it.

## ❓ FAQ

<details>
<summary><b>Does it change my UI or system files?</b></summary>

No. It installs no overlays and never touches `/system`. Everything is done by a daemon through cgroups, ActivityManager and kernel values that are restored when you turn it off.
</details>

<details>
<summary><b>How do I undo everything?</b></summary>

Tap **Stop & thaw all** in Settings, or disable/remove the module. Removing the module thaws every app, restores kernel values, deletes its data folder and uninstalls the app.
</details>

<details>
<summary><b>The app says "Ry Optimizer service is not running".</b></summary>

Reboot once after installing or updating the module. The service starts at boot.
</details>

<details>
<summary><b>My game isn't detected.</b></summary>

Its developer did not declare it as a game. Open **Apps** and tap the 🎮 icon on it.
</details>

<details>
<summary><b>Something is wrong. What should I send?</b></summary>

Open **Settings → View log** and attach it, with your phone model, Android version and root manager, in [Issues](https://github.com/Ryhandd/Ry-Optimizer/issues).
</details>

## 🗂️ Project structure

```
Ry-Optimizer/
├── META-INF/               # Magisk installer
├── customize.sh            # install script (also installs the app)
├── service.sh              # starts the daemon after boot
├── action.sh               # Action button: Boost RAM
├── uninstall.sh            # thaw everything, remove data & app
├── module.prop
├── update.json             # update info for root managers
├── RyOptimizer.apk         # the home-screen app, installed from the ZIP (built from android/)
├── android/                # app source: one Activity + WebView, no dependencies
├── defaults/               # default config, games & protected apps
├── scripts/
│   ├── daemon.sh           # main daemon (events + tick)
│   ├── watchdog.sh         # restarts the daemon if it dies
│   ├── bridge.sh           # local service used by the app
│   ├── tick.awk            # freeze/thaw decision engine
│   ├── common.sh           # screen detection, freeze, thaw
│   ├── perf.sh             # game profile & kernel tweaks
│   ├── clean.sh            # Boost RAM & cache clean
│   ├── status.sh           # JSON data for the UI
│   └── ctl.sh              # command interface
├── webroot/                # UI (HTML, CSS, JS, no dependencies)
└── tests/                  # checks and module tests on a fake Android
```

## 🛠️ Building and releasing

- **App:** `bash android/build.sh` (Android SDK 36 + JDK 17, no Gradle). Output: `RyOptimizer.apk`.
- **Module ZIP (Windows):** `powershell -ExecutionPolicy Bypass -File build.ps1` → `dist/`.
- **Tests:** `bash tests/run.sh` (no phone needed), `node tests/check_i18n.js`, `python tests/check_apk.py`. They also run on every push and before every release.
- **Release:** bump `version` / `versionCode` in `module.prop` and `update.json`, add a `## vX.Y.Z` entry to `CHANGELOG.md`, commit, rebuild the app, then push a matching tag (`git tag vX.Y.Z && git push origin main --tags`). GitHub Actions builds the ZIP and publishes the release.

## 🤝 Contributors

| Contributor | Contribution |
|---|---|
| [@Ryhandd](https://github.com/Ryhandd) | Creator and maintainer |
| [@iamnotagodbutyukz-spec](https://github.com/iamnotagodbutyukz-spec) | Safer recovery of kernel and game values after a crash, plus tests ([#1](https://github.com/Ryhandd/Ry-Optimizer/pull/1)) |

Found a bug or have an improvement? Open an [issue](https://github.com/Ryhandd/Ry-Optimizer/issues) or a [pull request](https://github.com/Ryhandd/Ry-Optimizer/pulls).

---

<div align="center">

Made by **[Ryhandd](https://github.com/Ryhandd)** · If Ry Optimizer helps you, a ⭐ on this repo means a lot.

Released under the [MIT License](LICENSE).

</div>
