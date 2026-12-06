#!/system/bin/sh
# Ry Optimizer - dijalankan saat modul dihapus: cairkan semua & bersihkan data
MODDIR=${0%/*}
sh "$MODDIR/scripts/ctl.sh" stop >/dev/null 2>&1
rm -rf /data/adb/ry_optimizer
