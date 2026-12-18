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

ALL_IDS="power adaptive sleep dark bright anim hz60 res debloat dexopt lowram scan writeback governor prime dqa cpucap noanim gpu swappiness readahead compile"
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
      log "$want $id FAILED"
      echo "ERR $id failed on this phone"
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
