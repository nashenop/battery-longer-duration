#!/system/bin/sh
# Runs at late_start service. Applies the saved tweaks again after each boot.

MODDIR=${0%/*}

# Wait for the system to finish booting.
until [ "$(getprop sys.boot_completed)" = "1" ]; do
  sleep 5
done

# Give the settings provider and package manager time to start.
sleep 20

"$MODDIR/bin/tweaks.sh" apply-all
