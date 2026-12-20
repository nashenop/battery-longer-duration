#!/system/bin/sh
# Battery Longer Duration - tweak controller.
# Usage: tweaks.sh on <id> | off <id> | list | reset | apply-all | revert-all | status
# Every action prints a final line that starts with OK or ERR so the Web UI can read it.

# Use the normal system tools even if the caller has a small PATH.
PATH=/system/bin:/system/xbin:/vendor/bin:/sbin:$PATH
export PATH

DATA=${BLD_DATA:-/data/adb/battery_longer_duration}
STATE="$DATA/state.conf"
LOG="$DATA/tweaks.log"
# Module root folder (the folder that holds module.prop). The camera tweak
# writes an overlay file into $MODDIR/system so Magisk mounts it at boot.
MODDIR=${BLD_MODDIR:-$(cd "${0%/*}/.." 2>/dev/null && pwd)}

ALL_IDS="power adaptive sleep dark bright anim hz60 res debloat dexopt lowram scan writeback governor prime dqa cpucap noanim gpu swappiness readahead compile cam60 a23big hz90 iosched cache tcp ffspeed ffsmooth ffbattery doze screenoff freezer gmsbg dataon battprotect nospeed wifisave gmsdoze deepsleep datasaver trim lmk netbuff cachetrim"
DEFAULT_ON="power adaptive sleep dark bright"
BLOAT="com.samsung.android.bixby.agent com.samsung.android.bixby.wakeup com.samsung.android.app.spage"
DQA="com.samsung.android.dqagent"

mkdir -p "$DATA" 2>/dev/null

log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG" 2>/dev/null
}

# ---------- state file ----------

get_state() {
  v=""
  [ -f "$STATE" ] && v=$(grep "^$1=" "$STATE" 2>/dev/null | tail -n 1 | cut -d= -f2)
  if [ "$v" = "on" ]; then echo on; else echo off; fi
}

set_state() {
  [ -f "$STATE" ] || : > "$STATE"
  grep -v "^$1=" "$STATE" > "$STATE.tmp" 2>/dev/null
  echo "$1=$2" >> "$STATE.tmp"
  mv "$STATE.tmp" "$STATE"
}

onoff() {
  # $1 = on/off, prints 1 or 0
  if [ "$1" = "on" ]; then echo 1; else echo 0; fi
}

# Save a setting the first time, then write the new value. The file keeps
# "<namespace> <key>=<old value>" lines, so off can put every value back.
set_saved() {
  sf=$1
  ns=$2
  key=$3
  val=$4
  if [ ! -f "$sf" ] || ! grep -q "^$ns $key=" "$sf" 2>/dev/null; then
    cur=$(settings get "$ns" "$key" 2>/dev/null)
    case "$cur" in ''|null) cur=__null__ ;; esac
    echo "$ns $key=$cur" >> "$sf"
  fi
  settings put "$ns" "$key" "$val"
}

restore_saved() {
  sf=$1
  [ -f "$sf" ] || return 0
  fail=0
  while IFS='=' read -r nk val; do
    ns=${nk%% *}
    key=${nk#* }
    [ -n "$ns" ] && [ -n "$key" ] || continue
    if [ "$val" = "__null__" ]; then
      settings delete "$ns" "$key" >/dev/null 2>&1
    else
      settings put "$ns" "$key" "$val" || fail=1
    fi
  done < "$sf"
  rm -f "$sf"
  return "$fail"
}

# ---------- floating_feature.xml helpers ----------
# Samsung reads feature flags from floating_feature.xml. The system file is
# read-only, so write a patched copy into the module overlay folder.
FF_FILES="/system/etc/floating_feature.xml /vendor/etc/floating_feature.xml /product/etc/floating_feature.xml /system_ext/etc/floating_feature.xml /odm/etc/floating_feature.xml"
FF_RELS="system/etc/floating_feature.xml vendor/etc/floating_feature.xml product/etc/floating_feature.xml system_ext/etc/floating_feature.xml odm/etc/floating_feature.xml"

ff_tags_for() {
  # Print the TAG=VALUE list for one floating feature tweak.
  case "$1" in
    ffspeed)
      echo "SEC_FLOATING_FEATURE_COMMON_SUPPORT_HIGH_PERFORMANCE_MODE=TRUE SEC_FLOATING_FEATURE_SYSTEM_SUPPORT_ENHANCED_CPU_RESPONSIVENESS=TRUE"
      ;;
    ffsmooth)
      echo "SEC_FLOATING_FEATURE_LAUNCHER_CONFIG_ANIMATION_TYPE=HighEnd SEC_FLOATING_FEATURE_FRAMEWORK_SUPPORT_SMOOTH_SCROLL=TRUE SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_3D_SURFACE_TRANSITION_FLAG=TRUE"
      ;;
    ffbattery)
      # Do not turn off screen blur here. On One UI 7 the blur flags are the
      # system transparency. Old module versions wrote FALSE; ff_patch_one
      # puts those two flags back to TRUE so transparency works again.
      echo "SEC_FLOATING_FEATURE_COMMON_SUPPORT_ULTRA_POWER_SAVING=TRUE SEC_FLOATING_FEATURE_COMMON_SUPPORT_SAMSUNG_MARKETING_INFO=FALSE SEC_FLOATING_FEATURE_COMMON_SUPPORT_SMART_SWITCH=FALSE"
      ;;
  esac
}

ff_patch_one() {
  # $1 = source file, $2 = overlay file, $3 = TAG=VALUE list
  fsrc=$1
  fdst=$2
  ftags=$3
  grep -q '</SecFloatingFeatureSet>' "$fsrc" 2>/dev/null || return 1
  mkdir -p "${fdst%/*}" 2>/dev/null || return 1
  ftmp="$fdst.tmp"
  ftmp2="$fdst.tmp2"
  sed 's#</SecFloatingFeatureSet>##' "$fsrc" > "$ftmp" 2>/dev/null || { rm -f "$ftmp"; return 1; }
  for kv in $ftags; do
    ftag=${kv%%=*}
    fval=${kv#*=}
    if grep -q "<$ftag>" "$ftmp" 2>/dev/null; then
      sed "s#<$ftag>[^<]*</$ftag>#<$ftag>$fval</$ftag>#g" "$ftmp" > "$ftmp2" 2>/dev/null && mv "$ftmp2" "$ftmp"
    else
      echo "    <$ftag>$fval</$ftag>" >> "$ftmp"
    fi
  done
  # Repair blur flags that old versions turned off. On One UI 7 these flags
  # control the transparency of panels, menus and dialogs.
  for ftag in SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_PARTIAL_BLUR SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_CAPTURED_BLUR; do
    if grep -q "<$ftag>FALSE</$ftag>" "$ftmp" 2>/dev/null; then
      sed "s#<$ftag>FALSE</$ftag>#<$ftag>TRUE</$ftag>#g" "$ftmp" > "$ftmp2" 2>/dev/null && mv "$ftmp2" "$ftmp"
    fi
  done
  echo '</SecFloatingFeatureSet>' >> "$ftmp"
  mv "$ftmp" "$fdst" 2>/dev/null || { rm -f "$ftmp"; return 1; }
  chmod 0644 "$fdst" 2>/dev/null
  chown 0:0 "$fdst" 2>/dev/null
  fdir=${fdst%/*}
  while [ "$fdir" != "$MODDIR" ] && [ -n "$fdir" ] && [ "$fdir" != "/" ]; do
    chmod 0755 "$fdir" 2>/dev/null
    fdir=${fdir%/*}
  done
  fctx=$(ls -Z "$fsrc" 2>/dev/null | sed -n 's/^\([^ ]*\) .*/\1/p' | head -n 1)
  case "$fctx" in
    u:object_r:*) chcon "$fctx" "$fdst" 2>/dev/null ;;
  esac
  return 0
}

# ---------- camera-feature.xml helpers ----------
CAMSTOCK="$DATA/cam60_stock"
CKEY="BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_1920X1080_60FPS"
CPRO="SUPPORT_PRO_VIDEO_WIDE_LENS_60FPS"
CAM_PATHS="/system/cameradata/camera-feature.xml /system/cameradata/camera-features.xml /vendor/etc/camera-feature.xml /vendor/etc/cameradata/camera-feature.xml /vendor/cameradata/camera-feature.xml /product/etc/cameradata/camera-feature.xml /product/etc/camera-feature.xml /product/cameradata/camera-feature.xml /system/etc/camera-feature.xml /system/etc/cameradata/camera-feature.xml /odm/etc/camera-feature.xml /odm/etc/cameradata/camera-feature.xml /system_ext/etc/camera-feature.xml /system_ext/etc/cameradata/camera-feature.xml"

# Print every camera-feature XML found on the phone, one path per line.
cam_candidates() {
  for c in $CAM_PATHS; do
    [ -f "$c" ] && echo "$c"
  done
  for d in /system/cameradata /system_ext/cameradata /vendor/etc /vendor/cameradata /product/etc /product/cameradata /odm/etc /odm/cameradata /system/etc; do
    [ -d "$d" ] || continue
    find "$d" -maxdepth 2 -type f \( -name 'camera-feature.xml' -o -name 'camera-features.xml' \) 2>/dev/null
  done
  return 0
}

# Join multi-line <local ...> elements into one line. Some Samsung builds
# break the attributes over two lines, and a line-only patch would cut them.
cam60_flatten() {
  cin=$1
  cout=$2
  awk '
    function endtag(s) { return (s ~ /\/>[ \t]*$/ || s ~ />[ \t]*$/) }
    BEGIN { inl=0; buf="" }
    {
      line=$0
      sub(/\r$/, "", line)
      if (inl) {
        buf = buf " " line
        if (endtag(line)) { print buf; inl=0; buf="" }
        next
      }
      if (line ~ /<local[ \t]/ && !endtag(line)) { inl=1; buf=line; next }
      print line
    }
    END { if (inl) print buf }
  ' "$cin" > "$cout"
}

# Print one XML line with attribute $2 set to $3 (adds it if it is missing).
cam_set_attr() {
  case "$1" in
    *" $2=\""*) printf '%s\n' "$1" | sed "s/ $2=\"[^\"]*\"/ $2=\"$3\"/" ;;
    *'/>'*) printf '%s\n' "$1" | sed "s# */># $2=\"$3\"/>#" ;;
    *) printf '%s\n' "$1" ;;
  esac
}

# Patch one camera-feature.xml copy into the module overlay folder.
# Sets CAM_WROTE=1 only when the overlay file is new or changed.
cam60_patch_one() {
  csrc=$1
  cdst=$2
  grep -q '</resources>' "$csrc" 2>/dev/null || return 1
  mkdir -p "${cdst%/*}" 2>/dev/null || return 1
  cflat="$cdst.flat"
  ctmp="$cdst.tmp"
  cnew="$cdst.new"
  cnew2="$cdst.new2"
  cam60_flatten "$csrc" "$cflat" 2>/dev/null || { rm -f "$cflat"; return 1; }

  # Drop old 60 fps and Pro video lines, so a rebuild never stacks duplicates.
  grep -v "name=\"$CKEY\"" "$cflat" > "$ctmp" 2>/dev/null || { rm -f "$cflat" "$ctmp"; return 1; }
  line=$(grep 'name="BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_1920X1080"' "$ctmp" | head -n 1)
  [ -n "$line" ] || line=$(grep 'name="BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_1920X1080_30FPS"' "$ctmp" | head -n 1)
  [ -n "$line" ] || line=$(grep 'name="BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_1280X720"' "$ctmp" | head -n 1)
  [ -n "$line" ] || line=$(grep 'name="BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_' "$ctmp" | head -n 1)
  [ -n "$line" ] || { rm -f "$cflat" "$ctmp"; return 1; }

  line=$(printf '%s\n' "$line" | sed "s/name=\"[^\"]*\"/name=\"$CKEY\"/")
  # Set every value that the 60 fps mode needs. vdis and effects stay off
  # because they add work on a weak phone and can hide or crash the mode.
  for kv in value=true hdr=true hdr10=false vdis=false super-vdis=false effect=false object-tracking=false seamless-zoom-support=false physical-zoom-supported=false external-storage-support=false uw-support=false supported-mode=video,pro_video; do
    line=$(cam_set_attr "$line" "${kv%%=*}" "${kv#*=}")
  done

  grep -v "name=\"$CPRO\"" "$ctmp" > "$cnew" 2>/dev/null || { rm -f "$cflat" "$ctmp" "$cnew"; return 1; }
  awk -v p="$line" -v q="$CPRO" '{ if ($0 ~ /<\/resources>/) { print "    " p; print "    <local name=\"" q "\" value=\"true\"/>" } print }' "$cnew" > "$cnew2" 2>/dev/null || { rm -f "$cflat" "$ctmp" "$cnew" "$cnew2"; return 1; }

  grep -q "name=\"$CKEY\"" "$cnew2" 2>/dev/null && grep -q '</resources>' "$cnew2" 2>/dev/null || { rm -f "$cflat" "$ctmp" "$cnew" "$cnew2"; return 1; }
  if [ -f "$cdst" ] && cmp -s "$cnew2" "$cdst" 2>/dev/null; then
    rm -f "$cflat" "$ctmp" "$cnew" "$cnew2"
    return 0
  fi
  mv "$cnew2" "$cdst" 2>/dev/null || { rm -f "$cflat" "$ctmp" "$cnew" "$cnew2"; return 1; }
  rm -f "$cflat" "$ctmp" "$cnew"
  chmod 0644 "$cdst" 2>/dev/null
  chown 0:0 "$cdst" 2>/dev/null
  cdir=${cdst%/*}
  while [ "$cdir" != "$MODDIR" ] && [ -n "$cdir" ] && [ "$cdir" != "/" ]; do
    chmod 0755 "$cdir" 2>/dev/null
    cdir=${cdir%/*}
  done
  # Keep the SELinux label of the source file so the Camera can read it.
  cctx=$(ls -Z "$csrc" 2>/dev/null | sed -n 's/^\([^ ]*\) .*/\1/p' | head -n 1)
  case "$cctx" in
    u:object_r:*) chcon "$cctx" "$cdst" 2>/dev/null ;;
  esac
  CAM_WROTE=1
  return 0
}

# ---------- apply one tweak ----------

apply_smart() {
  id=$1
  want=$2
  v=$(onoff "$want")

  case "$id" in
    power)
      settings put global low_power "$v" || return 1
      ;;
    adaptive)
      settings put global adaptive_battery_management_enabled "$v" || return 1
      ;;
    sleep)
      settings put global app_standby_enabled "$v" || return 1
      if [ "$want" = "on" ]; then
        # Android 13 auto-restriction: unused apps lose permissions and cache.
        settings put global app_auto_restriction_enabled 1 >/dev/null 2>&1
      else
        settings delete global app_auto_restriction_enabled >/dev/null 2>&1
      fi
      ;;
    dark)
      if [ "$want" = "on" ]; then
        cmd uimode night yes >/dev/null 2>&1 || return 1
      else
        cmd uimode night no >/dev/null 2>&1 || return 1
      fi
      ;;
    bright)
      settings put system screen_brightness_mode "$v" || return 1
      ;;
    anim)
      val=1.0
      [ "$want" = "on" ] && val=0.5
      for k in window_animation_scale transition_animation_scale animator_duration_scale; do
        settings put global "$k" "$val" || return 1
      done
      # Reduce animations and No animations change the same keys. Keep one on.
      [ "$want" = "on" ] && set_state noanim off
      ;;
    noanim)
      val=1.0
      [ "$want" = "on" ] && val=0.0
      for k in window_animation_scale transition_animation_scale animator_duration_scale; do
        settings put global "$k" "$val" || return 1
      done
      [ "$want" = "on" ] && set_state anim off
      ;;
    hz60)
      if [ "$want" = "on" ]; then
        settings put system peak_refresh_rate 60.0 || return 1
        settings put system min_refresh_rate 60.0 || return 1
        # 60 Hz and 90 Hz change the same keys. Keep one on.
        set_state hz90 off
      else
        settings delete system peak_refresh_rate >/dev/null 2>&1
        settings delete system min_refresh_rate >/dev/null 2>&1
      fi
      ;;
    hz90)
      if [ "$want" = "on" ]; then
        settings put system peak_refresh_rate 90.0 || return 1
        settings put system min_refresh_rate 90.0 || return 1
        set_state hz60 off
      else
        settings delete system peak_refresh_rate >/dev/null 2>&1
        settings delete system min_refresh_rate >/dev/null 2>&1
      fi
      ;;
    res)
      if [ "$want" = "on" ]; then
        info=$(wm size 2>/dev/null)
        w=$(echo "$info" | sed -n 's/.*Physical size: \([0-9]*\)x\([0-9]*\).*/\1/p')
        h=$(echo "$info" | sed -n 's/.*Physical size: \([0-9]*\)x\([0-9]*\).*/\2/p')
        d=$(wm density 2>/dev/null | sed -n 's/.*Physical density: \([0-9]*\).*/\1/p')
        [ -n "$w" ] && [ -n "$h" ] || return 1
        nw=$((w * 3 / 4 / 2 * 2))
        nh=$((h * 3 / 4 / 2 * 2))
        wm size "${nw}x${nh}" >/dev/null 2>&1 || return 1
        if [ -n "$d" ]; then
          nd=$((d * 3 / 4))
          wm density "$nd" >/dev/null 2>&1
        fi
      else
        wm size reset >/dev/null 2>&1
        wm density reset >/dev/null 2>&1
      fi
      ;;
    debloat)
      if [ "$want" = "on" ]; then
        for p in $BLOAT; do
          if pm list packages 2>/dev/null | grep -q "package:$p"; then
            pm uninstall -k --user 0 "$p" >/dev/null 2>&1
          fi
        done
      else
        for p in $BLOAT; do
          cmd package install-existing --user 0 "$p" >/dev/null 2>&1
        done
      fi
      ;;
    dexopt)
      if [ "$want" = "on" ]; then
        # One-shot job. It runs in the background and needs no revert.
        nohup sh -c 'cmd package bg-dexopt-job' >/dev/null 2>&1 &
      fi
      ;;
    lowram)
      if [ "$want" = "on" ]; then
        resetprop ro.config.low_ram true || return 1
      else
        resetprop ro.config.low_ram false || return 1
      fi
      ;;
    scan)
      if [ "$want" = "on" ]; then
        settings put global wifi_scan_always_enabled 0 || return 1
        settings put global ble_scan_always_enabled 0 || return 1
      else
        settings put global wifi_scan_always_enabled 1 || return 1
        settings put global ble_scan_always_enabled 1 || return 1
      fi
      ;;
    writeback)
      if [ "$want" = "on" ]; then
        echo 6000 > /proc/sys/vm/dirty_writeback_centisecs 2>/dev/null || return 1
      else
        echo 500 > /proc/sys/vm/dirty_writeback_centisecs 2>/dev/null || return 1
      fi
      ;;
    governor)
      if [ "$want" = "on" ]; then
        # Save the current governors once, so we can restore them exactly.
        if [ ! -f "$DATA/governor.orig" ]; then
          : > "$DATA/governor.orig"
          for f in /sys/devices/system/cpu/cpufreq/policy*/scaling_governor; do
            [ -f "$f" ] || continue
            echo "$(basename "$(dirname "$f")")=$(cat "$f")" >> "$DATA/governor.orig"
          done
        fi
        first=$(ls /sys/devices/system/cpu/cpufreq/policy0/scaling_available_governors 2>/dev/null)
        if [ -n "$first" ] && ! grep -qw conservative "$first"; then
          return 1
        fi
        wrote=0
        for f in /sys/devices/system/cpu/cpufreq/policy*/scaling_governor; do
          [ -f "$f" ] || continue
          echo conservative > "$f" 2>/dev/null && wrote=1
        done
        [ "$wrote" = 1 ] || return 1
      else
        if [ -f "$DATA/governor.orig" ]; then
          while IFS='=' read -r pol gov; do
            [ -n "$pol" ] && [ -n "$gov" ] || continue
            echo "$gov" > "/sys/devices/system/cpu/cpufreq/$pol/scaling_governor" 2>/dev/null
          done < "$DATA/governor.orig"
          rm -f "$DATA/governor.orig"
        fi
      fi
      ;;
    prime)
      core=${BLD_PRIME_CORE:-7}
      f="/sys/devices/system/cpu/cpu$core/online"
      [ -f "$f" ] || return 1
      if [ "$want" = "on" ]; then
        echo 0 > "$f" 2>/dev/null || return 1
      else
        echo 1 > "$f" 2>/dev/null || return 1
      fi
      ;;
    dqa)
      if [ "$want" = "on" ]; then
        pm disable-user --user 0 "$DQA" >/dev/null 2>&1 || return 1
      else
        pm enable --user 0 "$DQA" >/dev/null 2>&1 || return 1
      fi
      ;;
    cpucap)
      if [ "$want" = "on" ]; then
        # Save the current maximum frequency of each CPU cluster once.
        if [ ! -f "$DATA/cpucap.orig" ]; then
          : > "$DATA/cpucap.orig"
          for f in /sys/devices/system/cpu/cpufreq/policy*/scaling_max_freq; do
            [ -f "$f" ] || continue
            echo "$(basename "$(dirname "$f")")=$(cat "$f")" >> "$DATA/cpucap.orig"
          done
        fi
        [ -s "$DATA/cpucap.orig" ] || return 1
        wrote=0
        while IFS='=' read -r pol max; do
          [ -n "$pol" ] && [ -n "$max" ] || continue
          f="/sys/devices/system/cpu/cpufreq/$pol/scaling_max_freq"
          [ -f "$f" ] || continue
          echo $((max * 80 / 100)) > "$f" 2>/dev/null && wrote=1
        done < "$DATA/cpucap.orig"
        [ "$wrote" = 1 ] || return 1
      else
        if [ -f "$DATA/cpucap.orig" ]; then
          while IFS='=' read -r pol max; do
            [ -n "$pol" ] && [ -n "$max" ] || continue
            echo "$max" > "/sys/devices/system/cpu/cpufreq/$pol/scaling_max_freq" 2>/dev/null
          done < "$DATA/cpucap.orig"
          rm -f "$DATA/cpucap.orig"
        fi
      fi
      ;;
    gpu)
      f=/sys/class/kgsl/kgsl-3d0/devfreq/governor
      [ -f "$f" ] || return 1
      if [ "$want" = "on" ]; then
        [ -f "$DATA/gpu.orig" ] || cat "$f" > "$DATA/gpu.orig" 2>/dev/null
        echo performance > "$f" 2>/dev/null || return 1
      else
        if [ -f "$DATA/gpu.orig" ]; then
          echo "$(cat "$DATA/gpu.orig")" > "$f" 2>/dev/null
          rm -f "$DATA/gpu.orig"
        fi
      fi
      ;;
    swappiness)
      f=/proc/sys/vm/swappiness
      [ -f "$f" ] || return 1
      if [ "$want" = "on" ]; then
        [ -f "$DATA/swappiness.orig" ] || cat "$f" > "$DATA/swappiness.orig" 2>/dev/null
        echo 10 > "$f" 2>/dev/null || return 1
      else
        if [ -f "$DATA/swappiness.orig" ]; then
          echo "$(cat "$DATA/swappiness.orig")" > "$f" 2>/dev/null
          rm -f "$DATA/swappiness.orig"
        else
          echo 100 > "$f" 2>/dev/null || return 1
        fi
      fi
      ;;
    readahead)
      wrote=0
      for f in /sys/block/*/queue/read_ahead_kb; do
        [ -f "$f" ] || continue
        case "$f" in *loop*|*ram*|*zram*) continue ;; esac
        if [ "$want" = "on" ]; then
          echo 512 > "$f" 2>/dev/null && wrote=1
        else
          echo 128 > "$f" 2>/dev/null && wrote=1
        fi
      done
      [ "$wrote" = 1 ] || return 1
      ;;
    compile)
      if [ "$want" = "on" ]; then
        # One-shot job. It runs in the background and needs no revert.
        nohup sh -c 'cmd package compile -m speed -a' >/dev/null 2>&1 &
      fi
      ;;
    cam60)
      # Patch every camera-feature XML found on the phone. Some builds read the
      # copy in /system/cameradata, others read the one in /vendor or /product.
      if [ "$want" = "on" ]; then
        [ -n "$MODDIR" ] && [ -d "$MODDIR" ] || { FAIL_MSG="cam60: module folder not found"; return 1; }
        files=$(cam_candidates | sort -u)
        [ -n "$files" ] || { FAIL_MSG="cam60: camera-feature.xml not found"; return 1; }
        CAM_WROTE=0
        : > "$DATA/cam60.paths"
        for c in $files; do
          rel=${c#/}
          bdst="$MODDIR$c"
          sdst="$CAMSTOCK/$rel"
          mkdir -p "${sdst%/*}" 2>/dev/null
          if [ ! -f "$sdst" ]; then
            # Save the real file once. If /system already shows our overlay
            # and there is no backup (upgrade from v1.0.8), rebuild from it.
            if [ -f "$bdst" ] && cmp -s "$c" "$bdst" 2>/dev/null; then
              :
            else
              cp "$c" "$sdst" 2>/dev/null || { FAIL_MSG="cam60: cannot save $c"; return 1; }
            fi
          fi
          if [ -f "$sdst" ]; then
            base="$sdst"
          elif [ -f "$bdst" ]; then
            base="$bdst"
          else
            base="$c"
          fi
          cam60_patch_one "$base" "$bdst" || { FAIL_MSG="cam60: cannot patch $c"; return 1; }
          echo "$c" >> "$DATA/cam60.paths"
        done
        if [ "$CAM_WROTE" = 1 ]; then
          log "cam60 patched camera-feature.xml into $MODDIR"
          # Clear Camera data so the app reads the new video list after reboot.
          am force-stop com.sec.android.app.camera >/dev/null 2>&1
          pm clear com.sec.android.app.camera >/dev/null 2>&1
        fi
      else
        if [ -f "$DATA/cam60.paths" ]; then
          while IFS= read -r c; do
            [ -n "$c" ] && rm -f "$MODDIR$c" 2>/dev/null
          done < "$DATA/cam60.paths"
        fi
        for c in $CAM_PATHS; do
          rm -f "$MODDIR$c" 2>/dev/null
        done
        rm -f "$DATA/cam60.paths" 2>/dev/null
        rm -rf "$CAMSTOCK" 2>/dev/null
        rmdir "$MODDIR/system/cameradata" "$MODDIR/system/etc/cameradata" "$MODDIR/system/etc" "$MODDIR/vendor/etc/cameradata" "$MODDIR/vendor/etc" "$MODDIR/vendor/cameradata" "$MODDIR/product/etc/cameradata" "$MODDIR/product/etc" "$MODDIR/product/cameradata" "$MODDIR/odm/etc" "$MODDIR/system_ext/etc" "$MODDIR/system_ext/cameradata" "$MODDIR/system_ext" "$MODDIR/system" "$MODDIR/vendor" "$MODDIR/product" "$MODDIR/odm" 2>/dev/null
        am force-stop com.sec.android.app.camera >/dev/null 2>&1
        pm clear com.sec.android.app.camera >/dev/null 2>&1
      fi
      ;;
    ffspeed|ffsmooth|ffbattery)
      # Combine every floating feature tweak that is on into one overlay file.
      FF_TAGS=""
      for fid in ffspeed ffsmooth ffbattery; do
        fstate=$(get_state "$fid")
        [ "$fid" = "$id" ] && fstate=$want
        [ "$fstate" = "on" ] || continue
        FF_TAGS="$FF_TAGS $(ff_tags_for "$fid")"
      done
      if [ -n "$FF_TAGS" ]; then
        [ -n "$MODDIR" ] && [ -d "$MODDIR" ] || { FAIL_MSG="$id: module folder not found"; return 1; }
        found=0
        for src in $FF_FILES; do
          [ -f "$src" ] || continue
          found=1
          dst="$MODDIR$src"
          ff_patch_one "$src" "$dst" "$FF_TAGS" || { FAIL_MSG="$id: cannot write overlay for $src"; return 1; }
        done
        [ "$found" = 1 ] || { FAIL_MSG="$id: floating_feature.xml not found"; return 1; }
        log "$id patched floating_feature.xml"
      else
        for rel in $FF_RELS; do
          rm -f "$MODDIR/$rel" 2>/dev/null
        done
        rmdir "$MODDIR/system/etc" "$MODDIR/vendor/etc" "$MODDIR/product/etc" "$MODDIR/system_ext/etc" "$MODDIR/odm/etc" "$MODDIR/system_ext" "$MODDIR/system" "$MODDIR/vendor" "$MODDIR/product" "$MODDIR/odm" 2>/dev/null
      fi
      ;;
    a23big)
      # Boost the fastest CPU cluster (the 4 big cores). On the A23 4G this is
      # the Cortex-A73 cluster at 2.4 GHz (Snapdragon 680).
      best=""
      bestmax=0
      for f in /sys/devices/system/cpu/cpufreq/policy*/cpuinfo_max_freq; do
        [ -f "$f" ] || continue
        v=$(cat "$f" 2>/dev/null)
        [ -n "$v" ] || continue
        [ "$v" -gt "$bestmax" ] 2>/dev/null || continue
        bestmax=$v
        best=${f%/cpuinfo_max_freq}
      done
      [ -n "$best" ] || return 1
      gf="$best/scaling_governor"
      [ -f "$gf" ] || return 1
      if [ "$want" = "on" ]; then
        avail=$(cat "$best/scaling_available_governors" 2>/dev/null)
        case " $avail " in *" performance "*) ;; *) return 1 ;; esac
        [ -f "$DATA/a23big.orig" ] || echo "$(basename "$best")=$(cat "$gf" 2>/dev/null)" > "$DATA/a23big.orig"
        echo performance > "$gf" 2>/dev/null || return 1
      else
        if [ -f "$DATA/a23big.orig" ]; then
          IFS='=' read -r pol gov < "$DATA/a23big.orig"
          [ -n "$pol" ] && [ -n "$gov" ] && echo "$gov" > "/sys/devices/system/cpu/cpufreq/$pol/scaling_governor" 2>/dev/null
          rm -f "$DATA/a23big.orig"
        fi
      fi
      ;;
    iosched)
      # Set the internal storage I/O scheduler to deadline (first choice).
      if [ "$want" = "on" ]; then
        if [ ! -f "$DATA/iosched.orig" ]; then
          : > "$DATA/iosched.orig"
          for f in /sys/block/*/queue/scheduler; do
            [ -f "$f" ] || continue
            dev=$(basename "$(dirname "$(dirname "$f")")")
            case "$dev" in loop*|ram*|zram*) continue ;; esac
            cur=$(sed -n 's/.*\[\([^]]*\)\].*/\1/p' "$f" 2>/dev/null)
            echo "$dev=$cur" >> "$DATA/iosched.orig"
          done
        fi
        [ -s "$DATA/iosched.orig" ] || return 1
        wrote=0
        while IFS='=' read -r dev cur; do
          [ -n "$dev" ] || continue
          f="/sys/block/$dev/queue/scheduler"
          [ -f "$f" ] || continue
          avail=$(tr -d '[]' < "$f" 2>/dev/null)
          pick=""
          for s in deadline mq-deadline none; do
            case " $avail " in *" $s "*) pick="$s"; break ;; esac
          done
          [ -n "$pick" ] || continue
          echo "$pick" > "$f" 2>/dev/null && wrote=1
        done < "$DATA/iosched.orig"
        [ "$wrote" = 1 ] || return 1
      else
        if [ -f "$DATA/iosched.orig" ]; then
          while IFS='=' read -r dev cur; do
            [ -n "$dev" ] && [ -n "$cur" ] || continue
            echo "$cur" > "/sys/block/$dev/queue/scheduler" 2>/dev/null
          done < "$DATA/iosched.orig"
          rm -f "$DATA/iosched.orig"
        fi
      fi
      ;;
    cache)
      # Keep more files in RAM cache (vm.vfs_cache_pressure).
      f=/proc/sys/vm/vfs_cache_pressure
      [ -f "$f" ] || return 1
      if [ "$want" = "on" ]; then
        [ -f "$DATA/cache.orig" ] || cat "$f" > "$DATA/cache.orig" 2>/dev/null
        echo 50 > "$f" 2>/dev/null || return 1
      else
        if [ -f "$DATA/cache.orig" ]; then
          echo "$(cat "$DATA/cache.orig")" > "$f" 2>/dev/null
          rm -f "$DATA/cache.orig"
        else
          echo 100 > "$f" 2>/dev/null || return 1
        fi
      fi
      ;;
    tcp)
      # Use a faster network congestion control if the kernel has one.
      f=/proc/sys/net/ipv4/tcp_congestion_control
      a=/proc/sys/net/ipv4/tcp_available_congestion_control
      [ -f "$f" ] || return 1
      if [ "$want" = "on" ]; then
        avail=$(cat "$a" 2>/dev/null)
        pick=""
        for c in bbr westwood cubic; do
          case " $avail " in *" $c "*) pick="$c"; break ;; esac
        done
        [ -n "$pick" ] || return 1
        [ "$pick" = "$(cat "$f" 2>/dev/null)" ] && return 1
        [ -f "$DATA/tcp.orig" ] || cat "$f" > "$DATA/tcp.orig" 2>/dev/null
        echo "$pick" > "$f" 2>/dev/null || return 1
      else
        if [ -f "$DATA/tcp.orig" ]; then
          echo "$(cat "$DATA/tcp.orig")" > "$f" 2>/dev/null
          rm -f "$DATA/tcp.orig"
        fi
      fi
      ;;
    doze)
      # Short Doze timers: the phone goes into deep sleep about 1 minute after
      # the screen is off. Save the old value once and put it back on off.
      DOZE="inactive_to=30000,sensing_to=0,locating_to=0,location_accuracy=20.0,motion_inactive_to=0,idle_after_inactive_to=60000,idle_pending_to=60000,max_idle_pending_to=120000,idle_pending_factor=2.0,idle_to=900000,max_idle_to=21600000,idle_factor=2.0,min_time_to_alarm=600000,light_after_inactive_to=30000,light_idle_to=300000,light_idle_factor=2.0,light_max_idle_to=900000,light_idle_maintenance_min_budget=30000,light_idle_maintenance_max_budget=60000,min_light_maintenance_time=5000,min_deep_maintenance_time=30000"
      if [ "$want" = "on" ]; then
        if [ ! -f "$DATA/doze.orig" ]; then
          cur=$(settings get global device_idle_constants 2>/dev/null)
          case "$cur" in ''|null) cur=null ;; esac
          echo "$cur" > "$DATA/doze.orig"
        fi
        settings put global device_idle_constants "$DOZE" || return 1
      else
        if [ -f "$DATA/doze.orig" ]; then
          cur=$(cat "$DATA/doze.orig" 2>/dev/null)
          if [ -z "$cur" ] || [ "$cur" = "null" ]; then
            settings delete global device_idle_constants >/dev/null 2>&1
          else
            settings put global device_idle_constants "$cur" || return 1
          fi
          rm -f "$DATA/doze.orig"
        else
          settings delete global device_idle_constants >/dev/null 2>&1
        fi
      fi
      ;;
    screenoff)
      if [ "$want" = "on" ]; then
        if [ ! -f "$DATA/screenoff.orig" ]; then
          cur=$(settings get system screen_off_timeout 2>/dev/null)
          case "$cur" in ''|null) cur=30000 ;; esac
          echo "$cur" > "$DATA/screenoff.orig"
        fi
        settings put system screen_off_timeout 15000 || return 1
      else
        cur=30000
        [ -f "$DATA/screenoff.orig" ] && cur=$(cat "$DATA/screenoff.orig" 2>/dev/null)
        case "$cur" in ''|null) cur=30000 ;; esac
        settings put system screen_off_timeout "$cur" || return 1
        rm -f "$DATA/screenoff.orig"
      fi
      ;;
    freezer)
      if [ "$want" = "on" ]; then
        settings put global cached_apps_freezer enabled || return 1
      else
        settings put global cached_apps_freezer device_default || return 1
      fi
      ;;
    gmsbg)
      # Google Play Services is the biggest background drain on most phones.
      # Remove its permission to run in the background. The switch off restores it.
      pm list packages 2>/dev/null | grep -q 'package:com.google.android.gms' || return 1
      if [ "$want" = "on" ]; then
        cmd appops set com.google.android.gms RUN_ANY_IN_BACKGROUND ignore >/dev/null 2>&1 || return 1
        cmd appops set com.google.android.gms RUN_IN_BACKGROUND ignore >/dev/null 2>&1
      else
        cmd appops set com.google.android.gms RUN_ANY_IN_BACKGROUND allow >/dev/null 2>&1 || return 1
        cmd appops set com.google.android.gms RUN_IN_BACKGROUND allow >/dev/null 2>&1
      fi
      ;;
    dataon)
      if [ "$want" = "on" ]; then
        settings put global mobile_data_always_on 0 || return 1
      else
        settings put global mobile_data_always_on 1 || return 1
      fi
      ;;
    battprotect)
      # One UI 5.1 "Protect battery": stop charging at 85%. This protects
      # battery health over years; it does not add runtime per charge.
      if [ "$want" = "on" ]; then
        set_saved "$DATA/battprotect.orig" global protect_battery 1 || return 1
      else
        restore_saved "$DATA/battprotect.orig" || return 1
      fi
      ;;
    nospeed)
      # Turn off Samsung enhanced processing and extra CPU boost.
      if [ "$want" = "on" ]; then
        set_saved "$DATA/nospeed.orig" global enhanced_processing 0 || return 1
        set_saved "$DATA/nospeed.orig" global sem_enhanced_cpu_responsiveness 0 || return 1
      else
        restore_saved "$DATA/nospeed.orig" || return 1
      fi
      ;;
    wifisave)
      # Wi-Fi power save, no wake-up scan and no nearby device scanning.
      if [ "$want" = "on" ]; then
        set_saved "$DATA/wifisave.orig" global wifi_power_save 1 || return 1
        set_saved "$DATA/wifisave.orig" global wifi_wakeup_enabled 0 || return 1
        set_saved "$DATA/wifisave.orig" system nearby_scanning_enabled 0 || return 1
        set_saved "$DATA/wifisave.orig" system nearby_scanning_permission_allowed 0 || return 1
      else
        restore_saved "$DATA/wifisave.orig" || return 1
      fi
      ;;
    gmsdoze)
      # Universal GMS Doze: take Google Play Services and the Play Store out of
      # the battery-optimization whitelist, so Doze can sleep them.
      apps=$(pm list packages 2>/dev/null)
      gmsok=0
      vok=0
      echo "$apps" | grep -q 'package:com.google.android.gms' && gmsok=1
      echo "$apps" | grep -q 'package:com.android.vending' && vok=1
      [ "$gmsok" = 1 ] || [ "$vok" = 1 ] || return 1
      if [ "$want" = "on" ]; then
        if [ "$gmsok" = 1 ]; then
          cmd deviceidle whitelist -com.google.android.gms >/dev/null 2>&1 || return 1
        fi
        if [ "$vok" = 1 ]; then
          cmd deviceidle whitelist -com.android.vending >/dev/null 2>&1 || return 1
          am set-standby-bucket com.android.vending restricted >/dev/null 2>&1 || return 1
          cmd appops set com.android.vending RUN_ANY_IN_BACKGROUND ignore >/dev/null 2>&1
        fi
      else
        if [ "$gmsok" = 1 ]; then
          cmd deviceidle whitelist +com.google.android.gms >/dev/null 2>&1 || return 1
        fi
        if [ "$vok" = 1 ]; then
          cmd deviceidle whitelist +com.android.vending >/dev/null 2>&1
          am set-standby-bucket com.android.vending working_set >/dev/null 2>&1
          cmd appops set com.android.vending RUN_ANY_IN_BACKGROUND allow >/dev/null 2>&1
        fi
      fi
      ;;
    deepsleep)
      # Put heavy social, video and shopping apps into the restricted bucket.
      # They can still be used, but they cannot run in the background.
      HEAVY="com.facebook.katana com.facebook.lite com.instagram.android com.zhiliaoapp.musically com.ss.android.ugc.trill com.snapchat.android com.twitter.android com.google.android.youtube com.google.android.apps.photos com.android.chrome com.amazon.mShop.android.shopping com.alibaba.aliexpresshd com.ebay.mobile com.reddit.frontpage com.pinterest com.linkedin.android com.netflix.mediaclient"
      if [ "$want" = "on" ]; then
        apps=$(pm list packages 2>/dev/null)
        : > "$DATA/deepsleep.pkgs"
        for p in $HEAVY; do
          echo "$apps" | grep -q "package:$p" || continue
          am set-standby-bucket "$p" restricted >/dev/null 2>&1 || continue
          cmd appops set "$p" RUN_ANY_IN_BACKGROUND ignore >/dev/null 2>&1
          echo "$p" >> "$DATA/deepsleep.pkgs"
        done
        [ -s "$DATA/deepsleep.pkgs" ] || { FAIL_MSG="deepsleep: none of the listed apps are installed"; return 1; }
      else
        if [ -f "$DATA/deepsleep.pkgs" ]; then
          while IFS= read -r p; do
            [ -n "$p" ] || continue
            am set-standby-bucket "$p" working_set >/dev/null 2>&1
            cmd appops set "$p" RUN_ANY_IN_BACKGROUND allow >/dev/null 2>&1
          done < "$DATA/deepsleep.pkgs"
          rm -f "$DATA/deepsleep.pkgs"
        fi
      fi
      ;;
    datasaver)
      # Android Data Saver: block background data on metered networks.
      if [ "$want" = "on" ]; then
        cmd netpolicy set restrict-background true >/dev/null 2>&1 || return 1
      else
        cmd netpolicy set restrict-background false >/dev/null 2>&1 || return 1
      fi
      ;;
    trim)
      if [ "$want" = "on" ]; then
        # One-shot job. It runs in the background and needs no revert.
        nohup sh -c 'sm fstrim' >/dev/null 2>&1 &
      fi
      ;;
    lmk)
      # Low Memory Killer daemon (lmkd): free the heaviest task first and kill
      # a bit sooner when memory pressure is high. Android reads ro.lmk.* at
      # start, so we save the old values and ask lmkd to reload them.
      command -v resetprop >/dev/null 2>&1 || { FAIL_MSG="lmk: resetprop not found"; return 1; }
      f="$DATA/lmk.orig"
      if [ "$want" = "on" ]; then
        [ -f "$f" ] || : > "$f"
        for k in kill_heaviest_task psi_partial_stall_ms psi_complete_stall_ms kill_timeout_ms; do
          if ! grep -q "^$k=" "$f" 2>/dev/null; then
            cur=$(getprop "ro.lmk.$k" 2>/dev/null)
            echo "$k=$cur" >> "$f"
          fi
        done
        resetprop ro.lmk.kill_heaviest_task true >/dev/null 2>&1 || { FAIL_MSG="lmk: cannot set kill_heaviest_task"; return 1; }
        resetprop ro.lmk.psi_partial_stall_ms 120 >/dev/null 2>&1
        resetprop ro.lmk.psi_complete_stall_ms 500 >/dev/null 2>&1
        resetprop ro.lmk.kill_timeout_ms 150 >/dev/null 2>&1
      else
        if [ -f "$f" ]; then
          while IFS='=' read -r k v; do
            [ -n "$k" ] || continue
            if [ -n "$v" ]; then
              resetprop "ro.lmk.$k" "$v" >/dev/null 2>&1
            else
              resetprop --delete "ro.lmk.$k" >/dev/null 2>&1
            fi
          done < "$f"
          rm -f "$f"
        fi
      fi
      # Ask lmkd to reload its properties. Never stop lmkd: the phone would
      # have no memory killer while it restarts.
      setprop lmkd.reinit 1 >/dev/null 2>&1
      ;;
    netbuff)
      # Bigger TCP buffers for faster downloads on mobile data and Wi-Fi.
      sf="$DATA/netbuff.orig"
      if [ "$want" = "on" ]; then
        [ -f "$sf" ] || : > "$sf"
        wrote=0
        for kv in "/proc/sys/net/ipv4/tcp_rmem|4096 131072 6291456" "/proc/sys/net/ipv4/tcp_wmem|4096 16384 4194304" "/proc/sys/net/core/rmem_max|6291456" "/proc/sys/net/core/wmem_max|4194304"; do
          f=${kv%%|*}
          val=${kv#*|}
          [ -f "$f" ] || continue
          if ! grep -q "^$f=" "$sf" 2>/dev/null; then
            echo "$f=$(cat "$f" 2>/dev/null)" >> "$sf"
          fi
          echo "$val" > "$f" 2>/dev/null && wrote=1
        done
        [ "$wrote" = 1 ] || { rm -f "$sf"; FAIL_MSG="netbuff: TCP buffer files not found"; return 1; }
      else
        if [ -f "$sf" ]; then
          while IFS= read -r line; do
            [ -n "$line" ] || continue
            f=${line%%=*}
            val=${line#*=}
            [ -n "$f" ] && [ -n "$val" ] || continue
            echo "$val" > "$f" 2>/dev/null
          done < "$sf"
          rm -f "$sf"
        fi
      fi
      ;;
    cachetrim)
      # One-shot: free app caches now. Apps rebuild them when needed.
      if [ "$want" = "on" ]; then
        pm trim-caches 999999999999 >/dev/null 2>&1 || { FAIL_MSG="cachetrim: pm trim-caches failed"; return 1; }
      fi
      ;;
    *)
      return 2
      ;;
  esac
  return 0
}

# ---------- commands ----------

case "$1" in
  on|off)
    id=$2
    want=$1
    if [ -z "$id" ]; then
      echo "ERR missing tweak id"
      exit 1
    fi
    FAIL_MSG=""
    apply_smart "$id" "$want"
    rc=$?
    if [ $rc -eq 0 ]; then
      set_state "$id" "$want"
      log "$want $id OK"
      echo "OK $want $id"
    elif [ $rc -eq 2 ]; then
      echo "ERR unknown tweak $id"
      exit 1
    else
      log "$want $id FAILED ${FAIL_MSG}"
      echo "ERR ${FAIL_MSG:-$id failed on this phone}"
      exit 1
    fi
    ;;
  list)
    # The OK line goes last: the sync root bridge keeps only the last line.
    for id in $ALL_IDS; do
      echo "$id=$(get_state "$id")"
    done
    echo "OK list"
    ;;
  reset)
    for id in $ALL_IDS; do
      want=off
      case " $DEFAULT_ON " in *" $id "*) want=on ;; esac
      apply_smart "$id" "$want" || log "reset $id $want FAILED"
      set_state "$id" "$want"
    done
    log "reset done"
    echo "OK reset"
    ;;
  apply-all)
    for id in $ALL_IDS; do
      if [ "$(get_state "$id")" = "on" ]; then
        apply_smart "$id" on || log "boot apply $id FAILED"
      fi
    done
    log "apply-all done"
    echo "OK apply-all"
    ;;
  revert-all)
    for id in $ALL_IDS; do
      if [ "$(get_state "$id")" = "on" ]; then
        apply_smart "$id" off || log "revert $id FAILED"
      fi
    done
    echo "OK revert-all"
    ;;
  camdiag)
    echo "model=$(getprop ro.product.model 2>/dev/null)"
    echo "android=$(getprop ro.build.version.release 2>/dev/null) oneui=$(getprop ro.build.version.oneui 2>/dev/null)"
    mgr=""
    [ -d /data/adb/magisk ] && mgr="$mgr magisk"
    [ -d /data/adb/ksu ] && mgr="$mgr kernelsu"
    [ -d /data/adb/ap ] && mgr="$mgr apatch"
    [ -n "$mgr" ] || mgr=" unknown"
    echo "root_manager=$mgr"
    echo "cam60_state=$(get_state cam60)"
    echo "module_dir=$MODDIR"
    files=$(cam_candidates | sort -u)
    if [ -z "$files" ]; then
      echo "camera_files=NONE"
    else
      for c in $files; do
        rel=${c#/}
        bdst="$MODDIR$c"
        sdst="$CAMSTOCK/$rel"
        ov=no; [ -f "$bdst" ] && ov=yes
        st=no; [ -f "$sdst" ] && st=yes
        s60=no; [ -f "$sdst" ] && grep -q "name=\"$CKEY\"" "$sdst" 2>/dev/null && s60=yes
        a60=no; [ -f "$bdst" ] && grep -q "name=\"$CKEY\"" "$bdst" 2>/dev/null && a60=yes
        v60=no; grep -q "name=\"$CKEY\"" "$c" 2>/dev/null && v60=yes
        if [ "$a60" = yes ] && [ "$v60" = yes ]; then mnt=mounted; else mnt=not_mounted; fi
        echo "file=$c overlay=$ov stock_backup=$st stock_60fps=$s60 overlay_60fps=$a60 system_60fps=$v60 mount=$mnt"
        echo "  now=$(grep "name=\"$CKEY\"" "$c" 2>/dev/null | head -n 1)"
        [ -f "$sdst" ] && echo "  stock=$(grep 'name="BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_1920X1080"' "$sdst" 2>/dev/null | head -n 1)"
      done
    fi
    echo "OK camdiag"
    ;;
  status)
    for id in $ALL_IDS; do
      echo "$id=$(get_state "$id")"
    done
    echo "battery=$(dumpsys battery 2>/dev/null | grep -E 'level|status' | tr '\n' ' ')"
    echo "OK status"
    ;;
  *)
    echo "ERR usage: tweaks.sh on|off <id> | list | reset | apply-all | revert-all | status"
    exit 1
    ;;
esac
