#!/system/bin/sh
# Ry Optimizer - installer (Magisk / KernelSU / KernelSU Next / SukiSU / APatch)
SKIPUNZIP=0

VER=$(sed -n 's/^version=//p' "$MODPATH/module.prop")
p() { ui_print "$1"; }
step() { ui_print "  ▸ $1"; sleep 0.05; }
ok() { ui_print "    ✓ $1"; }
info() { ui_print "    · $1"; }
section() {
  # Judul bagian dengan garis sepanjang 38 kolom
  l=$(printf '%s' "$1" | wc -c); n=$((33 - l)); line=""
  while [ $n -gt 0 ]; do line="$line─"; n=$((n - 1)); done
  ui_print " "; ui_print "  ── $1 $line"
}

p " "
p "  ╭────────────────────────────────────╮"
p "  │                                    │"
p "  │     R Y   O P T I M I Z E R        │"
p "  │     ───────────────────────        │"
p "  │     kernel freezer · game boost    │"
p "  │     deep cleaner · webui           │"
p "  │                                    │"
p "  ╰────────────────────────────────────╯"
p "     versi $VER  ·  by Ryhandd"
p "     github.com/Ryhandd/Ry-Optimizer"

# ---------- Perangkat ----------
section "Perangkat"
info "Model   : $(getprop ro.product.brand) $(getprop ro.product.model)"
info "Android : $(getprop ro.build.version.release) (API $API)"
info "Kernel  : $(uname -r | cut -d- -f1)"
if [ "$KSU" = true ]; then
  if [ "$KSU_NEXT" = true ]; then ROOT="KernelSU Next"; else ROOT="KernelSU"; fi
  info "Root    : $ROOT ($KSU_VER_CODE)"
elif [ "$APATCH" = true ]; then
  ROOT="APatch"; info "Root    : APatch ($APATCH_VER_CODE)"
else
  ROOT="Magisk"; info "Root    : Magisk $MAGISK_VER"
fi

if [ "$API" -lt 29 ]; then
  p " "
  p "  ✗ Butuh Android 10 (API 29) atau lebih baru."
  abort "    Instalasi dibatalkan."
fi

# ---------- Kompatibilitas ----------
section "Kompatibilitas"
AM=0; CG=0
[ "$API" -ge 34 ] && AM=1
ls /sys/fs/cgroup/uid_*/cgroup.freeze >/dev/null 2>&1 && CG=1
[ $AM = 1 ] && ok "ActivityManager freezer   (Android 14+)"
[ $CG = 1 ] && ok "cgroup v2 freezer         (kernel)"
ok "SIGSTOP freezer           (cadangan)"
[ -d /dev/cpuctl/top-app ] && ok "uclamp scheduler          (profil game)"
[ -d /dev/stune/top-app ] && ok "schedtune boost           (profil game)"
if [ $AM = 1 ]; then METHOD="ActivityManager"; elif [ $CG = 1 ]; then METHOD="cgroup v2"; else METHOD="SIGSTOP"; fi
info "Metode yang dipakai: $METHOD"

# ---------- Pemasangan ----------
section "Pemasangan"
DATA=/data/adb/ry_optimizer
step "Menyiapkan folder data"
mkdir -p "$DATA/state"

if [ ! -f "$DATA/config.conf" ]; then
  step "Membuat konfigurasi default"
  cp "$MODPATH/defaults/config.conf" "$DATA/config.conf"
else
  step "Mempertahankan setelan lama"
  # Tambahkan kunci baru dari versi ini tanpa menimpa setelan lama
  grep -E '^[A-Z_]+=' "$MODPATH/defaults/config.conf" | while IFS== read -r k v; do
    grep -q "^$k=" "$DATA/config.conf" || echo "$k=$v" >> "$DATA/config.conf"
  done
fi
[ -f "$DATA/whitelist.txt" ] || cp "$MODPATH/defaults/whitelist.txt" "$DATA/whitelist.txt"
[ -f "$DATA/games.txt" ] || cp "$MODPATH/defaults/games.txt" "$DATA/games.txt"
GN=$(grep -cvE '^(#|$)' "$DATA/games.txt")
WN=$(grep -cvE '^(#|$)' "$DATA/whitelist.txt")
step "Daftar game: $GN  ·  pengecualian: $WN"

step "Mengatur izin file"
set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm_recursive "$MODPATH/scripts" 0 0 0755 0755
for f in service.sh action.sh uninstall.sh; do
  [ -f "$MODPATH/$f" ] && set_perm "$MODPATH/$f" 0 0 0755
done
ok "Semua file terpasang"

# ---------- Selesai ----------
section "Cara pakai"
if [ "$ROOT" = "Magisk" ]; then
  info "WebUI  : buka lewat WebUI X / MMRL / KsuWebUI"
else
  info "WebUI  : tab Modul → Ry Optimizer → ikon WebUI"
fi
info "Action : tombol Action = Boost RAM cepat"
info "Tips   : kecualikan aplikasi chat & alarm"
p "               agar notifikasinya tetap masuk"
info "Repo   : github.com/Ryhandd/Ry-Optimizer"

p " "
p "  ╭────────────────────────────────────╮"
p "  │   ✓ Selesai! Reboot HP kamu untuk  │"
p "  │     mengaktifkan Ry Optimizer.     │"
p "  ╰────────────────────────────────────╯"
p " "
