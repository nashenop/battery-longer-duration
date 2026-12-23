#!/system/bin/sh
# v1.3.14: the module optimizes the phone at boot again, but only with safe
# items: background scanning off and more unused preinstalled extras removed.
# CPU speed, RAM, storage, Doze, animations and the manual switches stay stock
# and are never applied at boot.
# If the v1.3.12 restore did not run yet, run it first (old switches, auto
# settings and removed apps go back to stock once).

MODDIR=${0%/*}
DATA=${BLD_DATA:-/data/adb/battery_longer_duration}
FLAG="$DATA/reset_v1312.done"

# Wait for the system to finish booting.
until [ "$(getprop sys.boot_completed)" = "1" ]; do
  sleep 5
done

# Give the settings provider and package manager time to start, so the boot
# is not slowed.
sleep 10

# One-time restore for phones coming from an older version.
if [ ! -f "$FLAG" ]; then
  "$MODDIR/bin/tweaks.sh" revert-all
  "$MODDIR/bin/optimize.sh" revert
  "$MODDIR/bin/debloat.sh" revert
  mkdir -p "$DATA" 2>/dev/null
  : > "$FLAG"
fi

# Safe automatic optimization, every boot.
"$MODDIR/bin/optimize.sh" apply
"$MODDIR/bin/debloat.sh" apply
