#!/system/bin/sh
# Ry Optimizer - runs when the module is removed: thaw everything, remove data & app
MODDIR=${0%/*}
sh "$MODDIR/scripts/ctl.sh" stop >/dev/null 2>&1
p=$(cat /data/adb/ry_optimizer/state/bridge.pid 2>/dev/null); [ -n "$p" ] && kill "$p" 2>/dev/null
p=$(cat /data/adb/ry_optimizer/state/watchdog.pid 2>/dev/null); [ -n "$p" ] && kill "$p" 2>/dev/null
pm uninstall com.ryhandd.ryoptimizer >/dev/null 2>&1
rm -rf /data/adb/ry_optimizer
