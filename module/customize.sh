#!/system/bin/sh
# Magisk / KernelSU / APatch installer script.

if [ "$BOOTMODE" != true ]; then
  abort "! Install from the Magisk, KernelSU or APatch app, not from recovery."
fi

if [ "$API" -lt 33 ]; then
  abort "! This module is made for Android 13 (One UI 5.1) or newer."
fi

ui_print "- Installing Battery Longer Duration"
ui_print "- v1.3.14: lighter system at boot (more unused Samsung extras removed)"
ui_print "- It turns off background scanning and removes unused preinstalled extras"
ui_print "- CPU, RAM, storage and animations stay stock; manual switches run only when tapped"
ui_print "- The first boot from an older version puts old slow values back to stock once"
ui_print "- Web UI: open it from your root manager (WebUI X, MMRL or KernelSU)"

# Clean leftovers from old versions that had the camera tweak.
rm -rf /data/adb/battery_longer_duration/cam60_stock /data/adb/battery_longer_duration/cam60.paths 2>/dev/null
[ -f /data/adb/battery_longer_duration/state.conf ] && sed -i '/^cam60=/d' /data/adb/battery_longer_duration/state.conf 2>/dev/null

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/bin/tweaks.sh" 0 0 0755
set_perm "$MODPATH/bin/optimize.sh" 0 0 0755
set_perm "$MODPATH/bin/debloat.sh" 0 0 0755
set_perm "$MODPATH/bin/maintain.sh" 0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$MODPATH/uninstall.sh" 0 0 0755
