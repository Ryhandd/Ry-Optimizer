#!/system/bin/sh
# Ry Optimizer - dijalankan root manager setelah boot (late_start service)
MODDIR=${0%/*}

until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 2; done
# Beri waktu sistem & aplikasi selesai start
sleep 25

sh "$MODDIR/scripts/ctl.sh" start >/dev/null 2>&1
