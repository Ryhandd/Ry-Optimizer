#!/system/bin/sh
# Ry Optimizer - tombol Action (Magisk 28+, KernelSU, APatch): Boost RAM cepat
MODDIR=${0%/*}

echo "Ry Optimizer - Boost RAM"
echo "------------------------"
r=$(sh "$MODDIR/scripts/clean.sh" ram)
freed=$(echo "$r" | sed -n 's/.*"freed":\([0-9]*\).*/\1/p')
killed=$(echo "$r" | sed -n 's/.*"killed":\([0-9]*\).*/\1/p')
after=$(echo "$r" | sed -n 's/.*"after":\([0-9]*\).*/\1/p')
echo "Aplikasi latar dihentikan : ${killed:-0}"
echo "RAM dibebaskan            : $(( ${freed:-0} / 1024 )) MB"
echo "RAM tersedia sekarang     : $(( ${after:-0} / 1024 )) MB"
echo " "
echo "Buka WebUI untuk clear cache, whitelist, dan profil game."
