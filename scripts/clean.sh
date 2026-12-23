#!/system/bin/sh
# Ry Optimizer - clear RAM & deep cache clean
# Usage: clean.sh ram|cache|all [quiet]
# Prints one line of JSON: {"ok":true,"type":"ram","before":KB,"after":KB,"freed":KB,"killed":N}

MODDIR=${0%/*}; MODDIR=${MODDIR%/scripts}
. "$MODDIR/scripts/common.sh"

TYPE=${1:-all}
ROOTFS=$RY_ROOT   # empty on a real device; for testing only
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

hist() { echo "$(date +%s) $1 $2" >> "$STATE/history"; tail -n 50 "$STATE/history" > "$STATE/history.tmp.$$" && mv -f "$STATE/history.tmp.$$" "$STATE/history"; }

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
      "$STATE/pkgs" "$WL" "$RUN/prot" "$RUN/media" -); do
    in_vis "$p" && continue
    cmd activity kill "$p" >/dev/null 2>&1 && killed=$((killed + 1))
  done
  # Kernel: drop page cache/dentries/inodes, then compact memory. Only when the user asks:
  # the page cache is reusable anyway, and dropping it makes a game that is just
  # starting (or the next app) read everything from storage again.
  if [ "$QUIET" != quiet ]; then
    sync
    { echo 3 > "$ROOTFS/proc/sys/vm/drop_caches"; } 2>/dev/null
    { echo 1 > "$ROOTFS/proc/sys/vm/compact_memory"; } 2>/dev/null
  fi
  sleep 1
  after=$(mem_avail_kb); after=${after:-0}
  freed=$((after - before)); [ $freed -lt 0 ] && freed=0
  hist ram "$freed"
  [ "$QUIET" = quiet ] || log "Clear RAM: $killed apps stopped, +$((freed / 1024)) MB"
  RAM_JSON="\"ram\":{\"before\":$before,\"after\":$after,\"freed\":$freed,\"killed\":$killed}"
}

# wipe <dir>... : delete the CONTENTS of each dir, never the dir itself.
# An app owns its data folder and could turn "cache" (or a parent of it) into a symlink
# to somebody else's data, and we are root. So: enter the dir, check that this really is
# the path we asked for, and delete relative to it. Swapping a folder for a link
# afterwards changes nothing, because we already are inside the real one.
# Checks use shell builtins only; empty dirs spawn no process, so repeats are instant.
wipe() {
  for _d in "$@"; do
    [ -d "$_d" ] && [ ! -L "$_d" ] || continue
    cd -P "$_d" 2>/dev/null || continue
    [ "$PWD" = "$_d" ] || continue
    _n=0; set --
    for _f in * .[!.]* ..?*; do
      [ -e "$_f" ] || [ -L "$_f" ] || continue
      set -- "$@" "./$_f"; _n=$((_n + 1))
      # In batches: a huge cache would not fit on one command line
      [ $_n -ge 400 ] && { rm -rf "$@" 2>/dev/null; _n=0; set --; }
    done
    [ $_n -gt 0 ] && rm -rf "$@" 2>/dev/null
  done
  cd / || return 1
}

# real <dir>: its physical path (/data/user/0 is itself a link to /data/data)
real() { ( cd -P "$1" 2>/dev/null && echo "$PWD" ); }

clean_cache() {
  before=$(data_free_kb); before=${before:-0}
  # 1. ART: remove unused dexopt artifacts (Android 14+, safe).
  #    Can take tens of seconds, so it runs in the background and results show right away.
  ( cmd package art cleanup </dev/null >/dev/null 2>&1 & )

  RUNP=" $(ps -A -o NAME 2>/dev/null | sed 's/:.*//' | sort -u | tr '\n' ' ') "
  # Leave protected apps alone (yours and automatic ones) and apps playing media:
  # they are working in the background right now. Android's own trim-caches is not
  # used, because it can't skip them.
  SKIP=$(cat "$WL" "$RUN/prot" "$RUN/media" 2>/dev/null | grep -v '^#' | sort -u | tr '\n' ' ')
  SKIP="$VIS$SKIP "
  skip() { case "$SKIP" in *" $1 "*) return 0 ;; esac; return 1; }

  # 2. Internal & device-protected cache of every app, all users
  for u in "$ROOTFS"/data/user/* "$ROOTFS"/data/user_de/*; do
    u=$(real "$u"); [ -n "$u" ] || continue
    for d in "$u"/*; do
      [ -d "$d" ] && [ ! -L "$d" ] || continue
      p=${d##*/}
      skip "$p" && continue
      # code_cache & WebView caches are in use by running apps: skip them to avoid crashes
      case "$RUNP" in
        *" $p "*) wipe "$d/cache" ;;
        *) wipe "$d/cache" "$d/code_cache" \
             "$d/app_webview/Cache" "$d/app_webview/Default/Cache" "$d/app_webview/Default/Code Cache" "$d/app_webview/Default/GPUCache" \
             "$d/app_chrome/Default/Cache" "$d/app_chrome/Default/Code Cache" "$d/app_chrome/Default/GPUCache" ;;
      esac
    done
  done

  # 3. External cache (Android/data/*/cache) & thumbnails
  for u in "$ROOTFS"/data/media/*; do
    u=$(real "$u"); [ -n "$u" ] && [ -d "$u/Android/data" ] || continue
    for d in "$u"/Android/data/*; do
      skip "${d##*/}" && continue
      wipe "$d/cache"
    done
    wipe "$u/DCIM/.thumbnails" "$u/Pictures/.thumbnails" "$u/Movies/.thumbnails" "$u/Music/.thumbnails"
  done

  # 4. Logs & unused system leftovers
  for d in system/dropbox tombstones anr system/graphicsstats log misc/logd vendor/wlan_logs; do
    wipe "$ROOTFS/data/$d"
  done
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
