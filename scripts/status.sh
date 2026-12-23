#!/system/bin/sh
# Ry Optimizer - JSON data for the app / WebUI
# Usage: status.sh live|info|apps|sysapps|conf

MODDIR=${0%/*}; MODDIR=${MODDIR%/scripts}
. "$MODDIR/scripts/common.sh"

rd() { head -n 1 "$1" 2>/dev/null; }

tzone() {
  z=$(cat "$STATE/tzone" 2>/dev/null)
  [ -n "$z" ] && [ -f "$z" ] && { echo "$z"; return; }
  z=""
  for pat in 'cpu-1-0' 'cpuss' 'cpu' 'soc_max' 'mtktscpu' 'tsens_tz_sensor' 'soc' 'ap'; do
    for t in /sys/class/thermal/thermal_zone*/type; do
      ty=$(cat "$t" 2>/dev/null)
      case "$ty" in *"$pat"*)
        v=$(cat "${t%/type}/temp" 2>/dev/null)
        [ -n "$v" ] && [ "$v" -gt 0 ] 2>/dev/null && { z=${t%/type}/temp; break 2; } ;;
      esac
    done
  done
  [ -n "$z" ] && echo "$z" > "$STATE/tzone"
  echo "$z"
}

live() {
  mem=$($AWK '/^(MemTotal|MemAvailable|SwapTotal|SwapFree|Cached|Buffers):/ { k=$1; sub(":", "", k); printf "\"%s\":%s,", k, $2 }' /proc/meminfo)
  cpu=$(head -n 1 /proc/stat | $AWK '{ printf "[%d,%d,%d,%d,%d,%d,%d,%d]", $2,$3,$4,$5,$6,$7,$8,$9 }')
  fr=""
  for c in /sys/devices/system/cpu/cpu[0-9]*; do
    f=$(rd "$c/cpufreq/scaling_cur_freq"); fr="$fr${fr:+,}${f:-0}"
  done
  z=$(tzone); ct=0; [ -n "$z" ] && ct=$(rd "$z")
  B=/sys/class/power_supply/battery
  bc=$(rd $B/capacity); bt=$(rd $B/temp); bs=$(rd $B/status); bi=$(rd $B/current_now); bv=$(rd $B/voltage_now)
  gpu=""
  [ -f /sys/class/kgsl/kgsl-3d0/gpu_busy_percentage ] && gpu=$(rd /sys/class/kgsl/kgsl-3d0/gpu_busy_percentage | tr -dc '0-9')
  [ -z "$gpu" ] && [ -f /sys/kernel/gpu/gpu_busy ] && gpu=$(rd /sys/kernel/gpu/gpu_busy | tr -dc '0-9')
  frz=$($AWK '{print $1}' "$FROZEN" | sort -u | $AWK '{ printf "%s\"%s\"", (NR>1?",":""), $1 }')
  fpids=$(wc -l < "$FROZEN" 2>/dev/null)
  vis=$($AWK 'FILENAME==ARGV[1]{t[$1]=1; next} ($1 in t){ printf "%s\"%s\"", (c++?",":""), $1 }' "$STATE/pkgs" "$RUN/vis")
  game=$(rd "$STATE/game")
  prof=""; hot=0; [ -n "$game" ] && [ -f "$RUN/prof" ] && read -r prof hot < "$RUN/prof"
  dp=0; daemon_pid >/dev/null && dp=1
  st=0; [ -f "$STATE/stopped" ] && st=1
  up=$($AWK '{printf "%d", $1}' /proc/uptime)
  la=$($AWK '{print $1}' /proc/loadavg)
  tot=$($AWK '$2=="ram"{r+=$3} $2=="cache"{c+=$3} END{printf "{\"ram\":%d,\"cache\":%d}", r, c}' "$STATE/history" 2>/dev/null)
  [ -z "$tot" ] && tot='{"ram":0,"cache":0}'
  load_conf
  printf '{"daemon":%s,"stopped":%s,"enabled":%s,"mode":"%s","method":"%s","mem":{%s"_":0},"cpu":%s,"freq":[%s],"temp":%s,"bat":{"cap":%s,"temp":%s,"status":"%s","cur":%s,"volt":%s},"gpu":%s,"frozen":[%s],"frozenPids":%s,"visible":[%s],"game":"%s","prof":"%s","hot":%s,"uptime":%s,"load":"%s","totals":%s}\n' \
    "$dp" "$st" "${ENABLED:-0}" "$FREEZE_MODE" "$(rd "$STATE/method")" "$mem" "$cpu" "$fr" "${ct:-0}" \
    "${bc:-0}" "${bt:-0}" "$(json_str "$bs")" "${bi:-0}" "${bv:-0}" "${gpu:-null}" \
    "$frz" "${fpids:-0}" "$vis" "$(json_str "$game")" "$prof" "${hot:-0}" "$up" "$la" "$tot"
}

info() {
  mx=""
  for c in /sys/devices/system/cpu/cpu[0-9]*; do
    f=$(rd "$c/cpufreq/cpuinfo_max_freq"); mx="$mx${mx:+,}${f:-0}"
  done
  root="Magisk"
  if [ -d /data/adb/ksu ]; then
    root="KernelSU"
    [ -n "$(getprop ro.ksun.version 2>/dev/null)" ] && root="KernelSU Next"
    /data/adb/ksud --help 2>/dev/null | head -n 1 | grep -qi next && root="KernelSU Next"
    /data/adb/ksud --help 2>/dev/null | head -n 1 | grep -qi suki && root="SukiSU Ultra"
    pm path com.rifsxd.ksunext >/dev/null 2>&1 && root="KernelSU Next"
    pm path com.sukisu.ultra >/dev/null 2>&1 && root="SukiSU Ultra"
  fi
  [ -d /data/adb/ap ] && root="APatch"
  soc=$(getprop ro.soc.model); [ -z "$soc" ] && soc=$(getprop ro.board.platform)
  ver=$(sed -n 's/^version=//p' "$MODDIR/module.prop")
  am=0; cmd activity help 2>/dev/null | grep -q 'freeze \[--sticky\]' && am=1
  cg=0; cg_ok && cg=1
  printf '{"model":"%s","brand":"%s","android":"%s","sdk":%s,"kernel":"%s","soc":"%s","root":"%s","version":"%s","maxfreq":[%s],"support":{"am":%s,"cgroup":%s}}\n' \
    "$(json_str "$(getprop ro.product.model)")" "$(json_str "$(getprop ro.product.brand)")" \
    "$(getprop ro.build.version.release)" "$(getprop ro.build.version.sdk)" \
    "$(json_str "$(uname -r)")" "$(json_str "$soc")" "$root" "$ver" "$mx" "$am" "$cg"
}

apps() {
  cmd package list packages -3 2>/dev/null | sed 's/^package://' | sort > "$STATE/apps.tmp.$$"
  ps -A -o NAME 2>/dev/null > "$STATE/apps.ps.$$"
  $AWK '
    FILENAME==ARGV[1] { if ($1!="") { n++; ord[n]=$1 }; next }
    FILENAME==ARGV[2] { if ($1!~/^#/) w[$1]=1; next }
    FILENAME==ARGV[3] { if ($1!~/^#/) g[$1]=1; next }
    FILENAME==ARGV[4] { f[$1]=1; next }
    FILENAME==ARGV[5] { b=$1; sub(/:.*/, "", b); r[b]=1; next }
    FILENAME==ARGV[6] { pr[$1]=1; next }
    END {
      printf "["
      for (i=1; i<=n; i++) { p=ord[i]
        printf "%s{\"p\":\"%s\",\"w\":%d,\"g\":%d,\"f\":%d,\"r\":%d,\"s\":%d}", (i>1?",":""), p, (p in w), (p in g), (p in f), (p in r), (p in pr) }
      print "]"
    }' "$STATE/apps.tmp.$$" "$WL" "$GAMES" "$FROZEN" "$STATE/apps.ps.$$" "$RUN/prot"
  rm -f "$STATE/apps.tmp.$$" "$STATE/apps.ps.$$"
}

# System apps offered for freezing (opt-in): p package, z chosen by the user, f frozen, r running, s auto-protected
sysapps() {
  sys_eligible | sort > "$RUN/sysapps.tmp.$$"
  ps -A -o NAME 2>/dev/null > "$RUN/sysapps.ps.$$"
  $AWK '
    FILENAME==ARGV[1] { n++; ord[n]=$1; next }
    FILENAME==ARGV[2] { z[$1]=1; next }
    FILENAME==ARGV[3] { f[$1]=1; next }
    FILENAME==ARGV[4] { b=$1; sub(/:.*/, "", b); r[b]=1; next }
    FILENAME==ARGV[5] { pr[$1]=1; next }
    END {
      printf "["
      for (i=1; i<=n; i++) { p=ord[i]
        printf "%s{\"p\":\"%s\",\"z\":%d,\"f\":%d,\"r\":%d,\"s\":%d}", (i>1?",":""), p, (p in z), (p in f), (p in r), (p in pr) }
      print "]"
    }' "$RUN/sysapps.tmp.$$" "$SYSAPPS" "$FROZEN" "$RUN/sysapps.ps.$$" "$RUN/prot"
  rm -f "$RUN/sysapps.tmp.$$" "$RUN/sysapps.ps.$$"
}

conf() {
  [ -f "$CONF" ] || cp "$MODDIR/defaults/config.conf" "$CONF"
  $AWK -F= '/^[A-Z_]+=/{ printf "%s\"%s\":\"%s\"", (c++?",":"{"), $1, $2 } END { print "}" }' "$CONF"
}

case "$1" in
  live) live ;;
  info) info ;;
  apps) apps ;;
  sysapps) sysapps ;;
  conf) conf ;;
  *) live ;;
esac
