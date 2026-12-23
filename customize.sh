#!/system/bin/sh
# Ry Optimizer - installer (Magisk / KernelSU / KernelSU Next / SukiSU / APatch)
SKIPUNZIP=0

VER=$(sed -n 's/^version=//p' "$MODPATH/module.prop")
APP=com.ryhandd.ryoptimizer
# Plain, short lines only (ASCII, no boxes): looks the same on every screen size and DPI
p() { ui_print "$1"; }
step() { ui_print "- $1"; }
ok() { ui_print "  $1"; }
warn() { ui_print "! $1"; }
info() { ui_print "  $1"; }
section() { ui_print " "; ui_print "[ $1 ]"; }

p " "
p "Ry Optimizer $VER"
p "by Ryhandd"
p "github.com/Ryhandd/Ry-Optimizer"

# ---------- Device ----------
section "Device"
info "Model   : $(getprop ro.product.brand) $(getprop ro.product.model)"
info "Android : $(getprop ro.build.version.release) (API $API)"
info "Kernel  : $(uname -r | cut -d- -f1)"
if [ "$KSU" = true ]; then
  if [ "$KSU_NEXT" = true ] || /data/adb/ksud --help 2>/dev/null | head -n 1 | grep -qi next; then ROOT="KernelSU Next"; else ROOT="KernelSU"; fi
  info "Root    : $ROOT ($KSU_VER_CODE)"
elif [ "$APATCH" = true ]; then
  ROOT="APatch"; info "Root    : APatch ($APATCH_VER_CODE)"
else
  ROOT="Magisk"; info "Root    : Magisk $MAGISK_VER"
fi

if [ "$API" -lt 29 ]; then
  p " "
  p "! Requires Android 10 (API 29) or newer."
  abort "! Installation cancelled."
fi

# ---------- Compatibility ----------
section "Compatibility"
AM=0; CG=0
[ "$API" -ge 34 ] && AM=1
{ ls /sys/fs/cgroup/uid_*/cgroup.freeze || ls /sys/fs/cgroup/apps/uid_*/cgroup.freeze; } >/dev/null 2>&1 && CG=1
[ $AM = 1 ] && ok "ActivityManager freezer"
[ $CG = 1 ] && ok "cgroup v2 freezer"
ok "SIGSTOP freezer (fallback)"
[ -d /dev/cpuctl/top-app ] && ok "uclamp scheduler"
[ -d /dev/stune/top-app ] && ok "schedtune boost"
if [ $AM = 1 ]; then METHOD="ActivityManager"; elif [ $CG = 1 ]; then METHOD="cgroup v2"; else METHOD="SIGSTOP"; fi
info "Freeze method: $METHOD"

# ---------- Install ----------
section "Install"
DATA=/data/adb/ry_optimizer
step "Preparing the data folder"
mkdir -p "$DATA/state"

if [ ! -f "$DATA/config.conf" ]; then
  step "Creating the default config"
  cp "$MODPATH/defaults/config.conf" "$DATA/config.conf"
else
  step "Keeping your current settings"
  # Add keys introduced in this version without touching existing settings
  grep -E '^[A-Z_]+=' "$MODPATH/defaults/config.conf" | while IFS='=' read -r k v; do
    grep -q "^$k=" "$DATA/config.conf" || echo "$k=$v" >> "$DATA/config.conf"
  done
fi
# A leftover from removing the module earlier would uninstall the app again
rm -f /data/adb/service.d/ry_optimizer_cleanup.sh
# First update with automatic game detection: default games the user removed stay removed
if [ -f "$DATA/games.txt" ] && [ ! -f "$DATA/games-ignore.txt" ]; then
  grep -vE '^(#|$)' "$MODPATH/defaults/games.txt" | grep -vxFf "$DATA/games.txt" > "$DATA/games-ignore.txt"
fi
[ -f "$DATA/whitelist.txt" ] || cp "$MODPATH/defaults/whitelist.txt" "$DATA/whitelist.txt"
[ -f "$DATA/games.txt" ] || cp "$MODPATH/defaults/games.txt" "$DATA/games.txt"
GN=$(grep -cvE '^(#|$)' "$DATA/games.txt")
WN=$(grep -cvE '^(#|$)' "$DATA/whitelist.txt")
step "Games: $GN, protected apps: $WN"

# Clean copy, used to repair module.prop after a forced power-off
cp "$MODPATH/module.prop" "$MODPATH/defaults/module.prop"

step "Setting file permissions"
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm_recursive "$MODPATH/scripts" 0 0 0755 0755
for f in service.sh action.sh uninstall.sh; do
  [ -f "$MODPATH/$f" ] && set_perm "$MODPATH/$f" 0 0 0755
done
ok "Module files installed"

# ---------- App ----------
# Same approach as AZenith: the app ships inside this ZIP and is installed
# from it right here. Nothing extra to download, and an older copy of the
# app (from an earlier version or a manual install) is replaced in place,
# so its home-screen icon stays where it is.
section "App"
APK="$MODPATH/RyOptimizer.apk"
TMP=/data/local/tmp/ry_optimizer.apk
pm_try() {
  r=$(pm install -r -d --user 0 "$TMP" 2>&1)
  case "$r" in *Success*) return 0 ;; esac
  r=$(cmd package install -r -d --user 0 "$TMP" 2>&1)
  case "$r" in *Success*) return 0 ;; esac
  # Some ROMs block installs from a file path: stream the APK instead
  r=$(cat "$TMP" | pm install -r -d --user 0 -S "$(wc -c < "$TMP")" 2>&1)
  case "$r" in *Success*) return 0 ;; esac
  return 1
}
app_install() {
  cp -f "$APK" "$TMP" && chmod 644 "$TMP" || { r="cannot copy the APK"; return 1; }
  pm_try
  rc=$?
  if [ $rc != 0 ]; then
    case "$r" in
      *UPDATE_INCOMPATIBLE*|*INCONSISTENT_CERTIFICATES*|*SIGNATURE*|*signatures*)
        # Old app signed with a different key: remove it, then install the new one
        info "Replacing the old app"
        pm uninstall --user 0 "$APP" >/dev/null 2>&1 || pm uninstall "$APP" >/dev/null 2>&1
        pm_try; rc=$? ;;
    esac
  fi
  rm -f "$TMP"
  [ $rc = 0 ] && return 0
  warn "$(echo "$r" | tail -n 1)"
  return 1
}
if [ -f "$APK" ]; then
  if pm path "$APP" 2>/dev/null | grep -q package:; then
    step "Updating the Ry Optimizer app"
  else
    step "Installing the Ry Optimizer app"
  fi
  if app_install; then
    pm enable --user 0 "$APP" >/dev/null 2>&1
    rm -f "$APK"
    ok "Done. Ry Optimizer is on your home screen."
    # Start the app's root service now so the app works before the reboot
    if [ -d "/data/data/$APP" ]; then
      ( MODDIR="$MODPATH" setsid sh "$MODPATH/scripts/bridge.sh" serve </dev/null >/dev/null 2>&1 & ) 2>/dev/null
    fi
  else
    warn "Could not install the app."
    info "You can still use the WebUI in your"
    info "root manager. Try flashing again later."
  fi
fi

sync   # everything on storage before the reboot

# ---------- How to use ----------
section "How to use"
info "Open Ry Optimizer from your home screen."
if [ "$ROOT" = "Magisk" ]; then
  info "Also works in WebUI X / MMRL / KsuWebUI."
else
  info "The WebUI button in your root manager"
  info "opens the app too."
fi
info "Action button = quick RAM boost."
info "Tip: protect chat & alarm apps so their"
info "notifications keep arriving."

p " "
p "Done! Reboot your phone to activate"
p "Ry Optimizer."
p " "
