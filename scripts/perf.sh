#!/system/bin/sh
# Ry Optimizer - game profile & light kernel tweaks
# Every original value is backed up and restored (100% reversible).
# Sourced by daemon.sh and ctl.sh (common.sh must be sourced first).
# RY_ROOT is empty on a real device; the tests point it to a fake /dev, /proc and /sys.

BK_GAME=$STATE/bk_game
BK_KERN=$STATE/bk_kernel

# bk_write <file> <backup> <value>
bk_write() {
  [ -e "$1" ] || return 0
  if ! grep -q "^$1 " "$2" 2>/dev/null; then
    case "$1" in
      # ROMs briefly raise uclamp.min while launching an app (launch boost).
      # The real default is always 0, so never back up that transient value.
      *uclamp.min) echo "$1 0" >> "$2" ;;
      *) echo "$1 $(head -n 1 "$1" 2>/dev/null)" >> "$2" ;;
    esac
  fi
  echo "$3" > "$1" 2>/dev/null
}

# bk_raise <file> <backup> <value>: like bk_write but only RAISES the value.
# If the ROM already applies a higher boost (e.g. "max"), leave it.
bk_raise() {
  [ -e "$1" ] || return 0
  cur=$(head -n 1 "$1" 2>/dev/null); cur=${cur%%.*}
  [ "$cur" = max ] && { bk_write "$1" "$2" max; return 0; }
  [ "${cur:-0}" -ge "$3" ] 2>/dev/null && return 0
  bk_write "$1" "$2" "$3"
}

bk_restore() {
  [ -f "$1" ] || return 0
  while read -r f v; do
    [ -n "$f" ] && echo "$v" > "$f" 2>/dev/null
  done < "$1"
  rm -f "$1"
}

# Set a governor if the device offers it
_set_gov() {
  d=${1%/*}
  for a in "$d/scaling_available_governors" "$d/available_governors"; do
    [ -f "$a" ] && grep -qw "$2" "$a" && { bk_write "$1" "$3" "$2"; return; }
  done
}

EFF=""   # profile really applied right now: "", balanced or max
HOT=0    # 1 while the thermal guard holds the max profile back

# Battery temperature in whole degrees C (sysfs reports tenths, some kernels thousandths)
bat_temp() {
  v=$(cat "$RY_ROOT/sys/class/power_supply/battery/temp" 2>/dev/null)
  case "$v" in ''|*[!0-9]*) echo 0; return ;; esac
  if [ "$v" -ge 10000 ]; then echo $((v / 1000)); elif [ "$v" -ge 100 ]; then echo $((v / 10)); else echo "$v"; fi
}

# Thermal guard: max runs as balanced while the battery is hot, and comes back
# only after it cooled down by 3 degrees (no flapping around the limit).
want_profile() {
  WANT=$GAME_PROFILE
  [ "$WANT" = max ] && [ "${THERMAL_LIMIT:-0}" -gt 0 ] 2>/dev/null || { HOT=0; return 0; }
  bt=$(bat_temp)
  if [ "$bt" -ge "$THERMAL_LIMIT" ]; then
    [ $HOT = 0 ] && log "Battery at ${bt}C: max profile lowered to balanced"
    HOT=1
  elif [ $HOT = 1 ] && [ "$bt" -le $((THERMAL_LIMIT - 3)) ]; then
    HOT=0; log "Battery cooled down to ${bt}C: max profile is back"
  fi
  [ $HOT = 1 ] && WANT=balanced
  return 0
}

game_on() {
  GAME_PKG=$1
  echo "$GAME_PKG" > "$STATE/game"
  log "Game detected: $GAME_PKG (profile $GAME_PROFILE)"
  [ "$GAME_PROFILE" = off ] && return 0
  game_apply
  if [ "$GAME_BOOST_RAM" = 1 ]; then
    sh "$MODDIR/scripts/clean.sh" ram quiet >/dev/null 2>&1 &
  fi
}

# Android 12+ game mode API: ask for performance mode, remember what the user had
game_mode_on() {
  [ -f "$STATE/gamemode" ] && return 0
  cur=$(cmd game list-modes "$GAME_PKG" 2>/dev/null | sed -n 's/.*current mode: \([a-z]*\).*/\1/p' | head -n 1)
  case "$cur" in performance|unsupported) return 0 ;; esac
  # Written first: if we get killed in between, the user's mode is still restored
  echo "$GAME_PKG ${cur:-standard}" > "$STATE/gamemode"
  cmd game mode performance "$GAME_PKG" >/dev/null 2>&1 || rm -f "$STATE/gamemode"
}
game_mode_off() {
  [ -f "$STATE/gamemode" ] || return 0
  read -r gp gm < "$STATE/gamemode"
  [ -n "$gm" ] && cmd game mode "$gm" "$gp" >/dev/null 2>&1
  rm -f "$STATE/gamemode"
}

# Undo the scheduler/governor values of the game profile
game_undo() {
  bk_restore "$BK_GAME"
  if [ -f "$STATE/fixedperf" ]; then
    cmd power set-fixed-performance-mode-enabled false >/dev/null 2>&1
    rm -f "$STATE/fixedperf"
  fi
  EFF=""
  rm -f "$RUN/prof"
}

# Game profile values. Applied when a game starts AND on every tick while it runs,
# because some ROMs (ColorOS/OxygenOS) overwrite scheduler values periodically.
game_apply() {
  [ -n "$GAME_PKG" ] && [ "$GAME_PROFILE" != off ] || return 0
  want_profile
  if [ "$WANT" != "$EFF" ]; then
    [ -n "$EFF" ] && game_undo
    EFF=$WANT
    echo "$EFF $HOT" > "$RUN/prof"
    if [ "$EFF" = max ]; then
      echo 1 > "$STATE/fixedperf"
      cmd power set-fixed-performance-mode-enabled true >/dev/null 2>&1 || rm -f "$STATE/fixedperf"
    fi
    game_mode_on
  fi
  if [ "$EFF" = max ]; then UMIN=60; SBOOST=30; else UMIN=25; SBOOST=10; fi
  R=$RY_ROOT
  # Scheduler: prioritize top-app (the game) via uclamp / schedtune
  bk_raise "$R/dev/cpuctl/top-app/cpu.uclamp.min" "$BK_GAME" "$UMIN"
  bk_write "$R/dev/cpuctl/top-app/cpu.uclamp.latency_sensitive" "$BK_GAME" 1
  bk_raise "$R/dev/stune/top-app/schedtune.boost" "$BK_GAME" "$SBOOST"
  bk_write "$R/dev/stune/top-app/schedtune.prefer_idle" "$BK_GAME" 1
  # Limit background work harder while gaming
  bk_write "$R/dev/cpuctl/background/cpu.uclamp.max" "$BK_GAME" 20
  bk_write "$R/dev/cpuctl/system-background/cpu.uclamp.max" "$BK_GAME" 40
  # Touch: touch panel game mode (OPPO/realme/OnePlus)
  bk_write "$R/proc/touchpanel/game_switch_enable" "$BK_GAME" 1
  if [ "$EFF" = max ]; then
    for g in "$R"/sys/devices/system/cpu/cpufreq/policy*/scaling_governor; do
      [ -f "$g" ] && _set_gov "$g" performance "$BK_GAME"
    done
    for g in "$R"/sys/class/kgsl/kgsl-3d0/devfreq/governor "$R"/sys/class/devfreq/*gpu*/governor "$R"/sys/class/devfreq/*mali*/governor; do
      [ -f "$g" ] && _set_gov "$g" performance "$BK_GAME"
    done
  fi
}

game_off() {
  log "Left game: $GAME_PKG, profile restored"
  game_undo
  game_mode_off
  GAME_PKG=""; HOT=0
  rm -f "$STATE/game"
  # Re-apply the kernel tweak's background uclamp if enabled
  [ "$KERNEL_TWEAK" = 1 ] && kernel_apply
}

# The daemon was killed during a game: put everything back
game_recover() {
  [ -f "$BK_GAME" ] || [ -f "$STATE/fixedperf" ] || [ -f "$STATE/gamemode" ] || [ -f "$STATE/game" ] || return 0
  game_undo
  game_mode_off
  rm -f "$STATE/game"
  log "Restored the game profile left by an interrupted session"
}

# Always-on light kernel tweaks (less background work & debug overhead)
kernel_apply() {
  bk_write $RY_ROOT/dev/cpuctl/background/cpu.uclamp.max "$BK_KERN" 40
  bk_write $RY_ROOT/dev/cpuctl/system-background/cpu.uclamp.max "$BK_KERN" 60
  bk_write $RY_ROOT/dev/stune/background/schedtune.boost "$BK_KERN" 0
  bk_write $RY_ROOT/proc/sys/kernel/printk "$BK_KERN" "0 0 0 0"
  bk_write $RY_ROOT/proc/sys/kernel/sched_schedstats "$BK_KERN" 0
  bk_write $RY_ROOT/proc/sys/vm/stat_interval "$BK_KERN" 10
  for q in $RY_ROOT/sys/block/sd*/queue/iostats $RY_ROOT/sys/block/mmcblk*/queue/iostats; do
    [ -f "$q" ] && bk_write "$q" "$BK_KERN" 0
  done
  KERN_ON=1
}

kernel_restore() {
  bk_restore "$BK_KERN"
  KERN_ON=0
}
