(() => {
  "use strict";

  // ---------- module paths ----------
  const MODULE_ID = "battery_longer_duration";

  // Find the module folder and run the controller there. A module that is
  // installed but not yet rebooted can be in modules_update. Also send error
  // text to stdout, so a sync bridge still shows why a command failed.
  function modCmd(args) {
    return (
      "PATH=/system/bin:/system/xbin:/vendor/bin:/sbin:$PATH; " +
      `M=/data/adb/modules/${MODULE_ID}; ` +
      `[ -f "$M/bin/tweaks.sh" ] || M=/data/adb/modules_update/${MODULE_ID}; ` +
      `[ -f "$M/bin/tweaks.sh" ] || { echo "ERR bin/tweaks.sh is not in /data/adb/modules/${MODULE_ID} or /data/adb/modules_update/${MODULE_ID}"; exit 1; }; ` +
      `/system/bin/sh "$M/bin/tweaks.sh" ${args} 2>&1`
    );
  }

  // Run the automatic optimizer (bin/optimize.sh) from the same module folder.
  function autoCmd(args) {
    return (
      "PATH=/system/bin:/system/xbin:/vendor/bin:/sbin:$PATH; " +
      `M=/data/adb/modules/${MODULE_ID}; ` +
      `[ -f "$M/bin/optimize.sh" ] || M=/data/adb/modules_update/${MODULE_ID}; ` +
      `[ -f "$M/bin/optimize.sh" ] || { echo "ERR bin/optimize.sh is not in /data/adb/modules/${MODULE_ID}"; exit 1; }; ` +
      `/system/bin/sh "$M/bin/optimize.sh" ${args} 2>&1`
    );
  }

  // Run the automatic debloat (bin/debloat.sh) from the same module folder.
  function debloatCmd(args) {
    return (
      "PATH=/system/bin:/system/xbin:/vendor/bin:/sbin:$PATH; " +
      `M=/data/adb/modules/${MODULE_ID}; ` +
      `[ -f "$M/bin/debloat.sh" ] || M=/data/adb/modules_update/${MODULE_ID}; ` +
      `[ -f "$M/bin/debloat.sh" ] || { echo "ERR bin/debloat.sh is not in /data/adb/modules/${MODULE_ID}"; exit 1; }; ` +
      `/system/bin/sh "$M/bin/debloat.sh" ${args} 2>&1`
    );
  }

  // Automatic system optimization. Runs at boot; these rows have no switch.
  // Each key matches one line of "optimize.sh status".
  const AUTO_META = [
    { key: "scan", title: "Background scanning off", sub: "Runs at boot. Wi-Fi and Bluetooth do not scan for nearby networks or devices while idle." },
    { key: "wifiscan", title: "Wi-Fi and nearby scan off", sub: "Turns off the Wi-Fi wake-up scan and nearby device scanning, so the radios sleep more. Wi-Fi speed and notifications stay normal." },
    { key: "anim", title: "Faster animations", sub: "Sets the three animation scales to 0.5, so screens open quicker. CPU speed stays stock." },
    { key: "wifinotif", title: "Wi-Fi suggestions off", sub: "Turns off open Wi-Fi network notices and network suggestions, so Wi-Fi scans less." },
  ];

  // Packages that bin/debloat.sh removes or disables. Keep in sync with the script.
  const DEBLOAT_META = [
    { pkg: "com.aura.oobe.samsung", title: "Aura carrier app installer", sub: "Silently installs recommended carrier apps." },
    { pkg: "com.aura.oobe.samsung.gl", title: "Aura GL installer", sub: "Second Aura installer used on some Latin America firmware." },
    { pkg: "android.autoinstalls.config.samsung", title: "Auto-install setup", sub: "Installs a set of preloaded apps at setup." },
    { pkg: "com.samsung.android.app.spage", title: "Samsung Free", sub: "News and promotions panel on the home screen." },
    { pkg: "com.samsung.android.bixby.agent", title: "Bixby Voice", sub: "Voice assistant." },
    { pkg: "com.samsung.android.bixby.wakeup", title: "Hi Bixby wake word", sub: "Listens for the wake word in the background." },
    { pkg: "com.samsung.android.bixby.service", title: "Bixby service", sub: "Background part of Bixby." },
    { pkg: "com.samsung.android.bixbyvision.framework", title: "Bixby Vision framework", sub: "Background part of Bixby Vision." },
    { pkg: "com.samsung.android.visionintelligence", title: "Bixby Vision", sub: "Camera object and text recognition." },
    { pkg: "com.samsung.android.app.tips", title: "Samsung Tips", sub: "Tips and suggestion cards." },
    { pkg: "com.samsung.android.voc", title: "Samsung Members", sub: "Support community and surveys." },
    { pkg: "com.mygalaxy", title: "My Galaxy", sub: "Samsung promotions app." },
    { pkg: "com.samsung.android.knox.analytics.uploader", title: "Knox analytics", sub: "Sends usage analytics." },
    { pkg: "com.samsung.ecomm.global", title: "Samsung Shop", sub: "Samsung online store." },
    { pkg: "com.microsoft.skydrive", title: "OneDrive", sub: "Preloaded Microsoft cloud app. The Play Store copy still works." },
    { pkg: "com.samsung.android.app.watchmanagerstub", title: "Galaxy Wearable stub", sub: "Shortcut that installs the watch app when you open it." },
    { pkg: "com.sec.android.app.chromecustomizations", title: "Carrier Chrome bookmarks", sub: "Adds carrier bookmarks to Chrome." },
    { pkg: "com.samsung.android.arzone", title: "AR Zone", sub: "Augmented reality stickers and emoji hub." },
    { pkg: "com.samsung.android.aremoji", title: "AR Emoji", sub: "Augmented reality emoji." },
    { pkg: "com.samsung.android.aremojieditor", title: "AR Emoji editor", sub: "Editor part of AR Emoji." },
    { pkg: "com.samsung.android.stickercenter", title: "AR stickers", sub: "Sticker collection for AR." },
    { pkg: "com.samsung.android.oneconnect", title: "SmartThings", sub: "Smart home hub and its background service." },
    { pkg: "com.samsung.android.game.gamehome", title: "Game Launcher", sub: "Samsung game home panel." },
    { pkg: "com.samsung.android.game.gametools", title: "Game Booster", sub: "In-game sidebar and tools." },
    { pkg: "com.samsung.android.game.gos", title: "Game Optimizing Service", sub: "Background service that changes game performance. Removing it lets games use the full CPU." },
    { pkg: "com.samsung.android.rubin.app", title: "Customization Service", sub: "Collects usage data to suggest content." },
    { pkg: "com.samsung.android.beaconmanager", title: "Beacon manager", sub: "Scans for Bluetooth beacons in the background." },
    { pkg: "com.google.android.feedback", title: "Google feedback", sub: "Sends Google app error reports." },
    { pkg: "com.google.android.onetimeinitializer", title: "Google one-time setup", sub: "First-boot setup helper that is no longer needed." },
    { pkg: "com.google.android.partnersetup", title: "Google partner setup", sub: "Sets up preloaded Google apps. Runs in the background." },
    { pkg: "com.google.android.videos", title: "Google TV / Play Movies", sub: "Preloaded video store app." },
    { pkg: "com.samsung.android.smartswitchassistant", title: "Smart Switch helper", sub: "Background helper for phone-to-phone transfers. Smart Switch still works when opened." },
    { pkg: "com.samsung.android.ipsgeofence", title: "SmartThings geofence", sub: "Location background part of SmartThings." },
    { pkg: "com.google.android.apps.wellbeing", title: "Digital Wellbeing", sub: "Google screen-time tracker. Runs in the background." },
    { pkg: "com.samsung.android.wellbeing", title: "Samsung Digital Wellbeing", sub: "Samsung screen-time tracker. Runs in the background." },
    { pkg: "com.samsung.android.scloud", title: "Samsung Cloud", sub: "Cloud backup and sync service. Google backup still works." },
    { pkg: "com.samsung.android.mateagent", title: "Samsung Mate agent", sub: "Background helper for device sharing and SmartThings links." },
    { pkg: "com.samsung.android.smartmirroring", title: "Smart View", sub: "Screen cast to a TV. Restore all brings it back." },
    { pkg: "com.samsung.android.dqagent", title: "Samsung error reports (DQA)", sub: "Background service that collects logs. Disabled, not removed." },
    { pkg: "com.sec.android.diagmonagent", title: "Samsung diagnostics", sub: "Background service that sends phone logs to Samsung. Disabled, not removed." },
    { pkg: "com.samsung.android.sm.devicesecurity", title: "Device security scan (McAfee)", sub: "Background malware scan. Disabled, not removed." },
  ];

  // ---------- estimate model ----------
  const BASE_MINUTES = 750; // 12h 30m with no extra savings
  const AUTO_MINUTES = 150; // rough gain from the automatic optimizer and debloat
  const FULL_RING = 2 * Math.PI * 86;

  // icon paths are 24x24 SVG paths
  const ICON = {
    bolt: "M13 2 4 14h6l-1 8 9-12h-6l1-8z",
    bulb: "M12 2a7 7 0 0 0-7 7c0 2.6 1.4 4.9 3.5 6.2V17a2 2 0 0 0 2 2h3a2 2 0 0 0 2-2v-1.8A7 7 0 0 0 12 2zm-1.5 19h3v1a1 1 0 0 1-1 1h-1a1 1 0 0 1-1-1v-1z",
    moon: "M20.3 14.6A8.5 8.5 0 0 1 9.4 3.7 8.5 8.5 0 1 0 20.3 14.6z",
    sun: "M12 7a5 5 0 1 0 0 10 5 5 0 0 0 0-10zm0-5h-1v3h2V3h-1zm0 16h-1v3h2v-3h-1zM2 11v2h3v-2H2zm17 0v2h3v-2h-3z",
    lines: "M4 6h16v2H4V6zm0 5h16v2H4v-2zm0 5h10v2H4v-2z",
    clock: "M12 4a8 8 0 1 0 0 16 8 8 0 0 0 0-16zm.8 8.6 3-1.8-.8-1.3-3.5 2.1v5.4h1.5v-4.4z",
    trash: "M6 7h12l-1 13H7L6 7zm3-3h6l1 2H8l1-2z",
    check: "M9 16.2 4.8 12l-1.4 1.4L9 19 21 7l-1.4-1.4L9 16.2z",
    phone: "M7 2h10a2 2 0 0 1 2 2v16a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2zm0 2v16h10V4H7z",
    chip: "M9 3h6v2h2V3h2v2h2v2h-2v2h2v2h-2v2h2v2h-2v2h-2v-2H9v2H7v2H5v-2H3v-2h2v-2H3v-2h2v-2H3V7h2V5h2v2h2V3zm0 4v10h6V7H9zm2 2h2v2h-2V9zm0 4h2v2h-2v-2z",
    wifi: "M12 18a2 2 0 1 0 0 4 2 2 0 0 0 0-4zm-4.2-3.2 1.4 1.4a4 4 0 0 1 5.6 0l1.4-1.4a6 6 0 0 0-8.4 0zM4.9 11.9l1.4 1.4a8 8 0 0 1 11.4 0l1.4-1.4a10 10 0 0 0-14.2 0z",
    disk: "M4 4h16v6H4V4zm2 2v2h4V6H6zm-2 8h16v6H4v-6zm2 2v2h4v-2H6z",
    gauge: "M12 4a9 9 0 0 0-9 9c0 3 1.5 5.7 3.8 7.3l1.1-1.7A7 7 0 1 1 19 13c0 1.3-.3 2.5-1 3.5l1.7 1.1A9 9 0 0 0 12 4zm4 5-4.6 5.4a1.8 1.8 0 1 0 1.3 1.3L17 9z",
    doc: "M6 2h9l5 5v15H6V2zm8 1.5V8h4.5L14 3.5zM8 12h8v2H8v-2zm0 4h8v2H8v-2zm0-8h4v2H8V8z",
    sleep: "M12 3a9 9 0 1 0 9 9c0-.34-.02-.67-.06-1A7 7 0 0 1 13 4.06C12.67 4.02 12.34 4 12 4V3z",
  };

  // "set" = normal Android settings, "root" and "sys" = root tweaks.
  // Each id must also exist in module/bin/tweaks.sh.
  const SETTINGS = [
    {
      id: "power",
      title: "Power saving mode",
      subtitle: "Turns on the system battery saver (low_power).",
      minutes: 210,
      on: true,
      cmd: "settings put global low_power 1",
      icon: ICON.bolt,
    },
    {
      id: "adaptive",
      title: "Adaptive battery",
      subtitle: "Lets Android limit battery for apps you do not use.",
      minutes: 45,
      on: true,
      cmd: "settings put global adaptive_battery_management_enabled 1",
      icon: ICON.bulb,
    },
    {
      id: "sleep",
      title: "Put unused apps to sleep",
      subtitle: "Turns on app standby and app auto-restriction, so idle apps cannot run in the background and unused apps lose permissions and free space.",
      minutes: 50,
      on: true,
      cmd: "settings put global app_standby_enabled 1",
      icon: ICON.sleep,
    },
    {
      id: "dark",
      title: "Dark mode",
      subtitle: "Saves power on the screen.",
      minutes: 55,
      on: false,
      cmd: "cmd uimode night yes",
      icon: ICON.moon,
    },
    {
      id: "bright",
      title: "Adaptive brightness",
      subtitle: "Adjusts screen brightness to the light around you.",
      minutes: 40,
      on: false,
      cmd: "settings put system screen_brightness_mode 1",
      icon: ICON.sun,
    },
    {
      id: "anim",
      title: "Reduce animations",
      subtitle: "Sets the three animation scales to 0.5.",
      minutes: 15,
      on: false,
      cmd: "settings put global window_animation_scale 0.5",
      icon: ICON.lines,
    },
  ];

  const ROOT = [
    {
      id: "hz60",
      title: "Lock the screen to 60 Hz",
      subtitle: "On 120 Hz phones, 60 Hz uses less power. Motion looks less smooth.",
      minutes: 30,
      on: false,
      cmd: "settings put system peak_refresh_rate 60.0",
      icon: ICON.lines,
    },
    {
      id: "res",
      title: "Lower the screen resolution",
      subtitle: "Sets the screen and density to 75% of the panel. The layout stays the same.",
      minutes: 25,
      on: false,
      cmd: "wm size <panel × 0.75>; wm density <density × 0.75>",
      icon: ICON.phone,
    },
    {
      id: "debloat",
      title: "Remove Samsung apps you do not use",
      subtitle: "Removes Bixby, Bixby Wakeup and Samsung Free for your user. The switch off restores them.",
      minutes: 35,
      on: false,
      cmd: "pm uninstall -k --user 0 com.samsung.android.bixby.agent",
      icon: ICON.trash,
    },
    {
      id: "dexopt",
      title: "Run the app compile job",
      subtitle: "One-shot: compiles apps once in the background so the phone works less later.",
      minutes: 20,
      on: false,
      cmd: "cmd package bg-dexopt-job",
      icon: ICON.check,
    },
  ];

  const SYSTEM = [
    {
      id: "lowram",
      title: "Turn on Low RAM mode",
      subtitle: "A build.prop flag (ro.config.low_ram). The system keeps fewer apps in memory. Apps reload more often.",
      minutes: 25,
      on: false,
      cmd: "resetprop ro.config.low_ram true",
      icon: ICON.chip,
    },
    {
      id: "scan",
      title: "Stop Wi-Fi and Bluetooth scanning",
      subtitle: "Apps can no longer wake the radio to look for nearby networks in the background.",
      minutes: 20,
      on: false,
      cmd: "settings put global wifi_scan_always_enabled 0",
      icon: ICON.wifi,
    },
    {
      id: "writeback",
      title: "Batch disk writes",
      subtitle: "A kernel setting (vm.dirty_writeback_centisecs). The phone writes to storage less often.",
      minutes: 15,
      on: false,
      cmd: "echo 6000 > /proc/sys/vm/dirty_writeback_centisecs",
      icon: ICON.disk,
    },
    {
      id: "governor",
      title: "Use the conservative CPU governor",
      subtitle: "The CPU ramps up slower and uses less power. Heavy apps and games may lag. Only works if your kernel has this governor.",
      minutes: 35,
      on: false,
      cmd: "echo conservative > /sys/devices/system/cpu/cpufreq/policy0/scaling_governor",
      icon: ICON.gauge,
    },
    {
      id: "prime",
      title: "Turn off the prime CPU core",
      subtitle: "Turns off cpu7. Big gain when idle. The phone gets slower. Core numbers differ by model.",
      minutes: 45,
      on: false,
      cmd: "echo 0 > /sys/devices/system/cpu/cpu7/online",
      icon: ICON.chip,
    },
    {
      id: "cpucap",
      title: "Cap the CPU top speed at 80%",
      subtitle: "Each CPU cluster can use at most 80% of its top frequency. Saves power. Heavy tasks take a bit longer.",
      minutes: 30,
      on: false,
      cmd: "echo <max freq × 0.8> > .../scaling_max_freq",
      icon: ICON.gauge,
    },
    {
      id: "dqa",
      title: "Turn off Samsung error reports",
      subtitle: "Stops DQA (Device Quality Agent), a Samsung background service that collects logs.",
      minutes: 15,
      on: false,
      cmd: "pm disable-user --user 0 com.samsung.android.dqagent",
      icon: ICON.doc,
    },
    {
      id: "doze",
      title: "Deep Doze (short idle timers)",
      subtitle: "Changes Android's Doze timers (device_idle_constants). The phone goes into deep sleep about 1 minute after the screen is off, so apps wake less. Alarms and messages can arrive a bit later.",
      minutes: 85,
      on: false,
      cmd: "settings put global device_idle_constants inactive_to=30000,idle_after_inactive_to=60000,...",
      icon: ICON.sleep,
    },
    {
      id: "gmsbg",
      title: "Restrict Google Play Services in the background",
      subtitle: "Removes the background-run permission (app op RUN_ANY_IN_BACKGROUND) from Google Play Services. Saves a lot of battery when the phone is idle. Push notifications (Gmail, chats) can arrive late. The switch off gives the permission back.",
      minutes: 60,
      on: false,
      cmd: "cmd appops set com.google.android.gms RUN_ANY_IN_BACKGROUND ignore",
      icon: ICON.bulb,
    },
    {
      id: "freezer",
      title: "Freeze cached apps",
      subtitle: "Sets cached_apps_freezer to enabled. Android freezes apps kept in background RAM, so they use no CPU. Apps reopen where you left them. The switch off returns to the Android default.",
      minutes: 35,
      on: false,
      cmd: "settings put global cached_apps_freezer enabled",
      icon: ICON.chip,
    },
    {
      id: "screenoff",
      title: "Screen off after 15 seconds",
      subtitle: "Sets screen_off_timeout to 15000 ms. The screen turns off faster, so it uses less power. The switch off puts your old timeout back.",
      minutes: 30,
      on: false,
      cmd: "settings put system screen_off_timeout 15000",
      icon: ICON.moon,
    },
    {
      id: "dataon",
      title: "Turn off mobile data always on",
      subtitle: "Sets mobile_data_always_on to 0. The phone drops mobile data when Wi-Fi is on, so the radio works less. Mobile data still works when Wi-Fi is off.",
      minutes: 25,
      on: false,
      cmd: "settings put global mobile_data_always_on 0",
      icon: ICON.wifi,
    },
    {
      id: "deepsleep",
      title: "Deep sleep heavy apps",
      subtitle: "Puts Facebook, Instagram, TikTok, Snapchat, X, YouTube, Photos, Chrome, shopping apps and other heavy apps into the restricted standby bucket. They work when you open them, but cannot run in the background. Their notifications arrive late. The switch off returns them to the normal bucket.",
      minutes: 45,
      on: false,
      cmd: "am set-standby-bucket <heavy app> restricted; cmd appops set <heavy app> RUN_ANY_IN_BACKGROUND ignore",
      icon: ICON.sleep,
    },
    {
      id: "gmsdoze",
      title: "Let Google Play Services enter Doze",
      subtitle: "Removes Google Play Services and the Play Store from Android's battery-optimization whitelist. Deep Doze can sleep them, so they wake the phone less. Gmail and chat notifications can arrive late. The Play Store also becomes restricted. The switch off puts both back.",
      minutes: 40,
      on: false,
      cmd: "cmd deviceidle whitelist -com.google.android.gms; cmd deviceidle whitelist -com.android.vending",
      icon: ICON.bulb,
    },
    {
      id: "datasaver",
      title: "Data Saver",
      subtitle: "Turns on Android Data Saver (cmd netpolicy set restrict-background true). Apps in the background cannot use mobile data unless you allowed them. The radio sends less data, so it uses less power. Background sync and some notifications can arrive late on mobile data.",
      minutes: 25,
      on: false,
      cmd: "cmd netpolicy set restrict-background true",
      icon: ICON.wifi,
    },
    {
      id: "wifisave",
      title: "Wi-Fi power saving and no nearby scan",
      subtitle: "Turns on Wi-Fi power save, turns off Wi-Fi wake-up scan, and turns off nearby device scanning. Saves radio power when the screen is off. The switch off puts your old values back.",
      minutes: 25,
      on: false,
      cmd: "settings put global wifi_power_save 1; settings put global wifi_wakeup_enabled 0; settings put system nearby_scanning_enabled 0",
      icon: ICON.wifi,
    },
    {
      id: "lmk",
      title: "Smarter RAM cleaner (lmkd)",
      subtitle: "Tunes Android's Low Memory Killer daemon (lmkd): it frees the heaviest app first and reacts a bit sooner when RAM is full. Saves RAM and keeps the phone smooth under pressure. Uses resetprop and tells lmkd to reload. The switch off puts your old values back.",
      minutes: 35,
      on: false,
      cmd: "resetprop ro.lmk.kill_heaviest_task true; resetprop ro.lmk.psi_partial_stall_ms 120; setprop lmkd.reinit 1",
      icon: ICON.chip,
    },
    {
      id: "nospeed",
      title: "Turn off enhanced processing",
      subtitle: "Sets enhanced_processing and sem_enhanced_cpu_responsiveness to 0. Stops Samsung extra CPU boost, like the Light profile in newer One UI. The phone may feel a bit slower in heavy apps. The switch off restores your old values.",
      minutes: 40,
      on: false,
      cmd: "settings put global enhanced_processing 0; settings put global sem_enhanced_cpu_responsiveness 0",
      icon: ICON.gauge,
    },
    {
      id: "battprotect",
      title: "Protect battery (stop at 85%)",
      subtitle: "Turns on Samsung Protect battery (protect_battery = 1). Charging stops at 85%, so the battery ages slower. This does not add runtime on one charge; it keeps the battery healthy for more years. The switch off puts your old value back.",
      minutes: 0,
      gain: "Health",
      on: false,
      cmd: "settings put global protect_battery 1",
      icon: ICON.bolt,
    },
    {
      id: "thermal",
      title: "Turn off thermal throttling",
      subtitle: "Sets the kernel thermal zones to disabled and turns off the Qualcomm msm_thermal limit. The phone can keep full CPU speed for longer in games and heavy apps. Warning: the phone gets hot, heat wears the battery and the phone can turn off by itself. The switch off puts the old values back.",
      minutes: 0,
      gain: "Speed",
      on: false,
      cmd: "echo disabled > /sys/class/thermal/thermal_zone*/mode",
      icon: ICON.gauge,
    },
  ];

  const PERF = [
    {
      id: "noanim",
      title: "No animations",
      subtitle: "Sets the three animation scales to 0. Screens open at once. The phone feels faster.",
      minutes: 0,
      on: false,
      cmd: "settings put global window_animation_scale 0.0",
      icon: ICON.lines,
    },
    {
      id: "compile",
      title: "Compile all apps for speed",
      subtitle: "One-shot: compiles every app ahead of time in the background. Apps start faster. Uses more storage.",
      minutes: 0,
      on: false,
      cmd: "cmd package compile -m speed -a",
      icon: ICON.check,
    },
    {
      id: "readahead",
      title: "Faster storage reads",
      subtitle: "A kernel setting (read_ahead_kb = 512). The phone reads bigger blocks from storage, so apps load faster.",
      minutes: 0,
      on: false,
      cmd: "echo 512 > /sys/block/sda/queue/read_ahead_kb",
      icon: ICON.disk,
    },
    {
      id: "swappiness",
      title: "Keep apps in RAM",
      subtitle: "Lower swap use (vm.swappiness = 10). The phone swaps memory to storage less, so apps stay fast.",
      minutes: 0,
      on: false,
      cmd: "echo 10 > /proc/sys/vm/swappiness",
      icon: ICON.chip,
    },
    {
      id: "gpu",
      title: "Fast GPU mode",
      subtitle: "Sets the Qualcomm GPU governor to performance. Games run smoother. Uses more battery. Does nothing on other chips.",
      minutes: 0,
      on: false,
      cmd: "echo performance > /sys/class/kgsl/kgsl-3d0/devfreq/governor",
      icon: ICON.gauge,
    },
    {
      id: "trim",
      title: "Trim the storage",
      subtitle: "One-shot: runs fstrim on the storage in the background. Android tells the eMMC chip which blocks are free, so writes stay fast. Safe to run again later.",
      minutes: 0,
      on: false,
      cmd: "sm fstrim",
      icon: ICON.disk,
    },
    {
      id: "netbuff",
      title: "Bigger network buffers",
      subtitle: "Raises the TCP read and write buffers (tcp_rmem, tcp_wmem, rmem_max, wmem_max). Downloads and video can be faster on high-latency mobile data. Uses a little more RAM per active connection. The switch off restores the old buffers.",
      minutes: 0,
      on: false,
      cmd: "echo \"4096 131072 6291456\" > /proc/sys/net/ipv4/tcp_rmem; echo 6291456 > /proc/sys/net/core/rmem_max",
      icon: ICON.wifi,
    },
    {
      id: "cachetrim",
      title: "Free app caches",
      subtitle: "One-shot: runs pm trim-caches to free app cache files now. Frees storage, not RAM. Apps rebuild their cache when needed.",
      minutes: 0,
      on: false,
      cmd: "pm trim-caches 999999999999",
      icon: ICON.trash,
    },
  ];

  const FLOATING = [
    {
      id: "ffspeed",
      title: "Faster CPU response",
      subtitle: "Floating feature flags: High performance mode and enhanced CPU responsiveness. Needs root and a reboot. Uses more battery.",
      minutes: 0,
      on: false,
      cmd: "floating_feature.xml: SEC_FLOATING_FEATURE_COMMON_SUPPORT_HIGH_PERFORMANCE_MODE = TRUE",
      icon: ICON.bolt,
    },
    {
      id: "ffsmooth",
      title: "Smoother interface",
      subtitle: "Floating feature flags: flagship launcher animations, smooth scroll and clearer 3D transitions. Needs root and a reboot. Uses more GPU work.",
      minutes: 0,
      on: false,
      cmd: "floating_feature.xml: SEC_FLOATING_FEATURE_FRAMEWORK_SUPPORT_SMOOTH_SCROLL = TRUE",
      icon: ICON.gauge,
    },
    {
      id: "ffbattery",
      title: "Battery and clean flags",
      subtitle: "Floating feature flags: turns on the Ultra power saving option and turns off Samsung marketing info and Smart Switch support. It keeps screen blur and transparency on. Needs root and a reboot.",
      minutes: 40,
      on: false,
      cmd: "floating_feature.xml: SEC_FLOATING_FEATURE_COMMON_SUPPORT_ULTRA_POWER_SAVING = TRUE; ...",
      icon: ICON.chip,
    },
  ];

  const A23 = [
    {
      id: "a23big",
      title: "Boost the big CPU cores",
      subtitle: "A23 4G: sets the Cortex-A73 cluster (up to 2.4 GHz) to the performance governor. Apps and games open faster. Uses more battery. Do not mix it with the conservative governor switch.",
      minutes: 0,
      on: false,
      cmd: "echo performance > /sys/devices/system/cpu/cpufreq/policy<big>/scaling_governor",
      icon: ICON.gauge,
    },
    {
      id: "hz90",
      title: "Lock the screen to 90 Hz",
      subtitle: "A23 4G: the screen is 90 Hz. This keeps it at 90 Hz all the time, so motion is smooth. Uses a bit more battery. Only use it on a phone with a 90 Hz screen.",
      minutes: 0,
      on: false,
      cmd: "settings put system peak_refresh_rate 90.0; settings put system min_refresh_rate 90.0",
      icon: ICON.phone,
    },
    {
      id: "iosched",
      title: "Faster storage scheduler",
      subtitle: "Sets the storage I/O scheduler (deadline) for the internal storage, the eMMC chip on the A23 4G. Apps load and files save with less delay.",
      minutes: 0,
      on: false,
      cmd: "echo deadline > /sys/block/mmcblk0/queue/scheduler",
      icon: ICON.disk,
    },
    {
      id: "cache",
      title: "Keep files in RAM cache",
      subtitle: "Lowers vm.vfs_cache_pressure to 50. The phone keeps folder and file data in RAM longer, so apps open faster.",
      minutes: 0,
      on: false,
      cmd: "echo 50 > /proc/sys/vm/vfs_cache_pressure",
      icon: ICON.chip,
    },
    {
      id: "tcp",
      title: "Faster network control",
      subtitle: "Sets tcp_congestion_control to bbr or westwood, if the kernel has it. Downloads and video calls can get faster. The switch stays off if the kernel has neither.",
      minutes: 0,
      on: false,
      cmd: "echo bbr > /proc/sys/net/ipv4/tcp_congestion_control",
      icon: ICON.wifi,
    },
  ];

  const ALL = [...SETTINGS, ...ROOT, ...SYSTEM, ...PERF, ...A23, ...FLOATING];
  // Pairs that change the same phone setting. Turn one on, the other goes off.
  const MUTEX = { anim: "noanim", noanim: "anim", hz60: "hz90", hz90: "hz60" };
  const state = {};

  const $ = (id) => document.getElementById(id);
  const optionsEl = $("options");
  const rootEl = $("rootOptions");
  const sysEl = $("systemOptions");
  const perfEl = $("perfOptions");
  const a23El = $("a23Options");
  const floatingEl = $("floatingOptions");
  const ringEl = $("ringProgress");
  const durationEl = $("duration");
  const gainChip = $("gainChip");
  const gainText = $("gainText");
  const percentEl = $("percent");
  const noteEl = $("durationNote");
  const tipEl = $("tipText");
  const darkChip = $("darkChip");
  const brightChip = $("brightChip");
  const toastEl = $("toast");
  const bridgeText = $("bridgeText");
  const bridgeBar = $("bridgeBar");
  const autoListEl = $("autoList");
  const autoBtn = $("autoBtn");
  const autoStateEl = $("autoState");
  const autoState = {};
  const debloatListEl = $("debloatList");
  const debloatBtn = $("debloatBtn");
  const debloatRestoreBtn = $("debloatRestoreBtn");
  const debloatStateEl = $("debloatState");
  const debloatState = {};

  let bridge = false;
  let toastTimer = null;

  // ---------- root bridge (KernelSU / WebUI X / MMRL / APatch) ----------
  // These managers inject window.ksu.exec, which runs a command as root.
  // The same call can work in three ways:
  //   1. callback: ksu.exec(cmd, "fnName") calls window[fnName](code, stdout, stderr).
  //      This gives the full stdout and the exit code.
  //   2. sync:     ksu.exec(cmd) returns the output string or an object.
  //      KernelSU sync exec returns only the LAST line of output.
  //   3. promise:  ksu.exec(cmd) returns a Promise of the output.
  // The code tries the callback style first. If none answers, it shows a clear error.

  const HINT = "Open this page from WebUI X, MMRL, KernelSU or APatch and give it root permission.";
  const CALL_TIMEOUT = 15000;

  let bridgeObj = null; // object with a working exec(cmd, ...)
  let bridgeErr = "";   // why the bridge does not work (shown to the user)

  function findBridge() {
    if (window.ksu && typeof window.ksu.exec === "function") {
      return { name: "ksu", exec: window.ksu.exec.bind(window.ksu) };
    }
    if (window.webui && typeof window.webui.exec === "function") {
      return { name: "webui", exec: window.webui.exec.bind(window.webui) };
    }
    if (window.KernelSU && typeof window.KernelSU.exec === "function") {
      return { name: "KernelSU", exec: window.KernelSU.exec.bind(window.KernelSU) };
    }
    if (window.kernelsu && typeof window.kernelsu.exec === "function") {
      return { name: "kernelsu", exec: window.kernelsu.exec.bind(window.kernelsu) };
    }
    return null;
  }

  // KernelSU also ships a promise-based module you can import by name.
  async function detectBridge() {
    const b = findBridge();
    if (b) return b;
    try {
      const mod = await import("kernelsu");
      if (mod && typeof mod.exec === "function") {
        return { name: "kernelsu-module", exec: (cmd) => mod.exec(cmd) };
      }
    } catch (e) {
      // Not running inside KernelSU. Ignore.
    }
    return null;
  }

  function errText(e) {
    let msg = "";
    if (e && typeof e.message === "string") msg = e.message;
    else if (typeof e === "string") msg = e;
    else if (e && typeof e.toString === "function") msg = String(e);
    if (/permission/i.test(msg)) {
      return "Root permission is missing. " + HINT + " (" + msg + ")";
    }
    return msg || "Unknown root bridge error";
  }

  // Read the output from a sync return value. Return null if the value is
  // not usable (for example undefined), so the code tries the next style.
  function toOut(r) {
    if (typeof r === "string") return r;
    if (r && typeof r.stdout === "string") {
      if (r.errno) return "ERR " + (r.stderr || r.stdout || "exit code " + r.errno);
      return r.stdout;
    }
    if (r && typeof r.result === "string") return r.result;
    if (r && typeof r.errno === "number") {
      return r.errno ? "ERR " + (r.stderr || r.errmsg || "exit code " + r.errno) : "";
    }
    if (r && typeof r.errmsg === "string" && r.errno) return "ERR " + r.errmsg;
    return null;
  }

  function rawRun(cmd) {
    return new Promise((resolve) => {
      let done = false;
      let timer = null;
      let fallbackTimer = null;
      let cbName = "";
      const clearCb = () => {
        if (!cbName) return;
        try { delete window[cbName]; } catch (e) { window[cbName] = undefined; }
        cbName = "";
      };
      const finish = (out) => {
        if (done) return;
        done = true;
        clearTimeout(timer);
        clearTimeout(fallbackTimer);
        clearCb();
        resolve(String(out == null ? "" : out));
      };
      timer = setTimeout(() => {
        finish("ERR root gave no answer after " + (CALL_TIMEOUT / 1000) + "s. " + HINT);
      }, CALL_TIMEOUT);

      // Callback style: the manager calls this global function with
      // (exitCode, stdout, stderr).
      cbName = "__bld_cb_" + Date.now() + "_" + Math.floor(Math.random() * 1e6);
      window[cbName] = (code, out, err) => {
        if (code) {
          const msg = String(err || out || "exit code " + code).trim();
          finish(/^ERR\b/m.test(msg) ? msg : "ERR " + msg);
        } else {
          finish(out || "");
        }
      };

      const settle = (r) => {
        if (r && typeof r.then === "function") {
          r.then(settle, (e) => finish("ERR " + errText(e)));
          return true;
        }
        const out = toOut(r);
        if (out === null) return false;
        finish(out);
        return true;
      };

      // 1. Callback style: exec(cmd, callbackName). Real managers return
      //    null here and call the callback later with the full stdout.
      let accepted = false;
      try {
        if (settle(bridgeObj.exec(cmd, cbName))) return;
        accepted = true;
      } catch (e) {
        // Some bridges want an options argument before the callback name.
        try {
          if (settle(bridgeObj.exec(cmd, "{}", cbName))) return;
          accepted = true;
        } catch (e2) {
          // Callback style is not supported. Use the sync style below.
        }
      }

      // 2. Sync style: exec(cmd). A bridge that returns the full output works
      //    here. KernelSU returns only the last line, so try it only when the
      //    callback style was refused, or after a short wait.
      const trySync = () => {
        if (done) return;
        try {
          if (settle(bridgeObj.exec(cmd))) return;
        } catch (e) {
          // Keep waiting for the callback. The main timer shows the error.
        }
      };
      if (!accepted) trySync();
      else fallbackTimer = setTimeout(trySync, 6000);
    });
  }

  async function run(cmd) {
    if (!bridgeObj) return { out: "ERR " + (bridgeErr || HINT), ok: false };
    let out = "";
    try {
      out = await rawRun(cmd);
    } catch (e) {
      out = "ERR " + errText(e);
    }
    out = String(out || "").trim();
    return { out, ok: /(^|\r?\n)OK\b/.test(out) };
  }

  function runTweak(id, want) {
    return run(modCmd(`${want ? "on" : "off"} ${id}`));
  }

  async function loadState() {
    const r = await run(modCmd("list"));
    if (!r.ok) return r;
    r.out.split("\n").forEach((line) => {
      const m = line.trim().match(/^([a-z0-9]+)=(on|off)$/);
      if (m) state[m[1]] = m[2] === "on";
    });
    return r;
  }

  function errorText(r) {
    const m = r.out.match(/ERR\s+([^\r\n]+)/);
    if (m) return m[1].trim();
    // No ERR line: show the first line the phone sent, not a generic text.
    const line = String(r.out || "")
      .split(/\r?\n/)
      .map((s) => s.trim())
      .filter(Boolean)[0];
    return line ? line.slice(0, 160) : "Tweak failed (root sent an empty answer)";
  }

  // ---------- helpers ----------

  function fmt(mins) {
    const h = Math.floor(mins / 60);
    const m = Math.round(mins % 60);
    return h > 0 ? `${h}h ${String(m).padStart(2, "0")}m` : `${m}m`;
  }

  function sumMinutes(list) {
    return list.reduce((sum, o) => sum + (state[o.id] ? o.minutes : 0), 0);
  }

  function extraMinutes() {
    return (
      sumMinutes(SETTINGS) +
      sumMinutes(ROOT) +
      sumMinutes(SYSTEM) +
      sumMinutes(PERF) +
      sumMinutes(A23) +
      sumMinutes(FLOATING)
    );
  }

  function ping(msg) {
    toastEl.textContent = msg;
    toastEl.classList.add("show");
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => toastEl.classList.remove("show"), 1600);
  }

  function copyCmd(cmd) {
    const done = () => ping("Command copied");
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(cmd).then(done, () => ping("Copy failed. Select the text."));
    } else {
      ping("Copy failed. Select the text.");
    }
  }

  // Apply one tweak. The phone must confirm it first. If there is no root
  // bridge, nothing changes on the phone and the switch goes back.
  async function setTweak(opt, want, sw, li) {
    if (!bridge) {
      if (sw) sw.checked = !want;
      ping(bridgeErr || ("No root bridge. " + HINT));
      return false;
    }
    if (sw) sw.disabled = true;
    let r;
    try {
      r = await runTweak(opt.id, want);
    } finally {
      if (sw) sw.disabled = false;
    }
    if (!r.ok) {
      if (sw) sw.checked = !want;
      ping(errorText(r));
      return false;
    }
    state[opt.id] = want;
    if (sw) sw.checked = want;
    if (li) li.classList.toggle("on", want);
    return true;
  }

  // ---------- rendering ----------

  function buildList(items, listEl, kind) {
    listEl.innerHTML = "";
    items.forEach((opt) => {
      const li = document.createElement("li");
      li.className = "option" + (kind === "set" ? "" : " " + kind) + (state[opt.id] ? " on" : "");
      li.dataset.id = opt.id;

      const icon = document.createElement("span");
      icon.className = "opt-icon";
      icon.innerHTML = `<svg viewBox="0 0 24 24" width="22" height="22"><path fill="currentColor" d="${opt.icon}"/></svg>`;

      const text = document.createElement("span");
      text.className = "opt-text";
      text.innerHTML = `<span class="opt-title">${opt.title}</span><span class="opt-sub">${opt.subtitle}</span>`;

      const cmd = document.createElement("code");
      cmd.className = "opt-cmd";
      cmd.textContent = "$ " + opt.cmd;
      cmd.title = "Copy command";
      cmd.setAttribute("role", "button");
      cmd.tabIndex = 0;
      cmd.addEventListener("click", () => copyCmd(opt.cmd));
      cmd.addEventListener("keydown", (e) => {
        if (e.key === "Enter" || e.key === " ") {
          e.preventDefault();
          copyCmd(opt.cmd);
        }
      });
      text.appendChild(cmd);

      const gain = document.createElement("span");
      gain.className = "opt-gain";
      gain.textContent = opt.gain || (opt.minutes > 0 ? `+${fmt(opt.minutes)}` : "Fast");

      const sw = document.createElement("input");
      sw.type = "checkbox";
      sw.className = "switch";
      sw.checked = !!state[opt.id];
      sw.setAttribute("aria-label", opt.title);
      sw.addEventListener("change", async () => {
        const want = sw.checked;
        if (!(await setTweak(opt, want, sw, li))) return;
        if (opt.id === "dark") syncChips();
        if (MUTEX[opt.id] && want) {
          state[MUTEX[opt.id]] = false;
          rebuild();
        }
        render(true);
        ping(want ? `${opt.title} on` : `${opt.title} off`);
      });

      li.append(icon, text, gain, sw);
      listEl.appendChild(li);
    });
  }

  const CHECK_PATH = "M9 16.2 4.8 12l-1.4 1.4L9 19 21 7l-1.4-1.4L9 16.2z";

  function buildAuto() {
    autoListEl.innerHTML = "";
    AUTO_META.forEach((item) => {
      const li = document.createElement("li");
      const on = !!autoState[item.key];
      li.className = "auto-item" + (on ? " on" : "");
      const check = document.createElement("span");
      check.className = "auto-check";
      check.innerHTML = `<svg viewBox="0 0 24 24" width="20" height="20"><path fill="currentColor" d="${CHECK_PATH}"/></svg>`;
      const text = document.createElement("span");
      text.className = "opt-text";
      text.innerHTML = `<span class="opt-title">${item.title}</span><span class="opt-sub">${item.sub}</span>`;
      li.append(check, text);
      autoListEl.appendChild(li);
    });
    const active = AUTO_META.filter((item) => autoState[item.key]).length;
    autoStateEl.textContent = `${active} of ${AUTO_META.length} active`;
  }

  // Ask the phone which automatic optimizations are active now.
  async function loadAuto() {
    if (!bridge) {
      buildAuto();
      autoStateEl.textContent = "Needs root";
      return;
    }
    const r = await run(autoCmd("status"));
    if (!r.ok) {
      buildAuto();
      autoStateEl.textContent = errorText(r);
      return;
    }
    r.out.split(/\r?\n/).forEach((line) => {
      const m = line.trim().match(/^([a-z]+)=([01])$/);
      if (m) autoState[m[1]] = m[2] === "1";
    });
    buildAuto();
  }

  autoBtn.addEventListener("click", async () => {
    if (!bridge) {
      ping(bridgeErr || ("No root bridge. " + HINT));
      return;
    }
    autoBtn.disabled = true;
    try {
      const r = await run(autoCmd("apply"));
      if (!r.ok) {
        ping(errorText(r));
        return;
      }
      await loadAuto();
      ping("System optimized");
    } finally {
      autoBtn.disabled = false;
    }
  });

  // Debloat card: show which packages were removed and let the user apply
  // or restore them.
  function buildDebloat() {
    debloatListEl.innerHTML = "";
    DEBLOAT_META.forEach((item) => {
      const li = document.createElement("li");
      const on = !!debloatState[item.pkg];
      li.className = "auto-item" + (on ? " on" : "");
      const check = document.createElement("span");
      check.className = "auto-check";
      check.innerHTML = `<svg viewBox="0 0 24 24" width="20" height="20"><path fill="currentColor" d="${CHECK_PATH}"/></svg>`;
      const text = document.createElement("span");
      text.className = "opt-text";
      text.innerHTML = `<span class="opt-title">${item.title}</span><span class="opt-sub">${item.sub}</span>`;
      li.append(check, text);
      debloatListEl.appendChild(li);
    });
    const active = DEBLOAT_META.filter((item) => debloatState[item.pkg]).length;
    debloatStateEl.textContent = `${active} of ${DEBLOAT_META.length} done`;
  }

  async function loadDebloat() {
    if (!bridge) {
      buildDebloat();
      debloatStateEl.textContent = "Needs root";
      return;
    }
    const r = await run(debloatCmd("status"));
    if (!r.ok) {
      buildDebloat();
      debloatStateEl.textContent = errorText(r);
      return;
    }
    DEBLOAT_META.forEach((item) => {
      debloatState[item.pkg] = false;
    });
    r.out.split(/\r?\n/).forEach((line) => {
      const m = line.trim().match(/^([A-Za-z0-9_.]+)=([01])$/);
      if (m && m[1] in debloatState) debloatState[m[1]] = m[2] === "1";
    });
    buildDebloat();
  }

  async function debloatAction(args, okMsg) {
    if (!bridge) {
      ping(bridgeErr || ("No root bridge. " + HINT));
      return;
    }
    debloatBtn.disabled = true;
    debloatRestoreBtn.disabled = true;
    try {
      const r = await run(debloatCmd(args));
      if (!r.ok) {
        ping(errorText(r));
        return;
      }
      await loadDebloat();
      ping(okMsg);
    } finally {
      debloatBtn.disabled = false;
      debloatRestoreBtn.disabled = false;
    }
  }

  debloatBtn.addEventListener("click", () => debloatAction("apply", "Debloat applied"));
  debloatRestoreBtn.addEventListener("click", () => debloatAction("revert", "Apps restored"));

  function rebuild() {
    buildList(SETTINGS, optionsEl, "set");
    buildList(ROOT, rootEl, "root");
    buildList(SYSTEM, sysEl, "sys");
    buildList(PERF, perfEl, "perf");
    buildList(A23, a23El, "a23");
    buildList(FLOATING, floatingEl, "ff");
  }

  function syncChips() {
    darkChip.setAttribute("aria-pressed", String(!!state.dark));
    brightChip.setAttribute("aria-pressed", String(!!state.bright));
    document.body.classList.toggle("dark", !!state.dark);
    document.querySelector('meta[name="theme-color"]').setAttribute(
      "content",
      state.dark ? "#0b0c10" : "#f4f4f8"
    );
  }

  function render(pop) {
    const extra = extraMinutes();
    const total = BASE_MINUTES + AUTO_MINUTES + extra;
    const rootGain =
      sumMinutes(ROOT) +
      sumMinutes(SYSTEM) +
      sumMinutes(PERF) +
      sumMinutes(A23) +
      sumMinutes(FLOATING);

    durationEl.textContent = fmt(total);
    gainText.textContent = rootGain > 0
      ? `+${fmt(AUTO_MINUTES + extra)} longer · +${fmt(rootGain)} from root/system`
      : `+${fmt(AUTO_MINUTES + extra)} longer than stock`;

    const pct = Math.min(100, Math.round((total / 1440) * 100));
    percentEl.textContent = pct;
    ringEl.style.strokeDashoffset = String(FULL_RING * (1 - pct / 100));
    noteEl.textContent = pct >= 100 ? "Can last a full day" : "Estimated time left";

    if (pop) {
      gainChip.classList.remove("pop");
      void gainChip.offsetWidth;
      gainChip.classList.add("pop");
    }

    if (state.power) {
      tipEl.textContent = "Power saving mode is on. Turn on Root tweaks for more time.";
    } else if (state.dark || state.bright) {
      tipEl.textContent = "Nice. Turn on Power saving mode to get the biggest gain.";
    } else {
      tipEl.textContent = "Turn on Power saving mode and Dark mode to get the biggest gain.";
    }
  }

  function bindChip(el, id) {
    el.addEventListener("click", async () => {
      const opt = SETTINGS.find((o) => o.id === id);
      const li = optionsEl.querySelector(`[data-id="${id}"]`);
      const sw = li ? li.querySelector(".switch") : null;
      const want = !state[id];
      if (!(await setTweak(opt, want, sw, li))) return;
      syncChips();
      render(true);
      ping(want ? `${opt.title} on` : `${opt.title} off`);
    });
  }

  function showBridgeState() {
    bridgeBar.classList.toggle("off", !bridge);
    bridgeBar.classList.toggle("err", !bridge);
    bridgeText.textContent = bridge
      ? "Root connected. Switches run commands on this phone."
      : bridgeErr || "No root bridge found. This page cannot change your phone.";
  }

  function tick() {
    const now = new Date();
    $("clock").textContent =
      now.getHours() + ":" + String(now.getMinutes()).padStart(2, "0");
  }

  $("resetBtn").addEventListener("click", async () => {
    if (!bridge) {
      ping(bridgeErr || ("No root bridge. " + HINT));
      return;
    }
    const r = await run(modCmd("reset"));
    if (!r.ok) {
      ping(errorText(r));
      return;
    }
    const lr = await loadState();
    if (!lr.ok) {
      ping(errorText(lr));
      return;
    }
    rebuild();
    syncChips();
    render(true);
    ping("Reset to defaults");
  });

  bindChip(darkChip, "dark");
  bindChip(brightChip, "bright");

  // ---------- start ----------
  async function init() {
    bridgeObj = await detectBridge();
    if (bridgeObj) {
      const r = await loadState();
      if (r.ok) {
        bridge = true;
      } else {
        bridge = false;
        const et = errorText(r);
        if (/permission/i.test(et)) {
          bridgeErr = /root permission/i.test(et)
            ? et
            : "Root permission is missing. " + et + ". " + HINT;
        } else {
          bridgeErr =
            "Root bridge found, but the module script failed: " +
            et +
            " Check that the module is installed and reboot.";
        }
      }
    } else {
      bridge = false;
      bridgeErr = "No root bridge found. Nothing on this phone changes here. " + HINT;
    }
    ALL.forEach((o) => {
      if (!(o.id in state)) state[o.id] = !!o.on;
    });

    showBridgeState();
    rebuild();
    syncChips();
    render(false);
    loadAuto();
    loadDebloat();
    tick();
    setInterval(tick, 30000);
  }

  init();
})();
