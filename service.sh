#!/system/bin/sh
# Ry Optimizer - dijalankan root manager setelah boot (late_start service)
MODDIR=${0%/*}
STATE=/data/adb/ry_optimizer/state

until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 2; done
# Beri waktu sistem & aplikasi selesai start
sleep 20

# File runtime dari boot sebelumnya sudah basi (nomor pid dipakai proses lain)
rm -f "$STATE/daemon.pid" "$STATE/watchdog.pid" "$STATE/ticker.pid" "$STATE/logcat.pid" \
      "$STATE/clean.lock" "$STATE/ev.fifo" "$STATE/stopped" "$STATE/game" "$STATE/frozen" 2>/dev/null

sh "$MODDIR/scripts/ctl.sh" start >/dev/null 2>&1
