#!/system/bin/sh
# Battery Longer Duration - light maintenance every 3 days.
# Usage: maintain.sh run | force | status
# run waits a few minutes after boot, then does the maintenance every 3 days:
# compile apps with their profiles, free app caches and trim the storage.
# These are standard Android jobs. They keep the system light and apps fast.
# The last line starts with OK or ERR.

PATH=/system/bin:/system/xbin:/vendor/bin:/sbin:$PATH
export PATH

DATA=${BLD_DATA:-/data/adb/battery_longer_duration}
STAMP="$DATA/maintain.stamp"
LOG="$DATA/tweaks.log"
INTERVAL=259200
# Seconds to wait after boot before the job starts. Set 0 to run at once.
DELAY=${BLD_MAINT_DELAY:-300}

log() {
  echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG" 2>/dev/null
}

# True (0) when there is no stamp or the last run is 7 days old or more.
due() {
  [ -f "$STAMP" ] || return 0
  now=$(date +%s 2>/dev/null)
  last=$(cat "$STAMP" 2>/dev/null)
  case "$now" in ''|*[!0-9]*) return 0 ;; esac
  case "$last" in ''|*[!0-9]*) return 0 ;; esac
  [ $((now - last)) -ge "$INTERVAL" ]
}

run_maint() {
  mkdir -p "$DATA" 2>/dev/null
  now=$(date +%s 2>/dev/null)
  case "$now" in ''|*[!0-9]*) now=0 ;; esac
  echo "$now" > "$STAMP" 2>/dev/null
  ok=0
  # Compile apps with their usage profiles, so they start faster and use less CPU.
  cmd package bg-dexopt-job >/dev/null 2>&1 && ok=$((ok + 1))
  # Free app cache files. Apps rebuild them when needed.
  pm trim-caches 999999999999 >/dev/null 2>&1 && ok=$((ok + 1))
  # Trim free storage blocks so writes stay fast on eMMC.
  sm fstrim >/dev/null 2>&1 && ok=$((ok + 1))
  log "maintain done ($ok jobs)"
  if [ "$ok" -gt 0 ]; then
    echo "OK maintain $ok"
  else
    echo "ERR maintain: no job could run"
    return 1
  fi
}

case "$1" in
  run)
    due || { echo "OK maintain skip"; exit 0; }
    case "$DELAY" in ''|*[!0-9]*) DELAY=0 ;; esac
    [ "$DELAY" -gt 0 ] && sleep "$DELAY"
    due || { echo "OK maintain skip"; exit 0; }
    run_maint
    ;;
  force)
    run_maint
    ;;
  status)
    if [ -f "$STAMP" ]; then
      echo "last=$(cat "$STAMP" 2>/dev/null)"
    else
      echo "last=never"
    fi
    echo "OK maintain status"
    ;;
  *)
    echo "ERR usage: maintain.sh run | force | status"
    exit 1
    ;;
esac
