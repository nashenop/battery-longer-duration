#!/system/bin/sh
# Battery Longer Duration - automatic system optimizer.
# Usage: optimize.sh apply | revert | status
# Runs at boot with no switches. It tunes kernel, storage, network and
# Android runtime values that lower idle power without turning off apps,
# notifications or CPU speed. Old values are saved in $DATA/auto.orig and
# put back by revert. The last line starts with OK or ERR.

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

# Read one settings value.
sget() {
  settings get "$1" "$2" 2>/dev/null | tr -d '\r'
}

apply_auto() {
  mkdir -p "$ORIG" 2>/dev/null
  ok=0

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
  # Short Doze timers.
  set_keep global device_idle_constants "$DOZE" >/dev/null 2>&1 && ok=$((ok + 1))

  # Kernel VM: write to storage in bigger batches, so the chip wakes less.
  for kv in dirty_writeback_centisecs=6000 dirty_expire_centisecs=3000 dirty_background_ratio=5 dirty_ratio=20; do
    k=${kv%%=*}
    v=${kv#*=}
    write_keep sysctl.orig "/proc/sys/vm/$k" "$v" && ok=$((ok + 1))
  done

  # Kernel logging: keep only important messages, so logd works less.
  write_keep sysctl.orig /proc/sys/kernel/printk "4 4 1 7" && ok=$((ok + 1))

  # Storage scheduler: deadline / mq-deadline has less overhead than cfq/bfq.
  sf="$ORIG/scheduler.orig"
  for f in /sys/block/*/queue/scheduler; do
    [ -f "$f" ] || continue
    dev=$(basename "$(dirname "$(dirname "$f")")")
    case "$dev" in loop*|ram*|zram*) continue ;; esac
    # Saved as the full path, so revert can write the old scheduler back.
    avail=$(tr -d '[]' < "$f" 2>/dev/null)
    pick=""
    for s in mq-deadline deadline; do
      case " $avail " in *" $s "*) pick="$s"; break ;; esac
    done
    [ -n "$pick" ] || continue
    cur=$(sed -n 's/.*\[\([^]]*\)\].*/\1/p' "$f" 2>/dev/null)
    [ -n "$cur" ] || cur=$(awk '{print $1}' "$f" 2>/dev/null)
    [ -n "$cur" ] || continue
    if [ ! -f "$sf" ] || ! grep -q "^$f=" "$sf" 2>/dev/null; then
      echo "$f=$cur" >> "$sf"
    fi
    echo "$pick" > "$f" 2>/dev/null && ok=$((ok + 1))
  done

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

  # Files: sysctl, scheduler, tcp
  for name in sysctl.orig scheduler.orig; do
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
  case "$(sget global device_idle_constants)" in
    *idle_after_inactive_to=60000*) echo "doze=1" ;;
    *) echo "doze=0" ;;
  esac
  [ -f "$ORIG/sysctl.orig" ] && echo "sysctl=1" || echo "sysctl=0"
  [ -f "$ORIG/scheduler.orig" ] && echo "sched=1" || echo "sched=0"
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
