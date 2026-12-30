#!/usr/bin/env bash
# Ry Optimizer - module tests on a fake Android (tests/bin), no phone or root needed.
# Usage: bash tests/run.sh [test ...]     Runs on Linux and in Git Bash.
# Every test gets its own folder and processes; they run in parallel.
export MSYS=winsymlinks:sys
ROOT=$(cd "$(dirname "$0")/.." && pwd)
WORK=${RY_WORK:-$(mktemp -d)}
SH=${RY_SH:-sh}      # RY_SH=mksh tests with the shell family that Android uses
chmod +x "$ROOT"/tests/bin/* 2>/dev/null
if [ -n "$RY_SH" ]; then mkdir -p "$WORK/shbin"; ln -sf "$(command -v "$RY_SH")" "$WORK/shbin/sh"; export PATH=$WORK/shbin:$PATH; fi
SLOW=${RY_SLOW:-1}   # multiplies every timeout, for slow machines

setup() {
  T=$WORK/$1; mkdir -p "$T"; cd "$T" || exit 1
  export F=$T/fake MODDIR=$T/mod RY_DATA=$T/data RY_RUN=$T/run RY_ROOT=$T/root RY_BKDIR=$T/dl RY_PATH=$ROOT/tests/bin
  [ -d "$WORK/shbin" ] && RY_PATH=$RY_PATH:$WORK/shbin
  mkdir -p "$F" "$MODDIR" "$RY_DATA" "$RY_BKDIR" "$RY_ROOT/proc/sys/vm" "$RY_ROOT/sys/class/power_supply/battery" \
    "$RY_ROOT/dev/cpuctl/top-app" "$RY_ROOT/dev/cpuctl/background" "$RY_ROOT/sys/devices/system/cpu/cpufreq/policy0"
  cp -r "$ROOT/scripts" "$ROOT/defaults" "$ROOT/module.prop" "$ROOT/service.sh" "$ROOT/uninstall.sh" "$MODDIR/"
  cp "$ROOT/defaults/config.conf" "$RY_DATA/config.conf"; : > "$RY_DATA/whitelist.txt"; echo com.game.a > "$RY_DATA/games.txt"
  printf '%s\n' "com.chat 10101" "com.shop 10102" "com.game.a 10103" "com.game.new 10104" "com.music 10105" "com.alarmy 10106" "com.watch 10107" > "$F/pkgs"
  printf '%s\n' "PID NAME" "501 com.chat" "502 com.shop" "503 com.shop:push" "504 com.game.a" "505 com.game.new" "506 com.music" "507 com.alarmy" "601 com.video" "602 com.android.settings" > "$F/procs"
  printf '%s\n' "package:com.video uid:10201" "package:com.android.settings uid:10202" "package:com.shared.a uid:10203" "package:com.shared.b uid:10203" "package:com.noicon uid:10204" "package:com.core uid:1000" "package:com.google.android.gms uid:10205" > "$F/syspkgs"
  printf '%s\n' com.video com.android.settings com.shared.a com.core com.google.android.gms com.chat > "$F/icons"
  printf '%s\n' "com.game.a battery" "com.game.new standard" > "$F/gamemodes"
  echo com.launcher > "$F/focus"; echo com.launcher > "$F/vis"; echo Awake > "$F/screen"; echo 1 > "$F/booted"; : > "$F/calls"; : > "$F/events"
  echo 350 > "$RY_ROOT/sys/class/power_supply/battery/temp"
  echo 0.00 > "$RY_ROOT/dev/cpuctl/top-app/cpu.uclamp.min"; echo max > "$RY_ROOT/dev/cpuctl/background/cpu.uclamp.max"
  echo schedutil > "$RY_ROOT/sys/devices/system/cpu/cpufreq/policy0/scaling_governor"
  echo "schedutil performance" > "$RY_ROOT/sys/devices/system/cpu/cpufreq/policy0/scaling_available_governors"
  GOV=$RY_ROOT/sys/devices/system/cpu/cpufreq/policy0/scaling_governor; UC=$RY_ROOT/dev/cpuctl/top-app/cpu.uclamp.min
  TEMP=$RY_ROOT/sys/class/power_supply/battery/temp; STATE=$RY_DATA/state
  sed -i 's/^TICK=.*/TICK=2/; s/^GRACE=.*/GRACE=0/; s/^GAME_BOOST_RAM=.*/GAME_BOOST_RAM=0/' "$RY_DATA/config.conf"
}
ok() { echo "  ok    $1"; }
bad() { echo "  FAIL  $1"; touch "$T/failed"; }
is() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (expected '$3', got '$2')"; fi; }
yes() { local m=$1; shift; if "$@" >/dev/null 2>&1; then ok "$m"; else bad "$m"; fi; }
no() { local m=$1; shift; if "$@" >/dev/null 2>&1; then bad "$m"; else ok "$m"; fi; }
until_ok() { local m=$1 s=$2 e; shift 2; e=$((SECONDS + s * SLOW)); while ! "$@" >/dev/null 2>&1; do [ $SECONDS -ge $e ] && { bad "$m (timed out)"; return 1; }; sleep 0.3; done; ok "$m"; }
ctl() { $SH "$MODDIR/scripts/ctl.sh" "$@"; }
launch() { $SH "$MODDIR/scripts/daemon.sh" >/dev/null 2>&1 & until_ok "daemon started" 40 grep -q "Daemon started" "$RY_DATA/ryopt.log"; }
dpid() { cat "$STATE/daemon.pid" 2>/dev/null; }
frozen() { grep -q "^$1 " "$RY_RUN/frozen"; }
notfrozen() { ! frozen "$1"; }
show() { printf '%s\n' "$@" > "$F/focus.new"; cp "$F/focus.new" "$F/vis"; mv "$F/focus.new" "$F/focus"; echo "I/wm_set_resumed_activity: $1" >> "$F/events"; }
finish() { [ -n "$(dpid)" ] && kill -9 "$(dpid)" 2>/dev/null; for f in ticker logcat watchdog; do kill -9 "$(cat "$STATE/$f.pid" 2>/dev/null)" 2>/dev/null; done; }

t_01_10_cache() { # 1 symlinks, 10 protected apps & files/.cache, 14 drop_caches
  local D=$RY_ROOT/data/data
  mkdir -p "$RY_ROOT/data/user" "$RY_ROOT/proc/sys/vm"; mkdir -p "$D"; ln -s "$D" "$RY_ROOT/data/user/0"
  mkdir -p "$D/com.victim/files" "$D/com.evil/files" "$D/com.evil2/app_webview" "$D/com.evil3" "$D/com.big/cache/sub" "$D/com.chat/cache" "$D/com.music/cache" "$D/com.shop/cache" "$D/com.shop/code_cache" "$D/com.big/files/.cache" "$D/com.big/app_webview/Default/Code Cache" "$RY_ROOT/data/anr" "$RY_ROOT/data/media/0/Android/data/com.big/cache"
  echo x > "$D/com.victim/files/chat.db"; mkdir "$D/com.victim/files/Cache"; echo x > "$D/com.victim/files/Cache/keep"
  ln -s "$D/com.victim/files" "$D/com.evil/cache"; ln -s "$D/com.victim/files" "$D/com.evil3/app_webview"; ln -s "$D/com.victim" "$D/com.evil4"
  mkdir -p "$D/com.evil2/cache"; ln -s "$D/com.victim/files" "$D/com.evil2/cache/link"
  for i in $(seq 1 900); do : > "$D/com.big/cache/f$i"; done; echo x > "$D/com.big/cache/.hidden"; echo x > "$D/com.big/cache/sub/a b"
  for f in com.chat/cache/a com.music/cache/a com.shop/cache/a com.shop/code_cache/a com.big/files/.cache/a "com.big/app_webview/Default/Code Cache/a"; do echo x > "$D/$f"; done
  echo x > "$RY_ROOT/data/anr/trace"; echo x > "$RY_ROOT/data/media/0/Android/data/com.big/cache/a"
  echo com.chat > "$RY_DATA/whitelist.txt"; mkdir -p "$RY_RUN"; echo com.music > "$RY_RUN/media"
  local out; out=$(ctl cache)
  yes "1 result is valid" grep -q '"ok":true,"type":"cache"' <<< "$out"
  yes "1 file behind a symlinked cache folder survives" test -f "$D/com.victim/files/chat.db"
  yes "1 file behind a symlinked parent folder survives" test -f "$D/com.victim/files/Cache/keep"
  no "1 a link inside a cache folder is removed, not followed" test -L "$D/com.evil2/cache/link"
  is "1 real cache with 900+ files is emptied" "$(ls -A "$D/com.big/cache" | wc -l | tr -d ' ')" 0
  no "1 WebView cache of a stopped app is cleaned" test -f "$D/com.big/app_webview/Default/Code Cache/a"
  no "1 external cache is cleaned" test -f "$RY_ROOT/data/media/0/Android/data/com.big/cache/a"
  no "1 ANR traces are cleaned" test -f "$RY_ROOT/data/anr/trace"
  no "10 cache of a running, unprotected app is cleaned" test -f "$D/com.shop/cache/a"
  yes "10 code_cache of a running app is kept" test -f "$D/com.shop/code_cache/a"
  yes "10 cache of a protected app is kept" test -f "$D/com.chat/cache/a"
  yes "10 cache of an app playing media is kept" test -f "$D/com.music/cache/a"
  yes "10 files/.cache is kept" test -f "$D/com.big/files/.cache/a"
  $SH "$MODDIR/scripts/clean.sh" ram quiet >/dev/null
  no "14 automatic RAM boost does not drop the page cache" test -f "$RY_ROOT/proc/sys/vm/drop_caches"
  yes "14 it still stops background apps" grep -q "activity kill com.shop" "$F/calls"
  no "14 it does not stop protected apps" grep -q "activity kill com.chat" "$F/calls"
  out=$(ctl ram)
  is "14 the Boost RAM button does drop it" "$(cat "$RY_ROOT/proc/sys/vm/drop_caches")" 3
}

t_03_uninstall() { # 3 the app is removed with the module
  export RY_SVC=$T/service.d RY_MODS=$T/adb RY_WAIT=0; local C=$RY_SVC/ry_optimizer_cleanup.sh
  echo > "$F/booted"; PATH=$RY_PATH:$PATH $SH "$MODDIR/uninstall.sh"
  yes "3 early boot: cleanup script is left behind" test -x "$C"
  no "3 early boot: pm is not called" grep -q "pm uninstall" "$F/calls"
  no "3 module data is removed" test -d "$RY_DATA"
  cp "$C" "$T/copy.sh"
  PATH=$RY_PATH:$PATH $SH "$C"; sleep 1; no "3 waits until Android has started" grep -q "pm uninstall" "$F/calls"
  echo 1 > "$F/booted"
  until_ok "3 the app is uninstalled after boot" 15 grep -q "pm uninstall com.ryhandd.ryoptimizer" "$F/calls"
  until_ok "3 the cleanup script deletes itself" 10 test ! -e "$C"
  : > "$F/calls"; cp "$T/copy.sh" "$C"; mkdir -p "$RY_MODS/modules/ry_optimizer"; : > "$RY_MODS/modules/ry_optimizer/module.prop"
  PATH=$RY_PATH:$PATH $SH "$C"; until_ok "3 cleanup after a reinstall finishes" 10 test ! -e "$C"
  no "3 reinstalled module keeps its app" grep -q "pm uninstall" "$F/calls"
  mkdir -p "$RY_DATA/state"; PATH=$RY_PATH:$PATH $SH "$MODDIR/uninstall.sh"
  yes "3 removal while Android runs uninstalls right away" grep -q "pm uninstall" "$F/calls"
}

t_04_07_game() { # 4 stuck profile, 7 user's game mode
  sed -i 's/^GAME_PROFILE=.*/GAME_PROFILE=max/' "$RY_DATA/config.conf"
  launch; show com.game.a
  until_ok "4 max profile is applied in the game" 30 grep -q performance "$GOV"
  until_ok "4 top-app gets a boost" 5 grep -qx 60 "$UC"
  until_ok "7 performance mode is requested" 10 grep -q "^com.game.a performance" "$F/gamemodes"
  kill -9 "$(dpid)"; show com.launcher; sleep 1
  is "4 (daemon killed: the profile is stuck)" "$(cat "$GOV")" performance
  : > "$RY_DATA/ryopt.log"; launch
  is "4 the new daemon restores the governor" "$(cat "$GOV")" schedutil
  is "4 and the boost" "$(cat "$UC")" 0
  is "7 the user's own game mode is back" "$(tail -n 1 "$F/gamemodes")" "com.game.a battery"
  show com.game.a; until_ok "4 a second session works" 30 grep -q performance "$GOV"
  show com.launcher; until_ok "4 leaving the game restores it" 30 grep -q schedutil "$GOV"
  until_ok "7 leaving the game restores the mode" 10 bash -c "tail -n 1 '$F/gamemodes' | grep -q 'com.game.a battery'"
  # New boot: old kernel backups are dropped. Soft reboot: they are kept.
  finish; echo "x stale" > "$STATE/bk_game"; echo "com.game.a standard" > "$STATE/gamemode"; echo boot1 > "$T/bid"; export RY_BOOTID=$T/bid RY_WAIT=0 PATH=$RY_PATH:$PATH
  printf 'exit 0\n' > "$MODDIR/scripts/ctl.sh"
  $SH "$MODDIR/service.sh"; no "4 a reboot drops old backups" test -f "$STATE/bk_game"; yes "4 a reboot keeps the saved game mode" test -f "$STATE/gamemode"
  echo "x fresh" > "$STATE/bk_game"; echo "com.game.a standard" > "$STATE/gamemode"; $SH "$MODDIR/service.sh"; yes "4 a soft reboot keeps them" test -f "$STATE/bk_game"; yes "4 a soft reboot keeps the game mode" test -f "$STATE/gamemode"
}

t_24_recovery() { # stale kernel backup, stale game marker, kernel tweak turned on during a game
  local U=$RY_ROOT/dev/cpuctl/background/cpu.uclamp.max
  sed -i 's/^KERNEL_TWEAK=.*/KERNEL_TWEAK=0/; s/^GAME_PROFILE=.*/GAME_PROFILE=off/' "$RY_DATA/config.conf"
  mkdir -p "$STATE"; echo 80 > "$U"; echo 40 > "$U"; echo "$U 80" > "$STATE/bk_kernel"
  launch
  is "24 turning kernel tweaks off restores the old backup on start" "$(cat "$U")" 80
  rm -f "$STATE/bk_kernel"; echo 80 > "$U"
  show com.game.a; until_ok "24 game marker is written" 15 grep -qx com.game.a "$STATE/game"
  kill -9 "$(dpid)"; show com.launcher; : > "$RY_DATA/ryopt.log"; launch
  no "24 a stale game marker is cleared after a crash" test -e "$STATE/game"
  ctl set GAME_PROFILE max >/dev/null; until_ok "24 max profile is saved" 10 test ! -e "$STATE/reload"
  show com.game.a; until_ok "24 max applies without kernel tweaks" 30 grep -q performance "$GOV"
  ctl set KERNEL_TWEAK 1 >/dev/null; until_ok "24 kernel tweaks are switched on" 10 test -s "$STATE/bk_kernel"
  show com.launcher; until_ok "24 leaving the game finishes" 15 test ! -e "$STATE/game"
  ctl stop >/dev/null; is "24 original value survives a game with tweaks turned on" "$(cat "$U")" 80
}

t_08_protect() { # 8 automatic protection
  printf 'assistant=com.assist/.A\nnfc_payment_default_component=com.pay/.Hce\nenabled_notification_listeners=com.band/.L:com.wear/com.wear.X\ndefault_input_method=com.kb/.I\n' > "$F/settings"
  echo "com.watch aa:bb:cc:dd:ee:ff" > "$F/companion"
  echo "Association{mId=1, mUserId=0, mPackageName='com.watch2', mDeviceMacAddress=x}" >> "$F/companion"
  cat > "$F/alarm" <<'X'
    RTC_WAKEUP #1: Alarm{57ab type 0 origWhen 1766 whenElapsed 99 com.shop}
      tag=*walarm*:com.shop/.Sync
    RTC_WAKEUP #0: Alarm{12cd type 0 origWhen 1766 whenElapsed 99 com.alarmy}
      tag=*walarm*:com.alarmy/.Ring
      Alarm clock:
        triggerTime=2026-12-24 06:00:00.000
X
  printf 'MEDIA PROJECTION MANAGER (dumpsys media_projection)\nMedia Projection: \n(com.recorder, uid=10300): TYPE_SCREEN_CAPTURE\n' > "$F/projection"
  $SH -c '. "$MODDIR/scripts/common.sh"; load_conf; refresh_prot'
  for p in com.assist:assistant com.pay:"NFC payment" com.wallet:wallet com.band:"notification listener" com.wear:"second listener" com.watch:"watch companion" com.watch2:"watch companion, new format" com.alarmy:"app with an alarm set" com.recorder:"screen recorder" com.kb:keyboard com.launcher:launcher com.ryhandd.ryoptimizer:"our app"; do
    yes "8 ${p#*:} is protected" grep -qx "${p%%:*}" "$RY_RUN/prot"
  done
  no "8 an ordinary background alarm does not protect" grep -qx com.shop "$RY_RUN/prot"
}

t_09_thermal() { # 9 heat guard
  sed -i 's/^GAME_PROFILE=.*/GAME_PROFILE=max/' "$RY_DATA/config.conf"
  launch; show com.game.a
  until_ok "9 cool battery: max" 30 grep -q performance "$GOV"
  echo 430 > "$TEMP"; until_ok "9 at 43C it drops to balanced" 30 grep -q schedutil "$GOV"
  until_ok "9 balanced boost instead" 10 grep -qx 25 "$UC"
  yes "9 the app is told about it" grep -q '"prof":"balanced","hot":1' <<< "$(ctl live)"
  echo 415 > "$TEMP"; sleep $((6 * SLOW)); is "9 no flapping just below the limit" "$(cat "$GOV")" schedutil
  echo 400 > "$TEMP"; until_ok "9 max comes back at 40C" 30 grep -q performance "$GOV"
  echo 500 > "$TEMP"; until_ok "9 hot again" 30 grep -q schedutil "$GOV"
  ctl set THERMAL_LIMIT 0 >/dev/null; until_ok "9 switched off: max comes back even when hot" 30 grep -q performance "$GOV"
  sleep $((5 * SLOW)); is "9 and it stays" "$(cat "$GOV")" performance
}

t_11_watchdog() { # 11 back-off. A fake clock runs 15 s per call.
  mkdir -p "$T/clock"; echo 1000 > "$T/now"
  printf '#!/bin/sh\nn=$(($(cat "%s") + 15)); echo $n > "%s"\ncase "$*" in *%%s*) echo $n ;; *) echo now ;; esac\n' "$T/now" "$T/now" > "$T/clock/date"; chmod +x "$T/clock/date"
  printf 'exit 1\n' > "$MODDIR/scripts/daemon.sh"
  RY_PATH=$T/clock:$RY_PATH RY_WDT=0.05 $SH "$MODDIR/scripts/watchdog.sh" >/dev/null 2>&1 & local w=$!
  until_ok "11 keeps trying" 45 grep -q "try 7" "$RY_DATA/ryopt.log"
  kill -9 $w; is "11 waits longer after every failure" "$(sed -n 's/.*next in \([0-9]*\)s.*/\1/p' "$RY_DATA/ryopt.log" | head -n 6 | tr '\n' ' ')" "30 60 120 240 480 900 "
}

t_12_13_light() { # 12 slower while the screen is off, 13 hot files in RAM
  launch
  until_ok "13 background apps get frozen" 30 frozen com.shop
  local pid0; pid0=$(dpid)
  is "12 normal interval with the screen on" "$(cat "$RY_RUN/iv")" 2
  echo Asleep > "$F/screen"; echo "I/power_screen_state: [0,2]" >> "$F/events"
  until_ok "12 screen off: 20 s interval" 30 grep -qx 20 "$RY_RUN/iv"
  show com.shop; until_ok "12 opening an app still thaws it at once" 12 notfrozen com.shop
  echo Awake > "$F/screen"; echo "I/power_screen_state: [1,0]" >> "$F/events"
  until_ok "12 screen on: normal again" 12 grep -qx 2 "$RY_RUN/iv"
  sleep $((2 * SLOW)); is "12 the same daemon is still running" "$(dpid) $(kill -0 "$pid0" 2>/dev/null && echo alive)" "$pid0 alive"
  local f l=""; for f in vis focus ps act seen media prot frozen launcher; do [ -e "$STATE/$f" ] && l="$l $f"; done
  is "13 nothing rewritten on every check is in /data" "$l" ""
  yes "13 it is in the RAM folder" test -s "$RY_RUN/ps"
  ctl stop >/dev/null; is "12 stop thaws everything" "$(wc -c < "$RY_RUN/frozen" | tr -d ' ')" 0
}

t_15_games() { # 15 automatic game detection
  launch; show com.game.new
  until_ok "15 a new game is detected when opened" 30 grep -qx com.game.new "$RY_DATA/games.txt"
  until_ok "15 and gets game mode right away" 15 grep -qx com.game.new "$STATE/game"
  show com.shop; sleep $((5 * SLOW)); no "15 a normal app is not" grep -qx com.shop "$RY_DATA/games.txt"
  ctl game-del com.game.new >/dev/null; is "15 the app scan respects an unmarked game" "$(ctl game-auto com.game.new com.other)" '{"ok":true,"added":1}'
  no "15 the unmarked game stays unmarked" grep -qx com.game.new "$RY_DATA/games.txt"
  ctl game-add com.game.new >/dev/null; yes "15 marking it by hand works" grep -qx com.game.new "$RY_DATA/games.txt"
  no "15 and forgets the exclusion" grep -qx com.game.new "$RY_DATA/games-ignore.txt"
  ctl set AUTO_GAME 0 >/dev/null; is "15 switched off" "$(ctl game-auto com.third)" '{"ok":true,"added":0}'
}

t_17_backup() { # 17 backup & restore, checked settings
  ctl wl-add com.chat com.bank >/dev/null; ctl game-del com.game.a >/dev/null; ctl sys-add com.video >/dev/null; ctl set GRACE 33 >/dev/null
  yes "17 backup is written" grep -q '"ok":true' <<< "$(ctl backup)"
  cat "$RY_DATA"/{config.conf,whitelist.txt,games.txt,games-ignore.txt,sysapps.txt} > "$T/before"
  ctl set GRACE 5 >/dev/null; ctl wl-del com.chat >/dev/null; ctl game-add com.game.a >/dev/null; ctl sys-del com.video >/dev/null
  yes "17 restore works" grep -q '"skipped":0' <<< "$(ctl restore)"
  cat "$RY_DATA"/{config.conf,whitelist.txt,games.txt,games-ignore.txt,sysapps.txt} > "$T/after"
  # Only the order of a list may change
  yes "17 everything is exactly as before" cmp <(sort "$T/before") <(sort "$T/after")
  printf '%s\n' '# Ry Optimizer backup x' 'set GRACE 9;reboot' 'set GRACE $(reboot)' 'set PATH x' 'set TICK 99999' 'protect ../../x' 'protect a;b' 'game com.ok.game' 'rm -rf /' > "$RY_BKDIR/RyOptimizer-backup.txt"
  is "17 a tampered backup: only the valid line is used" "$(ctl restore)" '{"ok":true,"items":1,"skipped":7}'
  no "17 nothing else got into the settings" grep -q 'reboot\|99999\|PATH' "$RY_DATA/config.conf"
  echo hello > "$RY_BKDIR/RyOptimizer-backup.txt"; yes "17 a different file is refused" grep -q 'not a Ry Optimizer' <<< "$(ctl restore)"
  yes "17 lists untouched by the refused file" grep -qx com.ok.game "$RY_DATA/games.txt"
  yes "17 out-of-range setting is refused" grep -q 'invalid value' <<< "$(ctl set TICK 1)"
  yes "17 unknown setting is refused" grep -q 'invalid key' <<< "$(ctl set FOO 1)"
}

t_19_system() { # 19 opt-in system apps
  is "19 only safe apps with an icon are offered" "$(ctl sysapps | grep -o '"p":"[^"]*"' | tr '\n' ' ')" '"p":"com.video" '
  launch; sleep $((5 * SLOW))
  yes "19 user apps are frozen" frozen com.shop
  no "19 system apps are not, by default" frozen com.video
  yes "19 a critical app is refused" grep -q '"ok":false' <<< "$(ctl sys-add com.android.settings)"
  echo com.android.settings >> "$RY_DATA/sysapps.txt"; ctl sys-add com.video >/dev/null
  until_ok "19 the chosen app is frozen" 30 frozen com.video
  no "19 settings is not, even if written into the file by hand" frozen com.android.settings
  ctl sys-del com.video >/dev/null; until_ok "19 unpicking thaws it" 30 notfrozen com.video
}

t_22_robust() { # one daemon at a time, files damaged by a forced power-off
  local i; cp "$MODDIR/module.prop" "$MODDIR/defaults/module.prop"; cp "$MODDIR/module.prop" "$T/prop"
  head -c 300 /dev/zero > "$MODDIR/module.prop"; head -c 200 /dev/zero > "$RY_DATA/config.conf"; printf 'com.chat\n\0\0\0com.bank\n' > "$RY_DATA/whitelist.txt"
  if command -v flock >/dev/null; then
    for i in 1 2 3 4 5 6 7 8; do $SH "$MODDIR/scripts/daemon.sh" >/dev/null 2>&1 & done
    until_ok "22 daemon started" 40 grep -q "Daemon started" "$RY_DATA/ryopt.log"; sleep $((3 * SLOW))
    is "22 8 started at once: one keeps running" "$(grep -c "Daemon started" "$RY_DATA/ryopt.log")" 1
  else echo "  skip  22 one daemon at a time (no flock here)"; launch; fi
  yes "22 blank module.prop is repaired" grep -qx id=ry_optimizer "$MODDIR/module.prop"
  is "22 nothing but the description differs" "$(diff <(grep -v ^desc "$T/prop") <(grep -v ^desc "$MODDIR/module.prop"))" ""
  yes "22 blank settings are back at the defaults" grep -qx ENABLED=1 "$RY_DATA/config.conf"
  is "22 the readable part of a list is kept" "$(tr '\n' ' ' < "$RY_DATA/whitelist.txt")" "com.chat com.bank "
  local p pids=""; for i in 1 2 3 4 5 6 7 8; do ctl sysapps >/dev/null 2>>"$T/race.err" & pids="$pids $!"; done
  for p in $pids; do wait "$p"; done
  no "22 parallel app checks do not clash" test -s "$T/race.err"
}

t_23_really_frozen() { # a ROM that says "Freezing process" but does not (ColorOS 17)
  local C=$RY_ROOT/sys/fs/cgroup/apps P=$RY_ROOT/sys/fs/cgroup/apps/uid_10102/pid_502/cgroup.freeze; mkdir -p "$RY_ROOT/proc/502" "$C/uid_10102/pid_502"
  echo "0::/apps/uid_10102/pid_502" > "$RY_ROOT/proc/502/cgroup"; echo 0 > "$C/uid_10102/pid_502/cgroup.freeze"; echo 0 > "$C/uid_10102/cgroup.freeze"
  launch; until_ok "23 switches to cgroup and really freezes" 40 grep -qx 1 "$P"
  is "23 only that process, not the whole app" "$(cat "$C/uid_10102/cgroup.freeze")" 0
  yes "23 the log says why" grep -q "does not really freeze" "$RY_DATA/ryopt.log"
  until_ok "23 listed with the method that works" 10 grep -q "^com.shop 502 10102 cgroup" "$RY_RUN/frozen"
  show com.shop; until_ok "23 opening the app thaws it" 20 grep -qx 0 "$P"
  show com.launcher; until_ok "23 frozen again after leaving" 40 grep -qx 1 "$P"
  ctl stop >/dev/null; is "23 stop thaws it" "$(cat "$P")" 0
}

ALL=$(declare -F | sed -n 's/^declare -f t_//p')
echo "Work folder: $WORK"
for t in ${*:-$ALL}; do
  ( setup "$t"; "t_$t"; finish; : ) > "$WORK/$t.out" 2>&1 &
done
wait
rc=0
for t in ${*:-$ALL}; do
  echo "== $t"; cat "$WORK/$t.out"
  { [ -f "$WORK/$t/failed" ] || ! grep -q '^  ok' "$WORK/$t.out"; } && rc=1
done
[ $rc = 0 ] && echo "ALL TESTS PASSED ($(cat "$WORK"/*.out | grep -c '^  ok') checks)" || echo "SOME TESTS FAILED"
exit $rc
