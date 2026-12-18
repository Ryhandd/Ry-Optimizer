#!/system/bin/sh
# Ry Optimizer - fungsi bersama
# Dipakai oleh: daemon.sh, ctl.sh, clean.sh, status.sh, perf.sh

MODID=ry_optimizer
[ -z "$MODDIR" ] && MODDIR=/data/adb/modules/$MODID
DATA=${RY_DATA:-/data/adb/$MODID}   # RY_DATA hanya untuk pengujian
STATE=$DATA/state
CONF=$DATA/config.conf
WL=$DATA/whitelist.txt
GAMES=$DATA/games.txt
LOG=$DATA/ryopt.log
FROZEN=$STATE/frozen

export PATH=${RY_PATH:+$RY_PATH:}/system/bin:/system/xbin:/vendor/bin:/product/bin:$PATH

# Busybox dari Magisk / KernelSU / KSU Next / APatch (cadangan untuk awk)
BB=""
for b in /data/adb/magisk/busybox /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox; do
  [ -x "$b" ] && { BB=$b; break; }
done
if command -v awk >/dev/null 2>&1; then AWK=awk; else AWK="$BB awk"; fi

# Aplikasi root manager / host WebUI: tidak pernah dibekukan
HOST_APPS="me.weishu.kernelsu com.rifsxd.ksunext com.sukisu.ultra me.bmax.apatch com.topjohnwu.magisk io.github.vvb2060.magisk io.github.huskydg.magisk io.github.a13e300.ksuwebui com.dergoogler.mmrl com.dergoogler.mmrl.wx"

mkdir -p "$STATE" 2>/dev/null
for f in "$FROZEN" "$WL" "$GAMES" "$STATE/prot" "$STATE/media" "$STATE/vis" "$STATE/seen" "$STATE/pkgs"; do
  [ -f "$f" ] || : > "$f"
done

log() {
  echo "$(date '+%m-%d %H:%M:%S') $*" >> "$LOG"
}

rotate_log() {
  [ -f "$LOG" ] || return 0
  sz=$(wc -c < "$LOG" 2>/dev/null)
  [ "${sz:-0}" -gt 262144 ] && { tail -n 400 "$LOG" > "$LOG.tmp" && mv -f "$LOG.tmp" "$LOG"; }
}

load_conf() {
  ENABLED=1; FREEZE_MODE=always; FREEZE_METHOD=auto; GRACE=8; TICK=4
  PROTECT_MEDIA=1; PROTECT_FGS=0; THAW_INTERVAL=0
  GAME_PROFILE=balanced; GAME_BOOST_RAM=1; KERNEL_TWEAK=1
  AUTO_RAM=1; RAM_THRESHOLD=15; AUTO_CACHE_HOURS=12
  [ -f "$CONF" ] && . "$CONF"
  [ "$TICK" -lt 2 ] 2>/dev/null && TICK=2
  return 0
}

valid_pkg() {
  case "$1" in
    ''|*[!A-Za-z0-9_.]*) return 1 ;;
  esac
  return 0
}

# pid_is <pid> <nama-script>: pid hidup DAN memang menjalankan script kita.
# (File pid ada di /data, jadi setelah reboot nomornya bisa dipakai proses lain.)
pid_is() {
  [ -n "$1" ] && [ -r "/proc/$1/cmdline" ] || return 1
  case "$(tr '\0' ' ' < "/proc/$1/cmdline" 2>/dev/null)" in
    *"$2"*) return 0 ;;
  esac
  return 1
}

daemon_pid() {
  p=$(cat "$STATE/daemon.pid" 2>/dev/null)
  pid_is "$p" daemon.sh && { echo "$p"; return 0; }
  return 1
}

watchdog_pid() {
  p=$(cat "$STATE/watchdog.pid" 2>/dev/null)
  pid_is "$p" watchdog.sh && { echo "$p"; return 0; }
  return 1
}

# Pindahkan proses ke cgroup root. Kalau daemon dijalankan dari WebUI,
# ia ikut cgroup aplikasi root manager dan ikut dibunuh Android saat
# aplikasi itu ditutup. Di cgroup root ia aman.
to_root_cgroup() {
  for f in /sys/fs/cgroup/cgroup.procs /dev/cpuctl/cgroup.procs /dev/cpuset/cgroup.procs /dev/stune/cgroup.procs /acct/cgroup.procs; do
    [ -f "$f" ] && echo "$1" > "$f" 2>/dev/null
  done
}

# Jalankan script terlepas dari pemanggil (sesi & cgroup sendiri)
spawn() {
  if command -v setsid >/dev/null 2>&1; then
    setsid sh "$@" </dev/null >/dev/null 2>&1 &
  else
    nohup sh "$@" </dev/null >/dev/null 2>&1 &
  fi
}

mem_avail_kb() { $AWK '/^MemAvailable:/{print $2; exit}' /proc/meminfo; }
mem_total_kb() { $AWK '/^MemTotal:/{print $2; exit}' /proc/meminfo; }
data_free_kb() { df -k /data 2>/dev/null | tail -n 1 | $AWK '{print $(NF-2)}'; }

# Paket yang sedang terlihat di layar (semua display: split screen,
# jendela mengambang/freeform, PiP, layar lipat, overlay, keyboard).
visible_pkgs() {
  {
    dumpsys window visible 2>/dev/null | $AWK '
      index($0, "Window{") {
        s = substr($0, index($0, "Window{"))
        if (match(s, /u[0-9]+ [A-Za-z0-9_.]+[\/}]/)) {
          s = substr(s, RSTART, RLENGTH); sub(/^u[0-9]+ /, "", s); sub(/.$/, "", s)
          if (index(s, ".")) print s
        }
      }'
    # Sumber kedua (tetap dipakai walau sumber pertama berhasil): activity yang
    # sedang resumed di setiap display/jendela. Melindungi aplikasi yang dipakai
    # kalau format dumpsys window berbeda di ROM tertentu.
    dumpsys activity activities 2>/dev/null | grep -E 'ResumedActivity|mCurrentFocus|mFocusedApp' | $AWK '
      { if (match($0, /u[0-9]+ [A-Za-z0-9_.]+[\/}]/)) {
          s = substr($0, RSTART, RLENGTH); sub(/^u[0-9]+ /, "", s); sub(/.$/, "", s)
          if (index(s, ".")) print s } }'
  } | sort -u
}

# Daftar aplikasi pengguna: "paket uid"
refresh_pkgs() {
  m=$(stat -c %Y /data/system/packages.xml 2>/dev/null)
  [ "$1" != force ] && [ "$m" = "$PKGS_MTIME" ] && [ -s "$STATE/pkgs" ] && return 0
  PKGS_MTIME=$m
  cmd package list packages -3 -U 2>/dev/null | $AWK '
    { p = ""; u = ""
      for (i = 1; i <= NF; i++) {
        if ($i ~ /^package:/) { p = $i; sub(/^package:/, "", p) }
        else if ($i ~ /^uid:/) { u = $i; sub(/^uid:/, "", u); sub(/,.*/, "", u) }
      }
      if (p != "") print p, u }' > "$STATE/pkgs.tmp"
  [ -s "$STATE/pkgs.tmp" ] && mv -f "$STATE/pkgs.tmp" "$STATE/pkgs"
}

# Aplikasi yang dilindungi otomatis (keyboard, launcher, aksesibilitas,
# autofill, telepon/SMS default, wallpaper, VPN aktif, layanan latar aktif)
refresh_prot() {
  {
    for h in $HOST_APPS; do echo "$h"; done
    settings get secure default_input_method 2>/dev/null | cut -d/ -f1
    cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME 2>/dev/null | tail -n 1 | cut -d/ -f1
    settings get secure enabled_accessibility_services 2>/dev/null | tr ':' '\n' | cut -d/ -f1
    settings get secure autofill_service 2>/dev/null | cut -d/ -f1
    for r in android.app.role.DIALER android.app.role.SMS android.app.role.HOME; do
      cmd role get-role-holders "$r" 2>/dev/null | tr ';,' '\n\n'
    done
    dumpsys wallpaper 2>/dev/null | grep -m1 'mWallpaperComponent' | sed -n 's/.*ComponentInfo{\([^/]*\)\/.*/\1/p'
    # Pemilik VPN aktif (uid -> paket)
    vu=$(dumpsys connectivity 2>/dev/null | grep 'Transports: [A-Z|]*VPN' | sed -n 's/.*OwnerUid: \([0-9]*\).*/\1/p' | sort -u)
    for u in $vu; do $AWK -v u="$u" '$2==u{print $1}' "$STATE/pkgs"; done
    if [ "$PROTECT_FGS" = 1 ]; then
      dumpsys activity services 2>/dev/null | $AWK '
        /ServiceRecord\{/ { if (match($0, /u[0-9]+ [A-Za-z0-9_.]+\//)) { s = substr($0, RSTART, RLENGTH); sub(/^u[0-9]+ /, "", s); sub(/.$/, "", s); cur = s } }
        /isForeground=true/ { if (cur != "") print cur }'
    fi
  } 2>/dev/null | grep -E '^[A-Za-z0-9_.]+$' | grep -v '^null$' | sort -u > "$STATE/prot.tmp"
  mv -f "$STATE/prot.tmp" "$STATE/prot"
}

# Aplikasi yang sedang memutar media (musik, podcast, video latar)
refresh_media() {
  dumpsys media_session 2>/dev/null | $AWK '
    /package=/ { p = $0; sub(/.*package=/, "", p); sub(/[ ,].*/, "", p) }
    /state=PlaybackState \{state=3/ { if (p != "") print p }' | sort -u > "$STATE/media.tmp"
  mv -f "$STATE/media.tmp" "$STATE/media"
}

screen_off() {
  dumpsys power 2>/dev/null | grep -qE 'mWakefulness=(Asleep|Dozing)'
}

# ---------- Freeze / thaw ----------

detect_method() {
  m=$FREEZE_METHOD
  CG_OK=0
  ls /sys/fs/cgroup/uid_*/cgroup.freeze >/dev/null 2>&1 && CG_OK=1
  AM_OK=0
  cmd activity help 2>/dev/null | grep -q 'freeze \[--sticky\]' && AM_OK=1
  case "$m" in
    am) [ $AM_OK = 1 ] || m=auto ;;
    cgroup) [ $CG_OK = 1 ] || m=auto ;;
    signal) ;;
    *) m=auto ;;
  esac
  if [ "$m" = auto ]; then
    if [ $AM_OK = 1 ]; then m=am
    elif [ $CG_OK = 1 ]; then m=cgroup
    else m=signal; fi
  fi
  METHOD=$m
  AM_VERIFIED=0
  echo "$METHOD" > "$STATE/method"
}

# freeze_pid <paket> <pid> <uid>
freeze_pid() {
  fp=$1; fpid=$2; fuid=$3; fm=$METHOD
  case "$fm" in
    am)
      r=$(cmd activity freeze --sticky "$fpid" 2>&1)
      case "$r" in *rror*|*nknown*|*xception*) fm=fallback ;; esac
      if [ "$fm" = am ] && [ "$AM_VERIFIED" = 0 ]; then
        cf=/sys/fs/cgroup/uid_$fuid/pid_$fpid/cgroup.freeze
        if [ -f "$cf" ] && [ "$(cat "$cf" 2>/dev/null)" != 1 ]; then
          sleep 0.3
          [ "$(cat "$cf" 2>/dev/null)" != 1 ] && fm=fallback
        fi
        [ "$fm" = am ] && AM_VERIFIED=1
      fi
      if [ "$fm" = fallback ]; then
        if [ "$CG_OK" = 1 ]; then METHOD=cgroup; else METHOD=signal; fi
        echo "$METHOD" > "$STATE/method"
        log "am freeze tidak didukung ROM ini, beralih ke metode $METHOD"
        freeze_pid "$fp" "$fpid" "$fuid"
        return
      fi ;;
    cgroup)
      cf=/sys/fs/cgroup/uid_$fuid/cgroup.freeze
      [ -f "$cf" ] || return 1
      echo 1 > "$cf" 2>/dev/null || return 1 ;;
    signal)
      kill -STOP "$fpid" 2>/dev/null || return 1 ;;
  esac
  echo "$fp $fpid $fuid $fm" >> "$FROZEN"
  return 0
}

_thaw_line() {
  case "$4" in
    am) cmd activity unfreeze --sticky "$2" >/dev/null 2>&1 ;;
    cgroup) echo 0 > "/sys/fs/cgroup/uid_$3/cgroup.freeze" 2>/dev/null ;;
    signal) kill -CONT "$2" 2>/dev/null ;;
  esac
}

thaw_pkg() {
  $AWK -v p="$1" '$1==p' "$FROZEN" | while read -r a b c d; do _thaw_line "$a" "$b" "$c" "$d"; done
  $AWK -v p="$1" '$1!=p' "$FROZEN" > "$FROZEN.tmp"; mv -f "$FROZEN.tmp" "$FROZEN"
}

drop_pid() {
  $AWK -v p="$1" -v q="$2" '!($1==p && $2==q)' "$FROZEN" > "$FROZEN.tmp"; mv -f "$FROZEN.tmp" "$FROZEN"
}

thaw_all() {
  [ -s "$FROZEN" ] || return 0
  while read -r a b c d; do _thaw_line "$a" "$b" "$c" "$d"; done < "$FROZEN"
  : > "$FROZEN"
}

# Pencairan menyeluruh (saat stop/uninstall, juga jika file status hilang)
thaw_hard() {
  thaw_all
  for f in /sys/fs/cgroup/uid_*/cgroup.freeze; do
    [ -f "$f" ] || continue
    u=${f%/cgroup.freeze}; u=${u##*/uid_}
    [ "$u" -ge 10000 ] 2>/dev/null && [ "$(cat "$f" 2>/dev/null)" = 1 ] && echo 0 > "$f" 2>/dev/null
  done
  [ -s "$STATE/pkgs" ] || refresh_pkgs force
  ps -A -o PID,NAME 2>/dev/null | $AWK 'FILENAME==ARGV[1]{t[$1]=1; next} { b=$2; sub(/:.*/, "", b); if (b in t) print $1 }' "$STATE/pkgs" - |
    while read -r pid; do
      kill -CONT "$pid" 2>/dev/null
      [ "$1" = full ] && cmd activity unfreeze --sticky "$pid" >/dev/null 2>&1
    done
}

json_str() { printf '%s' "$1" | tr -d '"\\\n\r'; }
