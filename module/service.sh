#!/system/bin/sh
# Runs at late_start service. Applies the saved tweaks again after each boot.

MODDIR=${0%/*}

# Wait for the system to finish booting.
until [ "$(getprop sys.boot_completed)" = "1" ]; do
  sleep 5
done

# Give the settings provider and package manager time to start.
sleep 20

# Automatic system optimization and debloat run first, with no switches.
# v1.3.11: no background storage trim at boot. It could slow the phone while
# it ran. Use the manual "Trim the storage" switch when you want it.
"$MODDIR/bin/optimize.sh" apply
"$MODDIR/bin/debloat.sh" apply
"$MODDIR/bin/tweaks.sh" apply-all
