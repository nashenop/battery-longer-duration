#!/system/bin/sh
# Magisk action button: apply the switches you turned on and show their state.

MODDIR=${0%/*}
"$MODDIR/bin/tweaks.sh" apply-all
"$MODDIR/bin/tweaks.sh" status
