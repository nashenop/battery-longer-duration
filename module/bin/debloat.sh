#!/system/bin/sh
# Battery Longer Duration - automatic debloat for the Galaxy A23 4G (One UI 5.1).
# Usage: debloat.sh apply | revert | status
# Runs at boot with no switches. It removes only ads, marketing, diagnostics
# and unused Samsung extras for your user (user 0). Calls, SMS, mobile data,
# camera, fingerprint, Galaxy Store, Play Store, One UI Home and Samsung
# Keyboard are never touched. Each package is saved in $DATA/debloat.done and
# comes back with "revert", the Restore all button, or module removal.
# The last line starts with OK or ERR.

PATH=/system/bin:/system/xbin:/vendor/bin:/sbin:$PATH
export PATH

DATA=${BLD_DATA:-/data/adb/battery_longer_duration}
DONE="$DATA/debloat.done"
LOG="$DATA/tweaks.log"

# Remove for user 0 (the APK stays in the read-only system image).
REMOVE="com.aura.oobe.samsung com.aura.oobe.samsung.gl android.autoinstalls.config.samsung com.samsung.android.app.spage com.samsung.android.bixby.agent com.samsung.android.bixby.wakeup com.samsung.android.bixby.service com.samsung.android.bixbyvision.framework com.samsung.android.visionintelligence com.samsung.android.app.tips com.samsung.android.voc com.mygalaxy com.samsung.android.knox.analytics.uploader com.samsung.ecomm.global com.microsoft.skydrive com.samsung.android.app.watchmanagerstub com.sec.android.app.chromecustomizations com.samsung.android.arzone com.samsung.android.aremoji com.samsung.android.aremojieditor com.samsung.android.stickercenter com.samsung.android.oneconnect com.samsung.android.game.gamehome com.samsung.android.game.gametools com.samsung.android.game.gos com.samsung.android.rubin.app com.samsung.android.beaconmanager com.google.android.feedback com.google.android.onetimeinitializer com.google.android.partnersetup com.google.android.videos com.samsung.android.smartswitchassistant com.samsung.android.ipsgeofence com.google.android.apps.wellbeing com.samsung.android.wellbeing com.samsung.android.scloud com.samsung.android.mateagent com.samsung.android.smartmirroring"
# Disable for user 0 (kept installed, so carrier/system links stay intact).
DISABLE="com.samsung.android.dqagent com.sec.android.diagmonagent com.samsung.android.sm.devicesecurity"

ALL="$REMOVE $DISABLE"

log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG" 2>/dev/null
}

apply_debloat() {
  mkdir -p "$DATA" 2>/dev/null
  ok=0
  apps=$(pm list packages 2>/dev/null)
  [ -n "$apps" ] || { echo "ERR debloat: package manager gave no answer"; return 1; }
  : >> "$DONE"

  for p in $REMOVE; do
    # Skip a package that the phone does not have, or that we already removed.
    echo "$apps" | grep -qx "package:$p" || continue
    grep -qx "remove $p" "$DONE" 2>/dev/null && continue
    if pm uninstall -k --user 0 "$p" >/dev/null 2>&1; then
      echo "remove $p" >> "$DONE"
      ok=$((ok + 1))
    fi
  done

  for p in $DISABLE; do
    echo "$apps" | grep -qx "package:$p" || continue
    grep -qx "disable $p" "$DONE" 2>/dev/null && continue
    if pm disable-user --user 0 "$p" >/dev/null 2>&1; then
      echo "disable $p" >> "$DONE"
      ok=$((ok + 1))
    fi
  done

  log "debloat apply done ($ok packages)"
  echo "OK debloat apply $ok"
}

revert_debloat() {
  fail=0
  n=0
  if [ -f "$DONE" ]; then
    while IFS=' ' read -r op p; do
      [ -n "$op" ] && [ -n "$p" ] || continue
      if [ "$op" = "remove" ]; then
        cmd package install-existing --user 0 "$p" >/dev/null 2>&1 || fail=1
      elif [ "$op" = "disable" ]; then
        pm enable --user 0 "$p" >/dev/null 2>&1 || pm enable "$p" >/dev/null 2>&1 || fail=1
      fi
      n=$((n + 1))
    done < "$DONE"
    rm -f "$DONE"
  fi
  log "debloat revert done ($n packages)"
  if [ "$fail" = 0 ]; then
    echo "OK debloat revert $n"
  else
    echo "ERR debloat revert: some packages could not be restored"
    return 1
  fi
}

status_debloat() {
  for p in $ALL; do
    if [ -f "$DONE" ] && grep -qE "^(remove|disable) $p$" "$DONE" 2>/dev/null; then
      echo "$p=1"
    else
      echo "$p=0"
    fi
  done
  echo "OK debloat status"
}

case "$1" in
  apply)
    apply_debloat
    ;;
  revert)
    revert_debloat
    ;;
  status)
    status_debloat
    ;;
  *)
    echo "ERR usage: debloat.sh apply | revert | status"
    exit 1
    ;;
esac
