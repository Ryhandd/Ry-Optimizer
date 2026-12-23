#!/system/bin/sh
# Ry Optimizer - runs when the module is removed: thaw everything, remove data & app
MODDIR=${0%/*}
APP=com.ryhandd.ryoptimizer
DATA=${RY_DATA:-/data/adb/ry_optimizer}
SVC=${RY_SVC:-/data/adb/service.d}

if [ "$(getprop sys.boot_completed)" = 1 ]; then
  # Android is running
  sh "$MODDIR/scripts/ctl.sh" stop >/dev/null 2>&1
  for n in bridge watchdog; do
    p=$(cat "$DATA/state/$n.pid" 2>/dev/null)
    [ -n "$p" ] && grep -q "$n.sh" "/proc/$p/cmdline" 2>/dev/null && kill "$p" 2>/dev/null
  done
  pm uninstall "$APP" >/dev/null 2>&1
else
  # Root managers run this early at boot, before the package manager is up (nothing is
  # frozen yet, but the app can't be removed). Leave a one-time script that removes the
  # app once Android has started, and then deletes itself.
  mkdir -p "$SVC"
  cat > "$SVC/ry_optimizer_cleanup.sh" <<'EOF'
#!/system/bin/sh
# One-time cleanup after removing the Ry Optimizer module. Deletes itself.
MODS=${RY_MODS:-/data/adb}
(
  i=0
  while [ "$(getprop sys.boot_completed)" != 1 ] && [ $i -lt 300 ]; do sleep 2; i=$((i + 1)); done
  sleep "${RY_WAIT:-5}"
  # Installed again in the meantime? Then keep the app.
  [ -f "$MODS/modules/ry_optimizer/module.prop" ] || [ -d "$MODS/modules_update/ry_optimizer" ] ||
    pm uninstall com.ryhandd.ryoptimizer
  rm -f "$0"
) </dev/null >/dev/null 2>&1 &
EOF
  chmod 755 "$SVC/ry_optimizer_cleanup.sh"
fi
rm -rf "$DATA"
