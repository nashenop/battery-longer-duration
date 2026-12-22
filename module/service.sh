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
"$MODDIR/bin/optimize.sh" apply
"$MODDIR/bin/debloat.sh" apply
"$MODDIR/bin/tweaks.sh" apply-all

# Light maintenance every 3 days in the background (app compile, cache trim, storage trim).
nohup sh "$MODDIR/bin/maintain.sh" run >/dev/null 2>&1 &
