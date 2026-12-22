#!/system/bin/sh
# v1.3.12: the module does not change the phone at boot any more.
# On the first boot after the update it puts everything back to stock:
# old switch values, automatic scan settings and removed apps.
# After that this script does nothing. Manual switches run only when tapped.

MODDIR=${0%/*}
DATA=${BLD_DATA:-/data/adb/battery_longer_duration}
FLAG="$DATA/reset_v1312.done"

[ -f "$FLAG" ] && exit 0

# Wait for the system to finish booting.
until [ "$(getprop sys.boot_completed)" = "1" ]; do
  sleep 5
done

# Give the settings provider and package manager time to start.
sleep 10

# Put old switch values and auto settings back to stock first, then bring
# back the apps that older versions removed or disabled.
"$MODDIR/bin/tweaks.sh" revert-all
"$MODDIR/bin/optimize.sh" revert
"$MODDIR/bin/debloat.sh" revert

mkdir -p "$DATA" 2>/dev/null
: > "$FLAG"
