#!/system/bin/sh
# Battery Longer Duration - automatic system optimizer.
# Usage: optimize.sh apply | revert | status
# Runs at boot with no switches. It tunes kernel, storage, memory, GPU,
# network and Android runtime values that lower idle power and RAM pressure
# without turning off apps, notifications or CPU speed. Old values are saved
# in $DATA/auto.orig and put back by revert. The last line starts with OK or ERR.

PATH=/system/bin:/system/xbin:/vendor/bin:/sbin:$PATH
export PATH

DATA=${BLD_DATA:-/data/adb/battery_longer_duration}
ORIG="$DATA/auto.orig"
LOG="$DATA/tweaks.log"

log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG" 2>/dev/null
}

# Short Doze timers: the phone goes into deep sleep about 1 minute after
# the screen goes off. Alarms and messages can arrive a bit later.
DOZE="inactive_to=30000,sensing_to=0,locating_to=0,location_accuracy=20.0,motion_inactive_to=0,idle_after_inactive_to=60000,idle_pending_to=60000,max_idle_pending_to=120000,idle_pending_factor=2.0,idle_to=900000,max_idle_to=21600000,idle_factor=2.0,min_time_to_alarm=600000,light_after_inactive_to=30000,light_idle_to=300000,light_idle_factor=2.0,light_max_idle_to=900000,light_idle_maintenance_min_budget=30000,light_idle_maintenance_max_budget=60000,min_light_maintenance_time=5000,min_deep_maintenance_time=30000"

# Save an Android setting the first time, then write the new value.
# File lines look like "<namespace> <key>=<old value>".
set_keep() {
  sf="$ORIG/settings.orig"
  ns=$1
  key=$2
  val=$3
  if [ ! -f "$sf" ] || ! grep -q "^$ns $key=" "$sf" 2>/dev/null; then
    cur=$(settings get "$ns" "$key" 2>/dev/null)
    case "$cur" in ''|null) cur=__null__ ;; esac
    echo "$ns $key=$cur" >> "$sf"
  fi
  settings put "$ns" "$key" "$val"
}

# Save one file value the first time, then write the new value.
# File lines look like "<path>=<old value>".
write_keep() {
  sf="$ORIG/$1"
  f=$2
  val=$3
  [ -f "$f" ] || return 1
  if [ ! -f "$sf" ] || ! grep -q "^$f=" "$sf" 2>/dev/null; then
    cur=$(cat "$f" 2>/dev/null) || return 1
    echo "$f=$cur" >> "$sf"
  fi
  echo "$val" > "$f" 2>/dev/null
}

# Same as set_keep, for DeviceConfig keys (Android 12+ reads some values
# from DeviceConfig instead of Settings).
devcfg_keep() {
  sf="$ORIG/device_config.orig"
  ns=$1
  key=$2
  val=$3
  if [ ! -f "$sf" ] || ! grep -q "^$ns $key=" "$sf" 2>/dev/null; then
    cur=$(device_config get "$ns" "$key" 2>/dev/null | tr -d '\r')
    [ -n "$cur" ] || cur=null
    echo "$ns $key=$cur" >> "$sf"
  fi
  device_config put "$ns" "$key" "$val"
}

# Read one settings value.
sget() {
  settings get "$1" "$2" 2>/dev/null | tr -d '\r'
}

# Put back values for keys that are no longer tuned and drop their saved
# lines from a .orig file. Old versions lowered CPU boost, memory boost,
# the cached app pool and the storage scheduler, and the phone felt slow.
restore_old() {
  sf=$1
  pat=$2
  [ -f "$sf" ] || return 0
  tmp="$sf.tmp"
  : > "$tmp" 2>/dev/null || return 0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    k=${line%%=*}
    val=${line#*=}
    case "$k" in
      $pat)
        [ -n "$val" ] && echo "$val" > "$k" 2>/dev/null
        ;;
      *)
        echo "$line" >> "$tmp"
        ;;
    esac
  done < "$sf"
  if [ -s "$tmp" ]; then
    mv "$tmp" "$sf" 2>/dev/null
  else
    rm -f "$tmp" "$sf"
  fi
}

# Put one saved Android setting back to its old value and drop its line.
restore_setting() {
  sf=$1
  key=$2
  [ -f "$sf" ] || return 0
  tmp="$sf.tmp"
  : > "$tmp" 2>/dev/null || return 0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    nk=${line%%=*}
    val=${line#*=}
    if [ "$nk" = "$key" ]; then
      ns=${nk%% *}
      k=${nk#* }
      if [ -z "$val" ] || [ "$val" = "__null__" ]; then
        settings delete "$ns" "$k" >/dev/null 2>&1
      else
        settings put "$ns" "$k" "$val" >/dev/null 2>&1
      fi
    else
      echo "$line" >> "$tmp"
    fi
  done < "$sf"
  if [ -s "$tmp" ]; then
    mv "$tmp" "$sf" 2>/dev/null
  else
    rm -f "$tmp" "$sf"
  fi
}

apply_auto() {
  mkdir -p "$ORIG" 2>/dev/null
  ok=0

  # Undo slow values from every older version (v1.3.4 and below).
  # Stock app caching, stock Doze, stock CPU boost, stock GPU wake, stock
  # network control and stock memory values make the phone fast again.
  for sk in cached_apps_freezer app_standby_enabled app_auto_restriction_enabled adaptive_battery_management_enabled mobile_data_always_on wifi_power_save device_idle_constants enhanced_processing sem_enhanced_cpu_responsiveness; do
    restore_setting "$ORIG/settings.orig" "global $sk"
  done
  # DeviceConfig: return the cached app pool to the stock size.
  sf="$ORIG/device_config.orig"
  if [ -f "$sf" ]; then
    tmp="$sf.tmp"
    : > "$tmp"
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      ns=${line%% *}
      rest=${line#* }
      key=${rest%%=*}
      val=${rest#*=}
      if [ "$ns" = activity_manager ] && [ "$key" = max_cached_processes ]; then
        if command -v device_config >/dev/null 2>&1; then
          if [ -z "$val" ] || [ "$val" = null ]; then
            device_config delete "$ns" "$key" >/dev/null 2>&1
          else
            device_config put "$ns" "$key" "$val" >/dev/null 2>&1
          fi
        fi
      else
        echo "$line" >> "$tmp"
      fi
    done < "$sf"
    if [ -s "$tmp" ]; then mv "$tmp" "$sf" 2>/dev/null; else rm -f "$tmp" "$sf"; fi
  fi
  # Kernel memory, log and boost values go back to stock.
  restore_old "$ORIG/sysctl.orig" '*'
  # Storage: stock scheduler and stock queue depth and affinity.
  restore_old "$ORIG/scheduler.orig" '*'
  restore_old "$ORIG/io.orig" '*/queue/rq_affinity'
  restore_old "$ORIG/io.orig" '*/queue/nr_requests'
  # GPU wake values: the stock GPU sleep makes scrolling smooth.
  restore_old "$ORIG/gpu.orig" '*'
  # Network: stock congestion control (cubic) on this phone.
  if [ -f "$ORIG/tcp.orig" ] && [ -f "$ORIG/tcp.path" ]; then
    tf=$(cat "$ORIG/tcp.path" 2>/dev/null)
    tv=$(cat "$ORIG/tcp.orig" 2>/dev/null)
    [ -n "$tf" ] && [ -n "$tv" ] && echo "$tv" > "$tf" 2>/dev/null
  fi
  rm -f "$ORIG/tcp.orig" "$ORIG/tcp.path"

  # No background Wi-Fi or Bluetooth scanning, so the radios wake less.
  set_keep global wifi_scan_always_enabled 0 >/dev/null 2>&1 && ok=$((ok + 1))
  set_keep global ble_scan_always_enabled 0 >/dev/null 2>&1 && ok=$((ok + 1))
  # No Wi-Fi wake-up scan and no nearby device scanning: radios sleep more.
  set_keep global wifi_wakeup_enabled 0 >/dev/null 2>&1 && ok=$((ok + 1))
  set_keep system nearby_scanning_enabled 0 >/dev/null 2>&1 && ok=$((ok + 1))
  set_keep system nearby_scanning_permission_allowed 0 >/dev/null 2>&1 && ok=$((ok + 1))

  # Short, smooth animation scales: the phone feels faster and the UI wakes
  # the CPU for less time. 0.5 keeps the animations, so the phone still looks
  # normal. Stock is 1.0 and comes back with revert.
  set_keep global window_animation_scale 0.5 >/dev/null 2>&1 && ok=$((ok + 1))
  set_keep global transition_animation_scale 0.5 >/dev/null 2>&1 && ok=$((ok + 1))
  set_keep global animator_duration_scale 0.5 >/dev/null 2>&1 && ok=$((ok + 1))

  # CPU scheduler: schedutil picks the frequency. A short up delay gives a
  # fast response on touch. The down delay of 2 ms drops the frequency soon
  # after the work ends, so the phone stays cool without feeling slow.
  for f in /sys/devices/system/cpu/cpufreq/policy*/schedutil/up_rate_limit_us; do
    [ -f "$f" ] || continue
    updir=${f%/*}
    up=500
    down=2000
    write_keep schedutil.orig "$f" "$up" && ok=$((ok + 1))
    d=$updir/down_rate_limit_us
    [ -f "$d" ] && write_keep schedutil.orig "$d" "$down" && ok=$((ok + 1))
  done

  # Storage queue: keep the stock scheduler, 256 KB read-ahead, no I/O
  # statistics or random entropy. Queue depth and CPU affinity stay stock.
  for f in /sys/block/*/queue/scheduler; do
    [ -f "$f" ] || continue
    dev=$(basename "$(dirname "$(dirname "$f")")")
    case "$dev" in loop*|ram*|zram*) continue ;; esac
    q=${f%/*}
    for kv in read_ahead_kb=256 iostats=0 add_random=0; do
      k=${kv%%=*}
      v=${kv#*=}
      write_keep io.orig "$q/$k" "$v" && ok=$((ok + 1))
    done
  done

  log "auto apply done ($ok items)"
  if [ "$ok" -gt 0 ]; then
    echo "OK auto apply $ok"
  else
    echo "ERR auto apply changed nothing"
    return 1
  fi
}

revert_auto() {
  fail=0

  # Settings
  sf="$ORIG/settings.orig"
  if [ -f "$sf" ]; then
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      nk=${line%%=*}
      val=${line#*=}
      ns=${nk%% *}
      key=${nk#* }
      [ -n "$ns" ] && [ -n "$key" ] || continue
      if [ "$val" = "__null__" ]; then
        settings delete "$ns" "$key" >/dev/null 2>&1
      else
        settings put "$ns" "$key" "$val" >/dev/null 2>&1 || fail=1
      fi
    done < "$sf"
    rm -f "$sf"
  fi

  # DeviceConfig
  sf="$ORIG/device_config.orig"
  if [ -f "$sf" ]; then
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      ns=${line%% *}
      rest=${line#* }
      key=${rest%%=*}
      val=${rest#*=}
      [ -n "$ns" ] && [ -n "$key" ] && [ "$rest" != "$line" ] || continue
      if [ -z "$val" ] || [ "$val" = null ]; then
        device_config delete "$ns" "$key" >/dev/null 2>&1
      else
        device_config put "$ns" "$key" "$val" >/dev/null 2>&1 || fail=1
      fi
    done < "$sf"
    rm -f "$sf"
  fi

  # Files: sysctl, scheduler, schedutil, io, gpu
  for name in sysctl.orig scheduler.orig schedutil.orig io.orig gpu.orig; do
    sf="$ORIG/$name"
    [ -f "$sf" ] || continue
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      f=${line%%=*}
      val=${line#*=}
      [ -n "$f" ] && [ -n "$val" ] || continue
      echo "$val" > "$f" 2>/dev/null || fail=1
    done < "$sf"
    rm -f "$sf"
  done

  if [ -f "$ORIG/tcp.orig" ] && [ -f "$ORIG/tcp.path" ]; then
    tf=$(cat "$ORIG/tcp.path" 2>/dev/null)
    tv=$(cat "$ORIG/tcp.orig" 2>/dev/null)
    if [ -n "$tf" ] && [ -n "$tv" ]; then
      echo "$tv" > "$tf" 2>/dev/null || fail=1
    fi
  fi
  rm -f "$ORIG/tcp.orig" "$ORIG/tcp.path"

  rmdir "$ORIG" 2>/dev/null
  log "auto revert done"
  if [ "$fail" = 0 ]; then
    echo "OK auto revert"
  else
    echo "ERR auto revert: some values could not be restored"
    return 1
  fi
}

status_auto() {
  v=$(sget global wifi_scan_always_enabled)
  b=$(sget global ble_scan_always_enabled)
  if [ "$v" = 0 ] && [ "$b" = 0 ]; then echo "scan=1"; else echo "scan=0"; fi
  v=$(sget global wifi_wakeup_enabled)
  a=$(sget system nearby_scanning_enabled)
  b=$(sget system nearby_scanning_permission_allowed)
  if [ "$v" = 0 ] && [ "$a" = 0 ] && [ "$b" = 0 ]; then echo "wifiscan=1"; else echo "wifiscan=0"; fi
  w=$(sget global window_animation_scale)
  t=$(sget global transition_animation_scale)
  d=$(sget global animator_duration_scale)
  if [ "$w" = 0.5 ] && [ "$t" = 0.5 ] && [ "$d" = 0.5 ]; then echo "anim=1"; else echo "anim=0"; fi
  [ -f "$ORIG/schedutil.orig" ] && echo "schedutil=1" || echo "schedutil=0"
  [ -f "$ORIG/io.orig" ] && echo "io=1" || echo "io=0"
  # Background maintenance: 1 when it ran in the last 4 days.
  stamp="$DATA/maintain.stamp"
  m=0
  now=$(date +%s 2>/dev/null)
  last=""
  [ -f "$stamp" ] && last=$(cat "$stamp" 2>/dev/null)
  case "$now" in ''|*[!0-9]*) now="" ;; esac
  case "$last" in ''|*[!0-9]*) last="" ;; esac
  if [ -n "$now" ] && [ -n "$last" ] && [ $((now - last)) -ge 0 ] && [ $((now - last)) -lt 345600 ]; then
    m=1
  fi
  echo "maint=$m"
  echo "OK auto status"
}

case "$1" in
  apply)
    apply_auto
    ;;
  revert)
    revert_auto
    ;;
  status)
    status_auto
    ;;
  *)
    echo "ERR usage: optimize.sh apply | revert | status"
    exit 1
    ;;
esac
