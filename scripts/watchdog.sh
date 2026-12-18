#!/system/bin/sh
# Ry Optimizer - penjaga daemon
# Menyalakan ulang daemon bila mati (dibunuh sistem, crash, dsb),
# kecuali pengguna sengaja menekan Stop atau modul dinonaktifkan.

MODDIR=${0%/*}; MODDIR=${MODDIR%/scripts}
. "$MODDIR/scripts/common.sh"

watchdog_pid >/dev/null && exit 0
echo $$ > "$STATE/watchdog.pid"
to_root_cgroup $$
trap '' HUP PIPE

fails=0
while :; do
  [ -f "$MODDIR/remove" ] && break
  if [ ! -f "$MODDIR/disable" ] && [ ! -f "$STATE/stopped" ] && ! daemon_pid >/dev/null; then
    fails=$((fails + 1))
    [ $fails -gt 1 ] && log "Watchdog: daemon tidak berjalan, dinyalakan ulang"
    spawn "$MODDIR/scripts/daemon.sh"
  else
    fails=0
  fi
  sleep 15
done
rm -f "$STATE/watchdog.pid"
