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

apply_auto() {
  mkdir -p "$ORIG" 2>/dev/null
  ok=0

  # Undo slow values left by older versions (v1.3.3 and below).
  # Samsung CPU boost stays on, so the UI reacts fast on touch.
  sf="$ORIG/settings.orig"
  if [ -f "$sf" ]; then
    tmp="$sf.tmp"
    : > "$tmp"
    while IFS= read -r line; do
      [ -n "$line" ] || continue
      nk=${line%%=*}
      val=${line#*=}
      case "$nk" in
        "global enhanced_processing"|"global sem_enhanced_cpu_responsiveness")
          if [ "$val" = "__null__" ]; then
            settings delete "global" "${nk#* }" >/dev/null 2>&1
          elif [ -n "$val" ]; then
            settings put "global" "${nk#* }" "$val" >/dev/null 2>&1
          fi
          ;;
        *)
          echo "$line" >> "$tmp"
          ;;
      esac
    done < "$sf"
    if [ -s "$tmp" ]; then mv "$tmp" "$sf" 2>/dev/null; else rm -f "$tmp" "$sf"; fi
  fi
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
  # Kernel: watermarks, compaction, timer migration, task migration cost
  # and the global Qualcomm boost go back to the stock values.
  for pf in /proc/sys/vm/watermark_boost_factor /proc/sys/vm/compaction_proactiveness /proc/sys/kernel/timer_migration /proc/sys/kernel/sched_migration_cost_ns /proc/sys/kernel/sched_boost; do
    restore_old "$ORIG/sysctl.orig" "$pf"
  done
  # Storage: return every device to its stock I/O scheduler.
  restore_old "$ORIG/scheduler.orig" '*'

  # Android runtime: freeze cached apps, restore them where you left them.
  set_keep global cached_apps_freezer enabled >/dev/null 2>&1 && ok=$((ok + 1))
  # Keep app standby and auto-restriction active: idle apps cannot run.
  set_keep global app_standby_enabled 1 >/dev/null 2>&1 && ok=$((ok + 1))
  set_keep global app_auto_restriction_enabled 1 >/dev/null 2>&1 && ok=$((ok + 1))
  set_keep global adaptive_battery_management_enabled 1 >/dev/null 2>&1 && ok=$((ok + 1))
  # Drop mobile data when Wi-Fi is on. Mobile data still works without Wi-Fi.
  set_keep global mobile_data_always_on 0 >/dev/null 2>&1 && ok=$((ok + 1))
  # Wi-Fi modem sleeps between packets.
  set_keep global wifi_power_save 1 >/dev/null 2>&1 && ok=$((ok + 1))
  # No background Wi-Fi or Bluetooth scanning, so the radios wake less.
  set_keep global wifi_scan_always_enabled 0 >/dev/null 2>&1 && ok=$((ok + 1))
  set_keep global ble_scan_always_enabled 0 >/dev/null 2>&1 && ok=$((ok + 1))
  # No Wi-Fi wake-up scan and no nearby device scanning: radios sleep more.
  set_keep global wifi_wakeup_enabled 0 >/dev/null 2>&1 && ok=$((ok + 1))
  set_keep system nearby_scanning_enabled 0 >/dev/null 2>&1 && ok=$((ok + 1))
  set_keep system nearby_scanning_permission_allowed 0 >/dev/null 2>&1 && ok=$((ok + 1))
  # Short Doze timers.
  set_keep global device_idle_constants "$DOZE" >/dev/null 2>&1 && ok=$((ok + 1))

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

  # Kernel VM: write dirty pages after 15 s, keep more clean RAM for file
  # cache (swappiness 60), read 4 swap pages at a time (page-cluster 2),
  # wake kswapd earlier (watermark 150) so reclaim does not stall the UI.
  for kv in dirty_writeback_centisecs=1500 dirty_expire_centisecs=1500 dirty_background_ratio=10 dirty_ratio=20 swappiness=60 page-cluster=2 vfs_cache_pressure=100 watermark_scale_factor=150; do
    k=${kv%%=*}
    v=${kv#*=}
    write_keep sysctl.orig "/proc/sys/vm/$k" "$v" && ok=$((ok + 1))
  done

  # Kernel misc: quiet log and no desktop session autogroups.
  for kv in printk:"4 4 1 7" sched_autogroup_enabled:0; do
    k=${kv%%:*}
    v=${kv#*:}
    write_keep sysctl.orig "/proc/sys/kernel/$k" "$v" && ok=$((ok + 1))
  done

  # Storage queue: keep the stock scheduler, 256 KB read-ahead, no I/O
  # statistics or random entropy, 128 queued requests. The scheduler is not
  # changed any more: on eMMC the deadline default was slower.
  for f in /sys/block/*/queue/scheduler; do
    [ -f "$f" ] || continue
    dev=$(basename "$(dirname "$(dirname "$f")")")
    case "$dev" in loop*|ram*|zram*) continue ;; esac
    q=${f%/*}
    for kv in read_ahead_kb=256 iostats=0 add_random=0 rq_affinity=1 nr_requests=128; do
      k=${kv%%=*}
      v=${kv#*=}
      write_keep io.orig "$q/$k" "$v" && ok=$((ok + 1))
    done
  done

  # GPU (Adreno 610 on the A23 4G): enter the low-power sleep a bit sooner
  # and use the Adreno idler when the kernel has it.
  g=/sys/class/kgsl/kgsl-3d0/idle_timer
  write_keep gpu.orig "$g" 60 && ok=$((ok + 1))
  idir=/sys/module/adreno_idler/parameters
  if [ -d "$idir" ]; then
    for kv in adreno_idler_active=1 adreno_idler_idleworkload=5000 adreno_idler_idlewaitms=400; do
      k=${kv%%=*}
      v=${kv#*=}
      write_keep gpu.orig "$idir/$k" "$v" && ok=$((ok + 1))
    done
  fi

  # Network: BBR / westwood can finish transfers with fewer retries.
  f=/proc/sys/net/ipv4/tcp_congestion_control
  a=/proc/sys/net/ipv4/tcp_available_congestion_control
  if [ -f "$f" ] && [ -f "$a" ]; then
    avail=$(cat "$a" 2>/dev/null)
    pick=""
    for c in bbr westwood cubic; do
      case " $avail " in *" $c "*) pick="$c"; break ;; esac
    done
    if [ -n "$pick" ]; then
      sf="$ORIG/tcp.orig"
      dfsf="$ORIG/tcp.path"
      [ -f "$dfsf" ] || echo "$f" > "$dfsf"
      if [ ! -f "$sf" ]; then
        cat "$f" > "$sf" 2>/dev/null
      fi
      echo "$pick" > "$f" 2>/dev/null && ok=$((ok + 1))
    fi
  fi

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
  v=$(sget global cached_apps_freezer)
  [ "$v" = enabled ] && echo "freezer=1" || echo "freezer=0"
  v=$(sget global app_standby_enabled)
  [ "$v" = 1 ] && echo "standby=1" || echo "standby=0"
  v=$(sget global app_auto_restriction_enabled)
  [ "$v" = 1 ] && echo "restriction=1" || echo "restriction=0"
  v=$(sget global adaptive_battery_management_enabled)
  [ "$v" = 1 ] && echo "adaptive=1" || echo "adaptive=0"
  v=$(sget global mobile_data_always_on)
  [ "$v" = 0 ] && echo "data=1" || echo "data=0"
  v=$(sget global wifi_power_save)
  [ "$v" = 1 ] && echo "wifi=1" || echo "wifi=0"
  v=$(sget global wifi_scan_always_enabled)
  b=$(sget global ble_scan_always_enabled)
  if [ "$v" = 0 ] && [ "$b" = 0 ]; then echo "scan=1"; else echo "scan=0"; fi
  v=$(sget global wifi_wakeup_enabled)
  a=$(sget system nearby_scanning_enabled)
  b=$(sget system nearby_scanning_permission_allowed)
  if [ "$v" = 0 ] && [ "$a" = 0 ] && [ "$b" = 0 ]; then echo "wifiscan=1"; else echo "wifiscan=0"; fi
  case "$(sget global device_idle_constants)" in
    *idle_after_inactive_to=60000*) echo "doze=1" ;;
    *) echo "doze=0" ;;
  esac
  [ -f "$ORIG/schedutil.orig" ] && echo "schedutil=1" || echo "schedutil=0"
  [ -f "$ORIG/sysctl.orig" ] && echo "sysctl=1" || echo "sysctl=0"
  [ -f "$ORIG/io.orig" ] && echo "io=1" || echo "io=0"
  [ -f "$ORIG/gpu.orig" ] && echo "gpu=1" || echo "gpu=0"
  [ -f "$ORIG/tcp.orig" ] && echo "tcp=1" || echo "tcp=0"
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
