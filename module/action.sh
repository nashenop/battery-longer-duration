#!/system/bin/sh
# Magisk action button: apply the saved tweaks now and show their state.

MODDIR=${0%/*}
"$MODDIR/bin/optimize.sh" apply
"$MODDIR/bin/debloat.sh" apply
"$MODDIR/bin/tweaks.sh" apply-all
"$MODDIR/bin/tweaks.sh" status
