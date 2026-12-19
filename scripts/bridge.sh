#!/system/bin/sh
# Ry Optimizer - root bridge for the Ry Optimizer app
#   bridge.sh serve : run the server (toybox nc) on 127.0.0.1, one tiny process
#   bridge.sh       : run by nc for each connection (stdin/stdout = socket)
# Only com.ryhandd.ryoptimizer is served (checked through the socket owner uid in
# /proc/net/tcp), and only ctl.sh commands are allowed.

MODDIR=${0%/*}; MODDIR=${MODDIR%/scripts}
PORT=47321
APP=com.ryhandd.ryoptimizer

if [ "$1" = serve ]; then
  . "$MODDIR/scripts/common.sh"
  bridge_pid >/dev/null && exit 0
  echo $$ > "$STATE/bridge.pid"
  to_root_cgroup $$
  exec nc -L -s 127.0.0.1 -p $PORT sh "$MODDIR/scripts/bridge.sh" 2>/dev/null
fi

# ---- one connection ----
export PATH=/system/bin:/system/xbin:/vendor/bin:$PATH
allow=$(stat -c %u "/data/data/$APP" 2>/dev/null)
ino=$(readlink "/proc/$$/fd/0" 2>/dev/null); ino=${ino#socket:[}; ino=${ino%]}
uid=$(cat /proc/net/tcp6 /proc/net/tcp 2>/dev/null | awk -v ino="$ino" -v sp="$(printf '%04X' $PORT)" '
  NR > 0 { loc[NR] = $2; rem[NR] = $3; u[NR] = $8; inode[NR] = $10; n = NR }
  END {
    for (i = 1; i <= n; i++) if (inode[i] == ino) { cp = rem[i]; sub(/.*:/, "", cp) }
    if (cp == "") exit
    for (i = 1; i <= n; i++) {
      l = loc[i]; sub(/.*:/, "", l); r = rem[i]; sub(/.*:/, "", r)
      if (l == cp && r == sp) { print u[i]; exit }
    }
  }')
if [ -z "$allow" ] || [ "$uid" != "$allow" ]; then
  echo "ERR access denied"
  exit 0
fi

IFS= read -r line
case "$line" in
  ''|*[!A-Za-z0-9_.\ -]*) echo "ERR invalid command"; exit 0 ;;
esac
# Buffer the output in a file first: cmd/dumpsys pass their stdout fd to
# system_server, and system_server refuses socket fds.
tmp=/data/adb/ry_optimizer/state/bridge.$$
# shellcheck disable=SC2086
sh "$MODDIR/scripts/ctl.sh" $line </dev/null >"$tmp" 2>/dev/null
cat "$tmp"
rm -f "$tmp"
