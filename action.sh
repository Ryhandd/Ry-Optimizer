#!/system/bin/sh
# Ry Optimizer - Action button (Magisk 28+, KernelSU, APatch): quick RAM boost
MODDIR=${0%/*}

echo "Ry Optimizer - Boost RAM"
echo "------------------------"
r=$(sh "$MODDIR/scripts/clean.sh" ram)
freed=$(echo "$r" | sed -n 's/.*"freed":\([0-9]*\).*/\1/p')
killed=$(echo "$r" | sed -n 's/.*"killed":\([0-9]*\).*/\1/p')
after=$(echo "$r" | sed -n 's/.*"after":\([0-9]*\).*/\1/p')
echo "Background apps stopped : ${killed:-0}"
echo "RAM freed               : $(( ${freed:-0} / 1024 )) MB"
echo "RAM available now        : $(( ${after:-0} / 1024 )) MB"
echo " "
echo "Open the Ry Optimizer app for cache cleaning, protected apps and game profiles."
