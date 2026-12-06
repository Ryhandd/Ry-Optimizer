#!/system/bin/sh
# Ry Optimizer - kontrol (dipanggil WebUI, action.sh, service.sh, terminal)
# Pemakaian: su -c sh /data/adb/modules/ry_optimizer/scripts/ctl.sh <perintah> [argumen]

MODDIR=${0%/*}; MODDIR=${MODDIR%/scripts}
. "$MODDIR/scripts/common.sh"

KEYS=" ENABLED FREEZE_MODE FREEZE_METHOD GRACE TICK PROTECT_MEDIA PROTECT_FGS THAW_INTERVAL GAME_PROFILE GAME_BOOST_RAM KERNEL_TWEAK AUTO_RAM RAM_THRESHOLD AUTO_CACHE_HOURS "

poke() { # bangunkan daemon sekarang
  touch "$STATE/reload"
  [ -p "$STATE/ev.fifo" ] && daemon_pid >/dev/null && { echo E > "$STATE/ev.fifo"; } 2>/dev/null &
}

start() {
  daemon_pid >/dev/null && { echo '{"ok":true,"msg":"sudah berjalan"}'; return; }
  if command -v setsid >/dev/null 2>&1; then
    setsid sh "$MODDIR/scripts/daemon.sh" </dev/null >/dev/null 2>&1 &
  else
    nohup sh "$MODDIR/scripts/daemon.sh" </dev/null >/dev/null 2>&1 &
  fi
  echo '{"ok":true,"msg":"daemon dimulai"}'
}

stop() {
  pid=$(daemon_pid)
  if [ -n "$pid" ]; then
    kill "$pid" 2>/dev/null
    i=0
    while kill -0 "$pid" 2>/dev/null && [ $i -lt 30 ]; do sleep 0.2; i=$((i + 1)); done
    kill -9 "$pid" 2>/dev/null
  fi
  for f in logcat.pid ticker.pid; do
    p=$(cat "$STATE/$f" 2>/dev/null); [ -n "$p" ] && kill "$p" 2>/dev/null
  done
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

c=$1; [ $# -gt 0 ] && shift
case "$c" in
  start) start ;;
  stop) stop; echo '{"ok":true,"msg":"daemon dihentikan, semua dicairkan"}' ;;
  restart) stop; sleep 1; start ;;
  set)
    k=$1; v=$2
    case "$KEYS" in *" $k "*) ;; *) echo '{"ok":false,"error":"kunci tidak valid"}'; exit 0 ;; esac
    case "$v" in ''|*[!A-Za-z0-9]*) echo '{"ok":false,"error":"nilai tidak valid"}'; exit 0 ;; esac
    [ -f "$CONF" ] || cp "$MODDIR/defaults/config.conf" "$CONF"
    if grep -q "^$k=" "$CONF"; then sed -i "s/^$k=.*/$k=$v/" "$CONF"; else echo "$k=$v" >> "$CONF"; fi
    log "Setelan $k=$v"
    poke
    echo '{"ok":true}' ;;
  wl-add) list_add "$WL" "$@"; poke; echo '{"ok":true}' ;;
  wl-del) list_del "$WL" "$@"; poke; echo '{"ok":true}' ;;
  game-add) list_add "$GAMES" "$@"; poke; echo '{"ok":true}' ;;
  game-del) list_del "$GAMES" "$@"; poke; echo '{"ok":true}' ;;
  freeze-now) touch "$STATE/now"; poke; echo '{"ok":true}' ;;
  thaw-now) touch "$STATE/pulse"; poke; echo '{"ok":true}' ;;
  ram|cache|all) sh "$MODDIR/scripts/clean.sh" "$c" ;;
  live|info|apps|conf) sh "$MODDIR/scripts/status.sh" "$c" ;;
  log) tail -n "${1:-150}" "$LOG" 2>/dev/null ;;
  clearlog) : > "$LOG"; echo '{"ok":true}' ;;
  *) echo "Perintah: start stop restart set wl-add wl-del game-add game-del freeze-now thaw-now ram cache all live info apps conf log clearlog" ;;
esac
