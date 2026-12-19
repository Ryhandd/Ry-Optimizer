#!/system/bin/sh
# Ry Optimizer - main daemon
# Event driven: wakes up on activity switches (logcat events) plus a periodic tick.

MODDIR=${0%/*}; MODDIR=${MODDIR%/scripts}
. "$MODDIR/scripts/common.sh"
. "$MODDIR/scripts/perf.sh"

daemon_pid >/dev/null && exit 0
echo $$ > "$STATE/daemon.pid"
rm -f "$STATE/stopped"
to_root_cgroup $$

# Keep shell errors (shown under "View log" for diagnosis)
ERR=$STATE/daemon.err
[ -f "$ERR" ] && [ "$(wc -c < "$ERR" 2>/dev/null)" -gt 65536 ] && : > "$ERR"
exec 2>>"$ERR"
echo "--- $(date '+%m-%d %H:%M:%S') daemon start pid $$" >&2

FIFO=$STATE/ev.fifo
USE_FIFO=1
rm -f "$FIFO"
if mkfifo "$FIFO" 2>/dev/null || mknod "$FIFO" p 2>/dev/null; then
  exec 3<>"$FIFO" || USE_FIFO=0
else
  USE_FIFO=0
fi
[ $USE_FIFO = 0 ] && log "FIFO unavailable, using polling mode"

LC=""; TK=""; GAME_PKG=""; KERN_ON=0

# Leftover ticker/logcat from a previous daemon (if it was killed)
p=$(cat "$STATE/ticker.pid" 2>/dev/null); pid_is "$p" daemon.sh && kill "$p" 2>/dev/null
p=$(cat "$STATE/logcat.pid" 2>/dev/null); pid_is "$p" logcat && kill "$p" 2>/dev/null

start_ticker() {
  [ $USE_FIFO = 1 ] || return 0
  [ -n "$TK" ] && kill "$TK" 2>/dev/null
  # $$ in a subshell = daemon pid; the ticker exits when the daemon dies
  ( while kill -0 $$ 2>/dev/null; do echo T || exit 0; sleep "$TICK"; done ) >&3 2>/dev/null &
  TK=$!
  echo "$TK" > "$STATE/ticker.pid"
}

start_events() {
  [ $USE_FIFO = 1 ] || return 0
  [ -n "$LC" ] && kill "$LC" 2>/dev/null
  logcat -b events -T 1 -s wm_set_resumed_activity am_set_resumed_activity wm_task_to_front wm_focused_root_task am_focused_stack >&3 2>/dev/null &
  LC=$!
  echo "$LC" > "$STATE/logcat.pid"
}

cleanup() {
  [ -n "$LC" ] && kill "$LC" 2>/dev/null
  [ -n "$TK" ] && kill "$TK" 2>/dev/null
  thaw_all
  [ -n "$GAME_PKG" ] && game_off
  kernel_restore
  rm -f "$STATE/ticker.pid" "$STATE/logcat.pid" "$FIFO" "$STATE/game"
  [ "$(cat "$STATE/daemon.pid" 2>/dev/null)" = "$$" ] && rm -f "$STATE/daemon.pid"
  set_desc "Stopped"
  log "Daemon stopped"
}
trap 'cleanup; exit 0' TERM INT
trap '' HUP PIPE

DESC_LAST=""
set_desc() {
  [ "$1" = "$DESC_LAST" ] && return
  DESC_LAST=$1
  sed -i "s|^description=.*|description=[$1] Kernel-level background freezer, game profile, deep RAM \& cache cleaner. Open the app or WebUI to configure.|" "$MODDIR/module.prop" 2>/dev/null
}

apply_conf() {
  OLD_TICK=$TICK; OLD_METHOD=$FREEZE_METHOD
  load_conf
  [ "$OLD_METHOD" != "$FREEZE_METHOD" ] && { thaw_all; detect_method; log "Freeze method: $METHOD"; }
  if [ "$KERNEL_TWEAK" = 1 ]; then kernel_apply; elif [ "$KERN_ON" = 1 ]; then kernel_restore; fi
  [ "$OLD_TICK" != "$TICK" ] && start_ticker
  if [ "$GAME_PROFILE" = off ] && [ -n "$GAME_PKG" ]; then game_off; fi
}

load_conf
detect_method
refresh_pkgs force
refresh_prot
[ "$KERNEL_TWEAK" = 1 ] && kernel_apply
thaw_hard
log "Daemon started (pid $$, method $METHOD, mode $FREEZE_MODE)"

START=$(date +%s)
LASTPULSE=$START
LASTRAM=0
LASTCACHE=$(cat "$STATE/last_cache" 2>/dev/null); [ -z "$LASTCACHE" ] && LASTCACHE=$START
n=0

start_events
start_ticker

# Read the next event. If the FIFO breaks, don't die: fall back to polling.
next_event() {
  if [ $USE_FIFO = 1 ]; then
    read -r line <&3 && return 0
    log "FIFO error, switching to polling mode"
    USE_FIFO=0
    [ -n "$LC" ] && kill "$LC" 2>/dev/null
    [ -n "$TK" ] && kill "$TK" 2>/dev/null
  fi
  sleep "$TICK"
  line=T
}

while :; do
  next_event
  [ "$line" = T ] && n=$((n + 1))
  # App switch event: check again in 2 seconds, because the old window
  # (e.g. a game being closed) is still visible during the exit animation.
  if [ $USE_FIFO = 1 ] && [ "$line" != T ] && [ "$line" != R ]; then
    ( sleep 2; echo R ) >&3 2>/dev/null &
  fi

  # logcat event source / ticker died (e.g. killed by another module): restart it
  if [ $USE_FIFO = 1 ] && [ "$line" = T ] && [ $((n % 3)) -eq 0 ]; then
    { [ -n "$LC" ] && kill -0 "$LC" 2>/dev/null; } || start_events
  fi

  if [ -f "$MODDIR/disable" ] || [ -f "$MODDIR/remove" ]; then
    cleanup; exit 0
  fi

  if [ -f "$STATE/reload" ]; then
    rm -f "$STATE/reload"
    apply_conf
    refresh_prot
  fi

  now=$(date +%s)

  # --- periodic housekeeping ---
  if [ "$line" = T ]; then
    [ $((n % 8)) -eq 0 ] && refresh_pkgs
    [ $((n % 10)) -eq 0 ] && refresh_prot
    [ "$PROTECT_MEDIA" = 1 ] && [ $((n % 2)) -eq 0 ] && refresh_media
    [ "$PROTECT_MEDIA" != 1 ] && [ -s "$STATE/media" ] && : > "$STATE/media"
    [ $((n % 50)) -eq 0 ] && rotate_log
  fi

  # --- freeze decisions ---
  active=0
  [ "$ENABLED" = 1 ] && [ "$FREEZE_MODE" != off ] && active=1

  pulse=0
  if [ -f "$STATE/pulse" ]; then
    rm -f "$STATE/pulse"; pulse=1; LASTPULSE=$now
  elif [ "$THAW_INTERVAL" -gt 0 ] 2>/dev/null && [ $((now - LASTPULSE)) -ge $((THAW_INTERVAL * 60)) ]; then
    pulse=1; LASTPULSE=$now
  fi
  forcenow=0
  [ -f "$STATE/now" ] && { rm -f "$STATE/now"; forcenow=1; }

  scan_screen
  ps -A -o PID,NAME > "$STATE/ps" 2>/dev/null

  $AWK -v now="$now" -v grace="$GRACE" -v start="$START" -v active="$active" \
       -v home="$(cat "$STATE/launcher" 2>/dev/null)" -v mode="$FREEZE_MODE" -v pulse="$pulse" -v forcenow="$forcenow" -v seenout="$STATE/seen.new" \
       -f "$MODDIR/scripts/tick.awk" \
       "$STATE/pkgs" "$WL" "$STATE/prot" "$STATE/vis" "$GAMES" "$STATE/ps" "$FROZEN" "$STATE/seen" "$STATE/media" "$STATE/focus" \
       > "$STATE/act" 2>/dev/null
  mv -f "$STATE/seen.new" "$STATE/seen" 2>/dev/null

  nf=0; nt=0; g=-
  while read -r a p id u; do
    case "$a" in
      G) g=$p ;;
      T) thaw_pkg "$p"; nt=$((nt + 1)) ;;
      D) drop_pid "$p" "$id" ;;
      F) freeze_pid "$p" "$id" "$u" && nf=$((nf + 1)) ;;
    esac
  done < "$STATE/act"
  [ $nf -gt 0 ] && log "Froze $nf processes"
  [ $nt -gt 0 ] && log "Thawed $nt apps"

  # --- game profile ---
  if [ "$ENABLED" = 1 ] && [ "$g" != - ]; then
    if [ "$g" != "$GAME_PKG" ]; then
      [ -n "$GAME_PKG" ] && game_off
      game_on "$g"
    fi
  elif [ -n "$GAME_PKG" ]; then
    game_off
  fi
  [ -n "$GAME_PKG" ] && [ "$line" = T ] && game_apply

  # --- automation: clear RAM & cache ---
  if [ "$line" = T ] && [ $((n % 8)) -eq 4 ] && [ -z "$GAME_PKG" ]; then
    if [ "$AUTO_RAM" = 1 ] && [ $((now - LASTRAM)) -ge 300 ]; then
      av=$(mem_avail_kb); tt=$(mem_total_kb)
      if [ -n "$av" ] && [ -n "$tt" ] && [ $((av * 100 / tt)) -lt "$RAM_THRESHOLD" ]; then
        LASTRAM=$now
        log "Free RAM $((av * 100 / tt))% < $RAM_THRESHOLD%, auto clear RAM"
        sh "$MODDIR/scripts/clean.sh" ram quiet >/dev/null 2>&1
      fi
    fi
    if [ "$AUTO_CACHE_HOURS" -gt 0 ] 2>/dev/null && [ $((now - LASTCACHE)) -ge $((AUTO_CACHE_HOURS * 3600)) ] && screen_off; then
      LASTCACHE=$now
      echo "$now" > "$STATE/last_cache"
      log "Auto clear cache (screen off)"
      sh "$MODDIR/scripts/clean.sh" cache quiet >/dev/null 2>&1
    fi
  fi

  # --- module description in the root manager ---
  if [ "$line" = T ] && [ $((n % 5)) -eq 0 ]; then
    if [ "$ENABLED" != 1 ] || [ "$FREEZE_MODE" = off ]; then set_desc "Paused"
    else
      cnt=$($AWK '{print $1}' "$FROZEN" | sort -u | wc -l)
      if [ -n "$GAME_PKG" ]; then set_desc "Game mode - $cnt apps frozen"
      else set_desc "Active - $cnt apps frozen - $METHOD"; fi
    fi
  fi
done

cleanup
