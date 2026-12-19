#!/system/bin/sh
# Ry Optimizer - game profile & light kernel tweaks
# Every original value is backed up and restored (100% reversible).
# Sourced by daemon.sh (common.sh must be sourced first).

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

game_on() {
  GAME_PKG=$1
  echo "$GAME_PKG" > "$STATE/game"
  log "Game detected: $GAME_PKG (profile $GAME_PROFILE)"
  [ "$GAME_PROFILE" = off ] && return 0

  if [ "$GAME_PROFILE" = max ]; then UMIN=60; SBOOST=30; else UMIN=25; SBOOST=10; fi

  game_apply
  if [ "$GAME_PROFILE" = max ]; then
    cmd power set-fixed-performance-mode-enabled true >/dev/null 2>&1 && echo 1 > "$STATE/fixedperf"
  fi

  # Official Android 12+ API: tell the game it runs in performance mode
  cmd game mode performance "$GAME_PKG" >/dev/null 2>&1

  if [ "$GAME_BOOST_RAM" = 1 ]; then
    sh "$MODDIR/scripts/clean.sh" ram quiet >/dev/null 2>&1 &
  fi
}

# Game profile values. Applied when a game starts AND on every tick while it runs,
# because some ROMs (ColorOS/OxygenOS) overwrite scheduler values periodically.
game_apply() {
  [ -n "$GAME_PKG" ] && [ "$GAME_PROFILE" != off ] || return 0
  if [ "$GAME_PROFILE" = max ]; then UMIN=60; SBOOST=30; else UMIN=25; SBOOST=10; fi
  # Scheduler: prioritize top-app (the game) via uclamp / schedtune
  bk_raise /dev/cpuctl/top-app/cpu.uclamp.min "$BK_GAME" "$UMIN"
  bk_write /dev/cpuctl/top-app/cpu.uclamp.latency_sensitive "$BK_GAME" 1
  bk_raise /dev/stune/top-app/schedtune.boost "$BK_GAME" "$SBOOST"
  bk_write /dev/stune/top-app/schedtune.prefer_idle "$BK_GAME" 1
  # Limit background work harder while gaming
  bk_write /dev/cpuctl/background/cpu.uclamp.max "$BK_GAME" 20
  bk_write /dev/cpuctl/system-background/cpu.uclamp.max "$BK_GAME" 40
  # Touch: touch panel game mode (OPPO/realme/OnePlus)
  bk_write /proc/touchpanel/game_switch_enable "$BK_GAME" 1
  if [ "$GAME_PROFILE" = max ]; then
    for g in /sys/devices/system/cpu/cpufreq/policy*/scaling_governor; do
      [ -f "$g" ] && _set_gov "$g" performance "$BK_GAME"
    done
    for g in /sys/class/kgsl/kgsl-3d0/devfreq/governor /sys/class/devfreq/*gpu*/governor /sys/class/devfreq/*mali*/governor; do
      [ -f "$g" ] && _set_gov "$g" performance "$BK_GAME"
    done
  fi
}

game_off() {
  [ -n "$GAME_PKG" ] && cmd game mode standard "$GAME_PKG" >/dev/null 2>&1
  log "Left game: $GAME_PKG, profile restored"
  bk_restore "$BK_GAME"
  if [ -f "$STATE/fixedperf" ]; then
    cmd power set-fixed-performance-mode-enabled false >/dev/null 2>&1
    rm -f "$STATE/fixedperf"
  fi
  GAME_PKG=""
  rm -f "$STATE/game"
  # Re-apply the kernel tweak's background uclamp if enabled
  [ "$KERNEL_TWEAK" = 1 ] && kernel_apply
}

# Always-on light kernel tweaks (less background work & debug overhead)
kernel_apply() {
  bk_write /dev/cpuctl/background/cpu.uclamp.max "$BK_KERN" 40
  bk_write /dev/cpuctl/system-background/cpu.uclamp.max "$BK_KERN" 60
  bk_write /dev/stune/background/schedtune.boost "$BK_KERN" 0
  bk_write /proc/sys/kernel/printk "$BK_KERN" "0 0 0 0"
  bk_write /proc/sys/kernel/sched_schedstats "$BK_KERN" 0
  bk_write /proc/sys/vm/stat_interval "$BK_KERN" 10
  for q in /sys/block/sd*/queue/iostats /sys/block/mmcblk*/queue/iostats; do
    [ -f "$q" ] && bk_write "$q" "$BK_KERN" 0
  done
  KERN_ON=1
}

kernel_restore() {
  bk_restore "$BK_KERN"
  KERN_ON=0
}
