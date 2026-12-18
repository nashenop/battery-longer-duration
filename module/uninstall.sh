#!/system/bin/sh
# Revert every saved tweak before the module is removed.

MODDIR=${0%/*}
"$MODDIR/bin/tweaks.sh" revert-all
rm -rf /data/adb/battery_longer_duration
