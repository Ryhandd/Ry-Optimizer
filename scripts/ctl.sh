#!/system/bin/sh
# Ry Optimizer - control (called by the app, WebUI, action.sh, service.sh, terminal)
# Usage: su -c sh /data/adb/modules/ry_optimizer/scripts/ctl.sh <command> [args]

MODDIR=${0%/*}; MODDIR=${MODDIR%/scripts}
. "$MODDIR/scripts/common.sh"

KEYS=" ENABLED FREEZE_MODE FREEZE_METHOD GRACE TICK PROTECT_MEDIA PROTECT_FGS THAW_INTERVAL GAME_PROFILE GAME_BOOST_RAM KERNEL_TWEAK AUTO_RAM RAM_THRESHOLD AUTO_CACHE_HOURS THERMAL_LIMIT AUTO_GAME "

poke() { # wake the daemon up now
  touch "$STATE/reload"
  if [ -p "$STATE/ev.fifo" ] && daemon_pid >/dev/null; then
    ( echo E > "$STATE/ev.fifo" ) </dev/null >/dev/null 2>&1 &
  fi
}

# Start the daemon (+ watchdog) and wait until it is really up
start_daemon() {
  rm -f "$STATE/stopped"
  # Daemon first: the watchdog starts one too when it finds none
  daemon_pid >/dev/null || spawn "$MODDIR/scripts/daemon.sh"
  i=0
  while [ $i -lt 25 ]; do
    daemon_pid >/dev/null && break
    sleep 0.2; i=$((i + 1))
  done
  watchdog_pid >/dev/null || spawn "$MODDIR/scripts/watchdog.sh"
  daemon_pid >/dev/null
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
  p=$(cat "$STATE/ticker.pid" 2>/dev/null); pid_is "$p" daemon.sh && kill -9 "$p" 2>/dev/null
  p=$(cat "$STATE/logcat.pid" 2>/dev/null); pid_is "$p" logcat && kill -9 "$p" 2>/dev/null
  . "$MODDIR/scripts/perf.sh"
  load_conf
  game_recover; bk_restore "$BK_KERN"
  thaw_hard full
  rm -f "$STATE/daemon.pid" "$STATE/ticker.pid" "$STATE/logcat.pid" "$STATE/ev.fifo" "$STATE/game"
}

# Every key only accepts values that make sense (also guards restored backups)
in_range() { case "$1" in ''|*[!0-9]*|??????*) return 1 ;; esac; [ "$1" -ge "$2" ] && [ "$1" -le "$3" ]; }
valid_set() {
  case "$1" in
    ENABLED|PROTECT_MEDIA|PROTECT_FGS|GAME_BOOST_RAM|KERNEL_TWEAK|AUTO_RAM|AUTO_GAME) in_range "$2" 0 1 ;;
    FREEZE_MODE) case "$2" in always|game|off) ;; *) return 1 ;; esac ;;
    FREEZE_METHOD) case "$2" in auto|am|cgroup|signal) ;; *) return 1 ;; esac ;;
    GAME_PROFILE) case "$2" in off|balanced|max) ;; *) return 1 ;; esac ;;
    GRACE) in_range "$2" 0 600 ;;
    TICK) in_range "$2" 2 60 ;;
    THAW_INTERVAL) in_range "$2" 0 1440 ;;
    THERMAL_LIMIT) [ "$2" = 0 ] || in_range "$2" 35 55 ;;
    RAM_THRESHOLD) in_range "$2" 1 90 ;;
    AUTO_CACHE_HOURS) in_range "$2" 0 720 ;;
    *) return 1 ;;
  esac
}
set_key() {
  [ -f "$CONF" ] || cp "$MODDIR/defaults/config.conf" "$CONF"
  if grep -q "^$1=" "$CONF"; then sed "s/^$1=.*/$1=$2/" "$CONF" | put "$CONF"
  else [ -n "$(tail -c 1 "$CONF")" ] && echo >> "$CONF"; echo "$1=$2" >> "$CONF"; flush "$CONF"; fi
}

# Backup: one plain text file in Download, so it survives removing the module
BKDIR=${RY_BKDIR:-/data/media/0/Download}
BKFILE=$BKDIR/RyOptimizer-backup.txt
backup() {
  [ -d "$BKDIR" ] || { echo '{"ok":false,"error":"The Download folder was not found"}'; return; }
  t=$BKDIR/.RyOptimizer-backup.$$
  rm -f "$t"
  {
    echo "# Ry Optimizer backup $(date '+%Y-%m-%d %H:%M')"
    grep -E '^[A-Z_]+=[A-Za-z0-9]+$' "$CONF" | sed 's/=/ /; s/^/set /'
    for x in "protect $WL" "game $GAMES" "notgame $GIGN" "system $SYSAPPS"; do
      grep -vE '^(#|$)' "${x#* }" 2>/dev/null | sed "s/^/${x%% *} /"
    done
  } > "$t"
  chown 1023:1023 "$t" 2>/dev/null; chmod 660 "$t" 2>/dev/null
  if [ -s "$t" ] && mv -f "$t" "$BKFILE"; then
    log "Backup saved to Download/RyOptimizer-backup.txt"
    echo "{\"ok\":true,\"file\":\"Download/RyOptimizer-backup.txt\",\"items\":$(grep -vc '^#' "$BKFILE")}"
  else rm -f "$t"; echo '{"ok":false,"error":"Could not write the backup file"}'; fi
}
restore() {
  if [ ! -f "$BKFILE" ] || [ -L "$BKFILE" ]; then echo '{"ok":false,"error":"No backup found in the Download folder"}'; return; fi
  # Other apps can write to Download: work on a private copy and check every line
  t=$STATE/restore.tmp.$$
  head -c 1048576 "$BKFILE" | tr -d '\r' > "$t"
  if ! head -n 1 "$t" | grep -q '^# Ry Optimizer backup'; then
    rm -f "$t"; echo '{"ok":false,"error":"This is not a Ry Optimizer backup"}'; return
  fi
  for f in "$WL" "$GAMES" "$GIGN" "$SYSAPPS"; do : > "$f.new"; done
  ok=0; bad=0
  while read -r a b v; do
    case "$a" in
      ''|'#'*) continue ;;
      set) if valid_set "$b" "$v"; then set_key "$b" "$v"; ok=$((ok + 1)); else bad=$((bad + 1)); fi; continue ;;
      protect) f=$WL ;; game) f=$GAMES ;; notgame) f=$GIGN ;; system) f=$SYSAPPS ;;
      *) bad=$((bad + 1)); continue ;;
    esac
    if valid_pkg "$b" && [ -z "$v" ]; then echo "$b" >> "$f.new"; ok=$((ok + 1)); else bad=$((bad + 1)); fi
  done < "$t"
  for f in "$WL" "$GAMES" "$GIGN" "$SYSAPPS"; do flush "$f.new"; mv -f "$f.new" "$f"; done
  rm -f "$t"
  log "Backup restored: $ok items, $bad skipped"
  poke
  echo "{\"ok\":true,\"items\":$ok,\"skipped\":$bad}"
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
    valid_set "$k" "$v" || { echo '{"ok":false,"error":"invalid value"}'; exit 0; }
    set_key "$k" "$v"
    log "Setting $k=$v"
    poke
    echo '{"ok":true}' ;;
  wl-add) list_add "$WL" "$@"; poke; echo '{"ok":true}' ;;
  wl-del) list_del "$WL" "$@"; poke; echo '{"ok":true}' ;;
  game-add) list_del "$GIGN" "$@"; list_add "$GAMES" "$@"; poke; echo '{"ok":true}' ;;
  # Remember the choice, so auto-detection doesn't add it back
  game-del) list_del "$GAMES" "$@"; list_add "$GIGN" "$@"; poke; echo '{"ok":true}' ;;
  # Games found by the app (Android's own app category). Skips apps the user unmarked.
  game-auto)
    load_conf; new=0
    if [ "$AUTO_GAME" = 1 ]; then
      for g in "$@"; do
        valid_pkg "$g" || continue
        grep -qxF "$g" "$GAMES" "$GIGN" 2>/dev/null && continue
        list_add "$GAMES" "$g"; new=$((new + 1)); log "Detected as a game: $g"
      done
      [ $new -gt 0 ] && poke
    fi
    echo "{\"ok\":true,\"added\":$new}" ;;
  sys-add)
    sys_eligible > "$RUN/sys.ok.$$"; bad=0
    for g in "$@"; do
      if valid_pkg "$g" && $AWK -v p="$g" '$1==p{f=1} END{exit !f}' "$RUN/sys.ok.$$"; then list_add "$SYSAPPS" "$g"; else bad=1; fi
    done
    rm -f "$RUN/sys.ok.$$"; poke
    if [ $bad = 0 ]; then echo '{"ok":true}'; else echo '{"ok":false,"error":"This system app can not be frozen"}'; fi ;;
  sys-del) list_del "$SYSAPPS" "$@"; poke; echo '{"ok":true}' ;;
  backup) backup ;;
  restore) restore ;;
  freeze-now|thaw-now)
    [ "$c" = freeze-now ] && touch "$STATE/now" || touch "$STATE/pulse"
    if daemon_pid >/dev/null; then poke; echo '{"ok":true}'
    elif start_daemon; then echo '{"ok":true,"started":true}'
    else echo '{"ok":false,"error":"Could not start the daemon, check the log"}'; fi ;;
  ram|cache|all) sh "$MODDIR/scripts/clean.sh" "$c" ;;
  live|info|apps|sysapps|conf) sh "$MODDIR/scripts/status.sh" "$c" ;;
  bridge) ensure_bridge; watchdog_pid >/dev/null || spawn "$MODDIR/scripts/watchdog.sh"; echo '{"ok":true}' ;;
  ping) echo '{"ok":true}' ;;
  log)
    tail -n "${1:-150}" "$LOG" 2>/dev/null
    if [ -s "$STATE/daemon.err" ]; then
      echo ""; echo "== shell errors (daemon.err) =="
      tail -n 25 "$STATE/daemon.err"
    fi ;;
  clearlog) : > "$LOG"; : > "$STATE/daemon.err"; echo '{"ok":true}' ;;
  *) echo "Commands: start stop restart set wl-add wl-del game-add game-del sys-add sys-del freeze-now thaw-now ram cache all backup restore live info apps sysapps conf log clearlog bridge ping" ;;
esac
