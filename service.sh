#!/system/bin/sh
# Ry Optimizer - run by the root manager after boot (late_start service)
MODDIR=${0%/*}
STATE=/data/adb/ry_optimizer/state

until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 2; done
# Give the system and apps time to finish starting
sleep 20

# Runtime files from the previous boot are stale (pids now belong to other processes)
rm -f "$STATE/daemon.pid" "$STATE/watchdog.pid" "$STATE/ticker.pid" "$STATE/logcat.pid" \
      "$STATE/clean.lock" "$STATE/bridge.pid" "$STATE/ev.fifo" "$STATE/stopped" "$STATE/game" "$STATE/frozen" 2>/dev/null

sh "$MODDIR/scripts/ctl.sh" start >/dev/null 2>&1
