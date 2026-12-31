# Changelog

## v1.2.1

A stability update, contributed by [@iamnotagodbutyukz-spec](https://github.com/iamnotagodbutyukz-spec) in [#1](https://github.com/Ryhandd/Ry-Optimizer/pull/1). Thank you!

### Fixed
- If the daemon was killed and the kernel tweaks were turned off before it came back, the original kernel values were not restored.
- Turning the kernel tweaks on during a game saved the game's values as the phone's originals, so the wrong values came back later.
- After a crash, a game could stay marked as running.
- Checking system apps several times at once could fail.

## v1.2.0

### New
- **Automatic game detection.** New games are marked by themselves when you open them (Android 13+) or when you open the app (Android 10+). A game you unmark stays unmarked.
- **Heat protection.** The Max game profile drops to Balanced when the battery reaches 43°C and returns after it cools down by 3°C. Adjustable in Settings.
- **Quick Settings tiles** for Focus Mode and Boost RAM. Add them from Settings → Quick Settings tiles.
- **Backup & restore** of settings, protected apps and games, in `Download/RyOptimizer-backup.txt`.
- **Indonesian language**, next to English, in Settings → Language.
- **System apps (optional).** Pick system apps such as YouTube to freeze, under Apps → System. Nothing is picked by default, and apps your phone depends on are not offered.
- **More automatic protection:** apps with an alarm set, screen recorders, NFC payment and wallet, watch companions, apps that read notifications, the assistant and call screening.

### Fixed
- **Clear cache could delete another app's files** if an app had turned its cache folder into a link. Links are never followed now.
- **Apps were not really frozen on some ROMs** (seen on ColorOS 17): Android reported success without freezing anything. Ry Optimizer now checks in the kernel and switches to a method that works. The new cgroup layout of Android 17 is supported.
- **After a forced power-off** (holding the power button), `module.prop` or the settings could come back blank, and the module could disappear from the root manager. Files are written safely now, and damaged ones repair themselves.
- Changing the check interval could stop the daemon itself on Android, so freezing paused until the watchdog restarted it.
- Two daemons could start in the same second at boot and work against each other.
- The app crashed on Android 10.
- Removing the module left the app behind. It is uninstalled at the next boot now.
- If the daemon was killed during a game, the game profile stayed on after leaving it.
- Android's own Game Mode setting of a game was overwritten. Your choice is restored now.
- The app showed the version of the previous release.
- Protecting many suggested apps at once could fail.

### Lighter and safer
- Checks run 5 times less often while the screen is off. App switches still react instantly.
- Files that change on every check are kept in RAM instead of storage.
- Clear cache skips protected apps and apps playing media, and no longer touches `files/.cache`.
- The automatic RAM boost no longer drops the page cache, which made games load slower. The Boost RAM button still does.
- If the daemon keeps failing, the watchdog waits longer between restarts.
- Every setting is checked before it is saved.

## v1.1.1

### Changed
- **The app now lives inside the module ZIP only**, the same way AZenith does it. There is no separate APK in the release any more: flashing or updating the module installs the app straight from the ZIP, with nothing extra to download.
- **Updating replaces the old app automatically.** The app already on your phone (from v1.1.0 or a manual install) is replaced in place, so your home-screen icon and theme choice stay. If the old copy was signed with a different key, it is removed first and the new one installed.
- The installer cleans up after itself: the APK is not kept in the module folder once the app is installed.

## v1.1.0

A big update: Ry Optimizer now has its own app, is fully in English, and every feature was re-tested on a real device (Android 17, KernelSU Next).

### New
- **Home-screen app.** A tiny app (about 50 KB) is installed together with the module and appears on your home screen right away, on install and on every update. It needs no root permission of its own.
- **The WebUI button opens the app.** In KernelSU / KSU Next / APatch, tapping WebUI opens the Ry Optimizer app. Turn on *Stay in this WebUI* in Settings to keep using the WebUI.
- **Themed icon.** The app icon follows your Material You colors (Android 12+) and supports themed icons (Android 13+).
- **Light / Dark / Auto theme** in Settings.
- **Fully English** UI, installer, logs and docs.

### Fixed
- Protecting apps, marking games, *Freeze now* and *Thaw briefly* did nothing in the WebUI. They work now.
- Music players were frozen while playing on Android 16+. Apps playing audio, showing media controls or in a voice call are now always protected.
- A root manager with a randomized package name (KSU Next "hide manager") could be frozen. Any app that opens the Ry Optimizer UI is now protected automatically.
- Game mode stayed on for about 20 seconds after leaving a game on ColorOS. It now turns off within about 3 seconds.
- Opening a floating window over a game turned game mode off. Game mode now stays on.
- ColorOS overwrites the scheduler boost during games; the game profile is now re-applied on every tick and never lowers a boost the ROM already applies.
- After a game, `top-app` uclamp could stay at `max` (a launch boost value was backed up by mistake). It is always restored to 0 now.
- Clear cache took about 60 seconds; it now takes a few seconds.
- The UI used a lot of CPU while open. It now stays around 3-10%.
- Settings can no longer be saved before they are loaded.

### Changed
- Simpler installer output that looks clean on every screen size and DPI.
- Root manager detection recognizes KernelSU Next and SukiSU Ultra.

## v1.0.1

Daemon and WebUI fixes.

- The daemon no longer dies silently. When started from the WebUI it belonged to the root manager app's process group and was killed or frozen together with it. It now moves itself to the root cgroup.
- New watchdog: the daemon is restarted automatically if it dies, unless you pressed Stop.
- Stale pid and lock files from the previous boot are cleared at boot, and every pid is checked to really belong to Ry Optimizer.
- If the FIFO or logcat fails, the daemon switches to polling and restarts the event watcher instead of stopping.
- The app in use is detected from two sources, so it is never frozen on ROMs with a different dumpsys format.
- WebUI: *Start daemon* button when the daemon is off, auto-start when the WebUI opens, real results and errors for Restart/Stop, and the UI can no longer hang when the root manager doesn't respond.
- Faster, safer cache cleaning, always-valid JSON, and shell errors shown in *View log*.

## v1.0.0

First release.

- Background freezer: only the app on screen runs (split screen, floating windows, PiP and foldable screens supported).
- Three automatic freeze methods: ActivityManager (Android 14+), cgroup v2, SIGSTOP.
- Instant app-switch detection through system events.
- Protected apps from the WebUI, plus automatic protection for the keyboard, launcher, accessibility, autofill, default dialer/SMS, VPN and media players.
- Balanced and Max game profiles (uclamp/schedtune, CPU/GPU governor, Android 12+ performance mode, touch panel game mode).
- Clear RAM and deep cache clean (dalvik-cache untouched).
- Auto clear RAM when memory runs low and auto clear cache while the screen is off.
- Reversible light kernel tweaks.
- Periodic thaw so notifications of frozen apps still arrive.
- WebUI: Home, Apps, live Monitor, Settings.
- Action button (Magisk 28+, KernelSU, APatch) for a quick RAM boost.
- Updates from the root manager through `updateJson`.
