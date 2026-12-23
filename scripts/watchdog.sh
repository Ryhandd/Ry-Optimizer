#!/system/bin/sh
# Ry Optimizer - daemon watchdog
# Restarts the daemon when it dies (killed by the system, crashed, ...),
# unless the user pressed Stop or the module is disabled.

MODDIR=${0%/*}; MODDIR=${MODDIR%/scripts}
. "$MODDIR/scripts/common.sh"

claim watchdog || exit 0
to_root_cgroup $$
trap '' HUP PIPE

# A daemon that keeps dying is restarted less and less often: 15 s, 30 s, 1 min ... 15 min.
# After it stayed up for 5 minutes, start over.
fails=0; next=0; up=0
while :; do
  [ -f "$MODDIR/remove" ] && break
  if [ ! -f "$MODDIR/disable" ] && [ ! -f "$STATE/stopped" ] && ! daemon_pid >/dev/null; then
    now=$(date +%s); up=0
    if [ "$now" -ge $next ]; then
      fails=$((fails + 1))
      wait_s=15; i=1
      while [ $i -lt $fails ] && [ $wait_s -lt 900 ]; do wait_s=$((wait_s * 2)); i=$((i + 1)); done
      [ $wait_s -gt 900 ] && wait_s=900
      next=$((now + wait_s))
      # The first round is the normal start at boot
      [ $fails -gt 1 ] && log "Watchdog: daemon was not running, restarted (try $fails, next in ${wait_s}s)"
      spawn "$MODDIR/scripts/daemon.sh"
    fi
  elif [ $fails -gt 1 ]; then
    up=$((up + 1)); [ $up -ge 20 ] && { fails=1; next=0; }
  fi
  ensure_bridge
  sleep "${RY_WDT:-15}"
done
rm -f "$STATE/watchdog.pid"
