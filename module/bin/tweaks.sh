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

ALL_IDS="power adaptive sleep dark bright anim hz60 res debloat dexopt lowram scan writeback governor prime dqa cpucap noanim gpu swappiness readahead compile cam60 a23big hz90 iosched cache tcp ffspeed ffsmooth ffbattery doze screenoff freezer gmsbg dataon trim"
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
      echo "SEC_FLOATING_FEATURE_COMMON_SUPPORT_ULTRA_POWER_SAVING=TRUE SEC_FLOATING_FEATURE_COMMON_SUPPORT_SAMSUNG_MARKETING_INFO=FALSE SEC_FLOATING_FEATURE_COMMON_SUPPORT_SMART_SWITCH=FALSE SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_PARTIAL_BLUR=FALSE SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_CAPTURED_BLUR=FALSE"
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

# ---------- camera-feature.xml helper ----------
# Patch one camera-feature.xml copy into the module overlay folder.
# Sets CAM_WROTE=1 when it wrote a new file. Returns 0 on success.
cam60_patch_one() {
  csrc=$1
  cdst=$2
  CKEY="BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_1920X1080_60FPS"
  CPRO="SUPPORT_PRO_VIDEO_WIDE_LENS_60FPS"
  if [ -f "$cdst" ] && grep "name=\"$CKEY\"" "$cdst" 2>/dev/null | grep -q 'value="true"' \
    && grep "name=\"$CKEY\"" "$cdst" 2>/dev/null | grep -q 'pro_video' \
    && grep "name=\"$CPRO\"" "$cdst" 2>/dev/null | grep -q 'value="true"'; then
    return 0
  fi
  grep -q '</resources>' "$csrc" 2>/dev/null || return 1
  mkdir -p "${cdst%/*}" 2>/dev/null || return 1
  ctmp="$cdst.tmp"
  ctmp2="$cdst.tmp2"
  grep -v '</resources>' "$csrc" > "$ctmp" 2>/dev/null || { rm -f "$ctmp"; return 1; }

  # Reuse an existing 60 fps line, or copy the 1080p / 720p video line.
  line=$(grep "name=\"$CKEY\"" "$ctmp" | head -n 1)
  if [ -n "$line" ]; then
    grep -v "name=\"$CKEY\"" "$ctmp" > "$ctmp2" 2>/dev/null
    mv "$ctmp2" "$ctmp"
  else
    line=$(grep 'name="BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_1920X1080"' "$ctmp" | head -n 1)
    [ -n "$line" ] || line=$(grep 'name="BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_1920X1080_30FPS"' "$ctmp" | head -n 1)
    [ -n "$line" ] || line=$(grep 'name="BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_1280X720"' "$ctmp" | head -n 1)
    [ -n "$line" ] || line=$(grep 'name="BACK_CAMCORDER_RESOLUTION_FEATURE_MAP_' "$ctmp" | head -n 1)
    [ -n "$line" ] || { rm -f "$ctmp"; return 1; }
    line=$(echo "$line" | sed "s/name=\"[^\"]*\"/name=\"$CKEY\"/")
  fi
  case "$line" in
    *'value="'*) line=$(echo "$line" | sed 's/value="[^"]*"/value="true"/') ;;
    *'/>'*) line=$(echo "$line" | sed 's# */># value="true"/>#') ;;
  esac
  # Add Pro video mode. A 60 fps line without Pro video stays hidden.
  case "$line" in
    *supported-mode=*)
      echo "$line" | grep -q 'supported-mode="[^"]*pro_video' || line=$(echo "$line" | sed 's/supported-mode="\([^"]*\)"/supported-mode="\1,pro_video"/')
      ;;
    *'/>'*)
      line=$(echo "$line" | sed 's# */># supported-mode="video,pro_video"/>#')
      ;;
  esac
  # Turn off features that can crash 1080p 60 fps on weaker phones.
  for a in super-vdis object-tracking seamless-zoom-support physical-zoom-supported external-storage-support; do
    case "$line" in
      *" $a="*) line=$(echo "$line" | sed "s/ $a=\"[^\"]*\"/ $a=\"false\"/g") ;;
    esac
  done
  echo "    $line" >> "$ctmp"

  if grep -q "name=\"$CPRO\"" "$ctmp"; then
    sed "s/\(name=\"$CPRO\"[^>]*\)value=\"[^\"]*\"/\1value=\"true\"/" "$ctmp" > "$ctmp2" 2>/dev/null
    mv "$ctmp2" "$ctmp"
  else
    echo "    <local name=\"$CPRO\" value=\"true\"/>" >> "$ctmp"
  fi
  echo '</resources>' >> "$ctmp"
  mv "$ctmp" "$cdst" 2>/dev/null || { rm -f "$ctmp"; return 1; }
  chmod 0644 "$cdst" 2>/dev/null
  chown 0:0 "$cdst" 2>/dev/null
  cdir=${cdst%/*}
  while [ "$cdir" != "$MODDIR" ] && [ -n "$cdir" ] && [ "$cdir" != "/" ]; do
    chmod 0755 "$cdir" 2>/dev/null
    cdir=${cdir%/*}
  done
  # Keep the SELinux label of the real file so the Camera can read it.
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
      # Patch every camera-feature.xml found on the phone. Some builds read the
      # copy in /system/cameradata, others read the one in /vendor or /product.
      if [ "$want" = "on" ]; then
        [ -n "$MODDIR" ] && [ -d "$MODDIR" ] || { FAIL_MSG="cam60: module folder not found"; return 1; }
        found=0
        CAM_WROTE=0
        for c in /system/cameradata/camera-feature.xml /system/cameradata/camera-features.xml /vendor/etc/camera-feature.xml /vendor/etc/cameradata/camera-feature.xml /product/etc/cameradata/camera-feature.xml /product/etc/camera-feature.xml /system/etc/camera-feature.xml /system/etc/cameradata/camera-feature.xml /odm/etc/camera-feature.xml; do
          [ -f "$c" ] || continue
          found=1
          cam60_patch_one "$c" "$MODDIR$c" || { FAIL_MSG="cam60: cannot patch $c"; return 1; }
        done
        [ "$found" = 1 ] || { FAIL_MSG="cam60: camera-feature.xml not found"; return 1; }
        if [ "$CAM_WROTE" = 1 ]; then
          log "cam60 patched camera-feature.xml into $MODDIR"
          # Clear Camera data so the app reads the new video list after reboot.
          am force-stop com.sec.android.app.camera >/dev/null 2>&1
          pm clear com.sec.android.app.camera >/dev/null 2>&1
        fi
      else
        for rel in system/cameradata/camera-feature.xml system/cameradata/camera-features.xml vendor/etc/camera-feature.xml vendor/etc/cameradata/camera-feature.xml product/etc/cameradata/camera-feature.xml product/etc/camera-feature.xml system/etc/camera-feature.xml system/etc/cameradata/camera-feature.xml odm/etc/camera-feature.xml; do
          rm -f "$MODDIR/$rel" 2>/dev/null
        done
        rmdir "$MODDIR/system/cameradata" "$MODDIR/system/etc/cameradata" "$MODDIR/system/etc" "$MODDIR/vendor/etc/cameradata" "$MODDIR/vendor/etc" "$MODDIR/product/etc/cameradata" "$MODDIR/product/etc" "$MODDIR/odm/etc" "$MODDIR/system" "$MODDIR/vendor" "$MODDIR/product" "$MODDIR/odm" 2>/dev/null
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
    trim)
      if [ "$want" = "on" ]; then
        # One-shot job. It runs in the background and needs no revert.
        nohup sh -c 'sm fstrim' >/dev/null 2>&1 &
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
