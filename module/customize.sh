#!/system/bin/sh
# Magisk / KernelSU / APatch installer script.

if [ "$BOOTMODE" != true ]; then
  abort "! Install from the Magisk, KernelSU or APatch app, not from recovery."
fi

if [ "$API" -lt 33 ]; then
  abort "! This module is made for Android 13 (One UI 5.1) or newer."
fi

ui_print "- Installing Battery Longer Duration"
ui_print "- Automatic system optimization runs at every boot"
ui_print "- Animations, CPU speed and storage stay at their stock values"
ui_print "- Automatic debloat runs at every boot and is reversible"
ui_print "- Storage trim runs every 3 days; no app compile or cache wipe"
ui_print "- Slow values from old versions are set back to stock at boot"
# v1.3.6: turn off every switch that is not a safe default (dark, bright).
# Old switches such as power saver, CPU cap, low RAM, Doze timers, Google
# Play Services limits and heavy-app sleep were slowing the phone down at
# every boot. You can turn any of them back on in the UI.
sh "$MODPATH/bin/tweaks.sh" list 2>/dev/null | while IFS='=' read -r t v; do
  [ "$v" = "on" ] || continue
  case "$t" in dark|bright) continue ;; esac
  sh "$MODPATH/bin/tweaks.sh" off "$t" >/dev/null 2>&1
done
ui_print "- Old tweak switches are off; only Dark mode and Adaptive brightness stay on"
# Clean leftovers from old versions that had the camera tweak.
rm -rf /data/adb/battery_longer_duration/cam60_stock /data/adb/battery_longer_duration/cam60.paths 2>/dev/null
[ -f /data/adb/battery_longer_duration/state.conf ] && sed -i '/^cam60=/d' /data/adb/battery_longer_duration/state.conf 2>/dev/null
ui_print "- Web UI: open it from your root manager (WebUI X, MMRL or KernelSU)"

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/bin/tweaks.sh" 0 0 0755
set_perm "$MODPATH/bin/optimize.sh" 0 0 0755
set_perm "$MODPATH/bin/debloat.sh" 0 0 0755
set_perm "$MODPATH/bin/maintain.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
