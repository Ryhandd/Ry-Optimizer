#!/system/bin/sh
# Ry Optimizer - clear RAM & cache dalam
# Pemakaian: clean.sh ram|cache|all [quiet]
# Keluaran JSON satu baris: {"ok":true,"type":"ram","before":KB,"after":KB,"freed":KB,"killed":N}

MODDIR=${0%/*}; MODDIR=${MODDIR%/scripts}
. "$MODDIR/scripts/common.sh"

TYPE=${1:-all}
QUIET=$2

# Jangan biarkan dua pembersihan jalan bersamaan
LOCK=$STATE/clean.lock
if [ -f "$LOCK" ] && pid_is "$(cat "$LOCK" 2>/dev/null)" clean.sh; then
  echo '{"ok":false,"error":"Pembersihan lain sedang berjalan"}'
  exit 0
fi
echo $$ > "$LOCK"
trap 'rm -f "$LOCK"' EXIT

# Daftar terlihat dibuat satu string agar pengecekan tanpa proses baru (cepat)
VIS=" $(visible_pkgs | tr '\n' ' ') "
in_vis() { case "$VIS" in *" $1 "*) return 0 ;; esac; return 1; }

hist() { echo "$(date +%s) $1 $2" >> "$STATE/history"; tail -n 50 "$STATE/history" > "$STATE/history.tmp" && mv -f "$STATE/history.tmp" "$STATE/history"; }

clean_ram() {
  before=$(mem_avail_kb); before=${before:-0}
  [ -s "$STATE/pkgs" ] || refresh_pkgs force
  # Hentikan proses latar aplikasi pengguna (bukan yang terlihat / dikecualikan / dilindungi)
  killed=0
  for p in $(ps -A -o NAME 2>/dev/null | $AWK '
      FILENAME==ARGV[1] { t[$1]=1; next }
      FILENAME==ARGV[2] { if ($1 !~ /^#/) skip[$1]=1; next }
      FILENAME==ARGV[3] { skip[$1]=1; next }
      FILENAME==ARGV[4] { skip[$1]=1; next }
      { b=$1; sub(/:.*/, "", b); if ((b in t) && !(b in skip) && !(b in done)) { done[b]=1; print b } }' \
      "$STATE/pkgs" "$WL" "$STATE/prot" "$STATE/media" -); do
    in_vis "$p" && continue
    cmd activity kill "$p" >/dev/null 2>&1 && killed=$((killed + 1))
  done
  # Kernel: buang page cache/dentry/inode, lalu padatkan memori
  sync
  { echo 3 > /proc/sys/vm/drop_caches; } 2>/dev/null
  { echo 1 > /proc/sys/vm/compact_memory; } 2>/dev/null
  sleep 1
  after=$(mem_avail_kb); after=${after:-0}
  freed=$((after - before)); [ $freed -lt 0 ] && freed=0
  hist ram "$freed"
  [ "$QUIET" = quiet ] || log "Clear RAM: $killed app dihentikan, +$((freed / 1024)) MB"
  RAM_JSON="\"ram\":{\"before\":$before,\"after\":$after,\"freed\":$freed,\"killed\":$killed}"
}

wipe() { # hapus isi folder, bukan foldernya
  [ -d "$1" ] || return 0
  rm -rf "$1"/* "$1"/.[!.]* 2>/dev/null
}

clean_cache() {
  before=$(data_free_kb); before=${before:-0}
  # 1. API sistem: minta Android membuang semua cache aplikasi
  cmd package trim-caches 999999999999999 >/dev/null 2>&1
  # 2. ART: hapus artefak dexopt yang sudah tidak terpakai (Android 14+, aman)
  cmd package art cleanup >/dev/null 2>&1

  RUNP=" $(ps -A -o NAME 2>/dev/null | sed 's/:.*//' | sort -u | tr '\n' ' ') "

  # 3. Cache internal & device-protected setiap aplikasi, semua user
  for d in /data/user/*/* /data/user_de/*/*; do
    [ -d "$d" ] || continue
    p=${d##*/}
    in_vis "$p" && continue
    wipe "$d/cache"
    # code_cache & cache WebView sedang dipakai aplikasi yang hidup: lewati agar tidak crash
    case "$RUNP" in *" $p "*) continue ;; esac
    wipe "$d/code_cache"
    wipe "$d/app_webview/Cache"
    wipe "$d/app_webview/Default/Cache"
    wipe "$d/app_webview/Default/Code Cache"
    wipe "$d/app_webview/Default/GPUCache"
    wipe "$d/app_chrome/Default/Cache"
    wipe "$d/app_chrome/Default/Code Cache"
    wipe "$d/app_chrome/Default/GPUCache"
    wipe "$d/files/.cache"
  done

  # 4. Cache eksternal (Android/data/*/cache) & thumbnail
  for u in /data/media/*; do
    [ -d "$u/Android/data" ] || continue
    for d in "$u"/Android/data/*; do
      p=${d##*/}
      in_vis "$p" && continue
      wipe "$d/cache"
    done
    wipe "$u/DCIM/.thumbnails"
    wipe "$u/Pictures/.thumbnails"
    wipe "$u/Movies/.thumbnails"
    wipe "$u/Music/.thumbnails"
  done

  # 5. Log & sisa sistem yang tidak terpakai
  wipe /data/system/dropbox
  wipe /data/tombstones
  wipe /data/anr
  wipe /data/system/graphicsstats
  wipe /data/log
  wipe /data/misc/logd
  wipe /data/vendor/wlan_logs
  logcat -b all -c >/dev/null 2>&1

  sync
  after=$(data_free_kb); after=${after:-0}
  freed=$((after - before)); [ $freed -lt 0 ] && freed=0
  hist cache "$freed"
  [ "$QUIET" = quiet ] || log "Clear cache: +$((freed / 1024)) MB"
  CACHE_JSON="\"cache\":{\"before\":$before,\"after\":$after,\"freed\":$freed}"
}

RAM_JSON=""; CACHE_JSON=""
case "$TYPE" in
  ram) clean_ram ;;
  cache) clean_cache ;;
  all) clean_ram; clean_cache ;;
  *) echo '{"ok":false,"error":"tipe tidak dikenal"}'; exit 0 ;;
esac

out="{\"ok\":true,\"type\":\"$TYPE\""
[ -n "$RAM_JSON" ] && out="$out,$RAM_JSON"
[ -n "$CACHE_JSON" ] && out="$out,$CACHE_JSON"
echo "$out}"
