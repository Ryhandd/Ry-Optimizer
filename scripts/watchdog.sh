#!/system/bin/sh
# Ry Optimizer - daemon watchdog
# Restarts the daemon when it dies (killed by the system, crashed, ...),
# unless the user pressed Stop or the module is disabled.

MODDIR=${0%/*}; MODDIR=${MODDIR%/scripts}
. "$MODDIR/scripts/common.sh"

watchdog_pid >/dev/null && exit 0
echo $$ > "$STATE/watchdog.pid"
to_root_cgroup $$
trap '' HUP PIPE

fails=0
while :; do
  [ -f "$MODDIR/remove" ] && break
  if [ ! -f "$MODDIR/disable" ] && [ ! -f "$STATE/stopped" ] && ! daemon_pid >/dev/null; then
    fails=$((fails + 1))
    [ $fails -gt 1 ] && log "Watchdog: daemon was not running, restarted"
    spawn "$MODDIR/scripts/daemon.sh"
  else
    fails=0
  fi
  ensure_bridge
  sleep 15
done
rm -f "$STATE/watchdog.pid"
