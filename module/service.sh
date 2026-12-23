#!/system/bin/sh
# v1.3.15: no automatic debloat. Apps removed by older versions come back
# once, then the module only tunes safe parameters at boot: background
# scanning off, faster animations and fewer Wi-Fi suggestion scans.
# CPU speed, RAM, storage, Doze and the manual switches stay stock and are
# never applied at boot.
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

# Bring back any app that older versions removed (v1.3.13 and v1.3.14).
# Nothing is debloated automatically any more.
if [ -f "$DATA/debloat.done" ]; then
  "$MODDIR/bin/debloat.sh" revert
fi

# Safe automatic parameter optimization, every boot.
"$MODDIR/bin/optimize.sh" apply
