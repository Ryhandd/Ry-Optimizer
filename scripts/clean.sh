#!/system/bin/sh
# Ry Optimizer - clear RAM & deep cache clean
# Usage: clean.sh ram|cache|all [quiet]
# Prints one line of JSON: {"ok":true,"type":"ram","before":KB,"after":KB,"freed":KB,"killed":N}

MODDIR=${0%/*}; MODDIR=${MODDIR%/scripts}
. "$MODDIR/scripts/common.sh"

TYPE=${1:-all}
QUIET=$2

# Never run two cleanups at once
LOCK=$STATE/clean.lock
if [ -f "$LOCK" ] && pid_is "$(cat "$LOCK" 2>/dev/null)" clean.sh; then
  echo '{"ok":false,"error":"Another cleanup is already running"}'
  exit 0
fi
echo $$ > "$LOCK"
trap 'rm -f "$LOCK"' EXIT

# Visible list as one string, so checks need no extra processes (fast)
VIS=" $(visible_pkgs | tr '\n' ' ') "
in_vis() { case "$VIS" in *" $1 "*) return 0 ;; esac; return 1; }

hist() { echo "$(date +%s) $1 $2" >> "$STATE/history"; tail -n 50 "$STATE/history" > "$STATE/history.tmp" && mv -f "$STATE/history.tmp" "$STATE/history"; }

clean_ram() {
  before=$(mem_avail_kb); before=${before:-0}
  [ -s "$STATE/pkgs" ] || refresh_pkgs force
  # Stop background user apps (not visible / protected / auto-protected ones)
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
  # Kernel: drop page cache/dentries/inodes, then compact memory
  sync
  { echo 3 > /proc/sys/vm/drop_caches; } 2>/dev/null
  { echo 1 > /proc/sys/vm/compact_memory; } 2>/dev/null
  sleep 1
  after=$(mem_avail_kb); after=${after:-0}
  freed=$((after - before)); [ $freed -lt 0 ] && freed=0
  hist ram "$freed"
  [ "$QUIET" = quiet ] || log "Clear RAM: $killed apps stopped, +$((freed / 1024)) MB"
  RAM_JSON="\"ram\":{\"before\":$before,\"after\":$after,\"freed\":$freed,\"killed\":$killed}"
}

# wipe <dir>... : delete the CONTENTS of each dir (not the dir itself). Checks use
# shell builtins only and everything is removed by a single rm process. Empty
# dirs spawn no process at all, so repeat cleanups are instant.
wipe() {
  _n=$#
  while [ $_n -gt 0 ]; do
    _d=$1; shift; _n=$((_n - 1))
    [ -d "$_d" ] || continue
    for _f in "$_d"/* "$_d"/.[!.]*; do
      [ -e "$_f" ] || [ -L "$_f" ] || continue
      set -- "$@" "$_f"
    done
  done
  [ $# -gt 0 ] && rm -rf "$@" 2>/dev/null
  return 0
}

clean_cache() {
  before=$(data_free_kb); before=${before:-0}
  # 1. System API: ask Android to trim every app cache
  cmd package trim-caches 999999999999999 >/dev/null 2>&1
  # 2. ART: remove unused dexopt artifacts (Android 14+, safe).
  #    Can take tens of seconds, so it runs in the background and results show right away.
  ( cmd package art cleanup </dev/null >/dev/null 2>&1 & )

  RUNP=" $(ps -A -o NAME 2>/dev/null | sed 's/:.*//' | sort -u | tr '\n' ' ') "

  # 3. Internal & device-protected cache of every app, all users
  for d in /data/user/*/* /data/user_de/*/*; do
    [ -d "$d" ] || continue
    p=${d##*/}
    in_vis "$p" && continue
    # code_cache & WebView caches are in use by running apps: skip them to avoid crashes
    case "$RUNP" in
      *" $p "*) wipe "$d/cache" "$d/files/.cache" ;;
      *) wipe "$d/cache" "$d/files/.cache" "$d/code_cache" \
           "$d/app_webview/Cache" "$d/app_webview/Default/Cache" "$d/app_webview/Default/Code Cache" "$d/app_webview/Default/GPUCache" \
           "$d/app_chrome/Default/Cache" "$d/app_chrome/Default/Code Cache" "$d/app_chrome/Default/GPUCache" ;;
    esac
  done

  # 4. External cache (Android/data/*/cache) & thumbnails
  for u in /data/media/*; do
    [ -d "$u/Android/data" ] || continue
    for d in "$u"/Android/data/*; do
      p=${d##*/}
      in_vis "$p" && continue
      wipe "$d/cache"
    done
    wipe "$u/DCIM/.thumbnails" "$u/Pictures/.thumbnails" "$u/Movies/.thumbnails" "$u/Music/.thumbnails"
  done

  # 5. Logs & unused system leftovers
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
  *) echo '{"ok":false,"error":"unknown type"}'; exit 0 ;;
esac

out="{\"ok\":true,\"type\":\"$TYPE\""
[ -n "$RAM_JSON" ] && out="$out,$RAM_JSON"
[ -n "$CACHE_JSON" ] && out="$out,$CACHE_JSON"
echo "$out}"
