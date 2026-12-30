#!/system/bin/sh
# Ry Optimizer - run by the root manager after boot (late_start service)
MODDIR=${0%/*}
DATA=${RY_DATA:-/data/adb/ry_optimizer}
STATE=$DATA/state

until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 2; done
# Give the system and apps time to finish starting
sleep "${RY_WAIT:-20}"
mkdir -p "$STATE"

# New boot: runtime files are stale (pids belong to other processes now) and the kernel is
# back at its own defaults, so old backups of kernel values must not be used either.
# A soft reboot keeps kernel and daemon alive: then everything is still valid.
b=$(cat "${RY_BOOTID:-/proc/sys/kernel/random/boot_id}" 2>/dev/null)
if [ -z "$b" ] || [ "$b" != "$(cat "$STATE/boot_id" 2>/dev/null)" ]; then
  for f in daemon.pid watchdog.pid ticker.pid logcat.pid bridge.pid clean.lock ev.fifo stopped game \
           bk_game bk_kernel fixedperf gamemode frozen vis focus ps act seen seen.new prot media launcher; do
    rm -f "$STATE/$f"
  done
  rm -f "$STATE"/bridge.[0-9]*
  echo "$b" > "$STATE/boot_id"
fi

sh "$MODDIR/scripts/ctl.sh" start >/dev/null 2>&1
