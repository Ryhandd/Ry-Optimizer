#!/system/bin/sh
# Ry Optimizer - control (called by the app, WebUI, action.sh, service.sh, terminal)
# Usage: su -c sh /data/adb/modules/ry_optimizer/scripts/ctl.sh <command> [args]

MODDIR=${0%/*}; MODDIR=${MODDIR%/scripts}
. "$MODDIR/scripts/common.sh"

KEYS=" ENABLED FREEZE_MODE FREEZE_METHOD GRACE TICK PROTECT_MEDIA PROTECT_FGS THAW_INTERVAL GAME_PROFILE GAME_BOOST_RAM KERNEL_TWEAK AUTO_RAM RAM_THRESHOLD AUTO_CACHE_HOURS "

poke() { # wake the daemon up now
  touch "$STATE/reload"
  if [ -p "$STATE/ev.fifo" ] && daemon_pid >/dev/null; then
    ( echo E > "$STATE/ev.fifo" ) </dev/null >/dev/null 2>&1 &
  fi
}

# Start the daemon (+ watchdog) and wait until it is really up
start_daemon() {
  rm -f "$STATE/stopped"
  watchdog_pid >/dev/null || spawn "$MODDIR/scripts/watchdog.sh"
  daemon_pid >/dev/null && return 0
  spawn "$MODDIR/scripts/daemon.sh"
  i=0
  while [ $i -lt 25 ]; do
    daemon_pid >/dev/null && return 0
    sleep 0.2; i=$((i + 1))
  done
  return 1
}

start() {
  if daemon_pid >/dev/null; then
    watchdog_pid >/dev/null || spawn "$MODDIR/scripts/watchdog.sh"
    rm -f "$STATE/stopped"
    echo '{"ok":true,"msg":"already running"}'; return
  fi
  if start_daemon; then echo '{"ok":true,"msg":"daemon running"}'
  else
    e=$(tail -n 3 "$STATE/daemon.err" 2>/dev/null | tr '\n' ' ')
    echo "{\"ok\":false,\"error\":\"Daemon failed to start. $(json_str "$e")\"}"
  fi
}

stop() {
  touch "$STATE/stopped"   # the watchdog will not restart it
  pid=$(daemon_pid)
  if [ -n "$pid" ]; then
    kill "$pid" 2>/dev/null
    i=0
    while kill -0 "$pid" 2>/dev/null && [ $i -lt 30 ]; do sleep 0.2; i=$((i + 1)); done
    kill -9 "$pid" 2>/dev/null
  fi
  p=$(cat "$STATE/ticker.pid" 2>/dev/null); pid_is "$p" daemon.sh && kill "$p" 2>/dev/null
  p=$(cat "$STATE/logcat.pid" 2>/dev/null); pid_is "$p" logcat && kill "$p" 2>/dev/null
  . "$MODDIR/scripts/perf.sh"
  load_conf
  bk_restore "$BK_GAME"; bk_restore "$BK_KERN"
  [ -f "$STATE/fixedperf" ] && { cmd power set-fixed-performance-mode-enabled false >/dev/null 2>&1; rm -f "$STATE/fixedperf"; }
  thaw_hard full
  rm -f "$STATE/daemon.pid" "$STATE/ticker.pid" "$STATE/logcat.pid" "$STATE/ev.fifo" "$STATE/game"
}

list_add() { # file pkg...
  f=$1; shift
  for p in "$@"; do
    valid_pkg "$p" || continue
    grep -qx "$p" "$f" || echo "$p" >> "$f"
  done
}
list_del() {
  f=$1; shift
  for p in "$@"; do
    valid_pkg "$p" || continue
    grep -vx "$p" "$f" > "$f.tmp"; mv -f "$f.tmp" "$f"
  done
}

note_caller
c=$1; [ $# -gt 0 ] && shift
case "$c" in
  start) start ;;
  stop) stop; echo '{"ok":true,"msg":"daemon stopped, everything thawed"}' ;;
  restart) stop; rm -f "$STATE/stopped"; sleep 0.5; start ;;
  set)
    k=$1; v=$2
    case "$KEYS" in *" $k "*) ;; *) echo '{"ok":false,"error":"invalid key"}'; exit 0 ;; esac
    case "$v" in ''|*[!A-Za-z0-9]*) echo '{"ok":false,"error":"invalid value"}'; exit 0 ;; esac
    [ -f "$CONF" ] || cp "$MODDIR/defaults/config.conf" "$CONF"
    if grep -q "^$k=" "$CONF"; then sed -i "s/^$k=.*/$k=$v/" "$CONF"; else echo "$k=$v" >> "$CONF"; fi
    log "Setting $k=$v"
    poke
    echo '{"ok":true}' ;;
  wl-add) list_add "$WL" "$@"; poke; echo '{"ok":true}' ;;
  wl-del) list_del "$WL" "$@"; poke; echo '{"ok":true}' ;;
  game-add) list_add "$GAMES" "$@"; poke; echo '{"ok":true}' ;;
  game-del) list_del "$GAMES" "$@"; poke; echo '{"ok":true}' ;;
  freeze-now|thaw-now)
    [ "$c" = freeze-now ] && touch "$STATE/now" || touch "$STATE/pulse"
    if daemon_pid >/dev/null; then poke; echo '{"ok":true}'
    elif start_daemon; then echo '{"ok":true,"started":true}'
    else echo '{"ok":false,"error":"Could not start the daemon, check the log"}'; fi ;;
  ram|cache|all) sh "$MODDIR/scripts/clean.sh" "$c" ;;
  live|info|apps|conf) sh "$MODDIR/scripts/status.sh" "$c" ;;
  bridge) ensure_bridge; watchdog_pid >/dev/null || spawn "$MODDIR/scripts/watchdog.sh"; echo '{"ok":true}' ;;
  ping) echo '{"ok":true}' ;;
  log)
    tail -n "${1:-150}" "$LOG" 2>/dev/null
    if [ -s "$STATE/daemon.err" ]; then
      echo ""; echo "== shell errors (daemon.err) =="
      tail -n 25 "$STATE/daemon.err"
    fi ;;
  clearlog) : > "$LOG"; : > "$STATE/daemon.err"; echo '{"ok":true}' ;;
  *) echo "Commands: start stop restart set wl-add wl-del game-add game-del freeze-now thaw-now ram cache all live info apps conf log clearlog bridge ping" ;;
esac
