# Battery Longer Duration — Magisk module with WebView UI

A Magisk / KernelSU / APatch module that gives One UI 5.1 users a battery and RAM screen with real root tweaks and a WebView UI. Made for the Galaxy A23 4G (SM-A235M/F, Snapdragon 680, Adreno 610, 4 GB RAM).

## What is in the zip

```
module.prop            module info (id: battery_longer_duration)
customize.sh           installer (needs Android 13+)
service.sh             v1.3.15: runs the safe parameter optimizer at boot (no debloat; restores apps removed by older versions)
action.sh              action button: apply the switches you turned on and print state
uninstall.sh           reverts the optimizer, debloat and every saved tweak, then removes the state folder
bin/tweaks.sh          controller: on <id> | off <id> | list | reset | apply-all | revert-all | status
bin/optimize.sh        automatic system optimizer: apply | revert | status (no switches)
bin/debloat.sh         automatic debloat: apply | revert | status (no switches)
bin/maintain.sh        storage trim every 3 days: run | force | status (no switches)
webroot/index.html     WebView UI page (plus styles.css and app.js)
```

State is kept in `/data/adb/battery_longer_duration/state.conf`. Logs go to `tweaks.log` in the same folder.

## Install

1. Run `bash build.sh` to make `dist/battery_longer_duration-v1.3.15.zip`.
2. Flash the zip in the Magisk app (or KernelSU / APatch) and reboot.
3. Open the Web UI from your root manager. Magisk itself has no WebView, so use one of these:
   - the WebUI X or MMRL app (they open `webroot/` of any installed module),
   - KernelSU / KernelSU-Next / APatch, which open the Web UI from the module card.

The UI talks to root through `window.ksu.exec()`, which those managers inject. Without it, the page still opens in a normal browser in preview mode: switches only change the estimate and no command runs.

## Safe optimization at boot since v1.3.13

**v1.3.15** removes automatic debloat. `service.sh` brings back any app that **v1.3.13** and **v1.3.14** removed (if `/data/adb/battery_longer_duration/debloat.done` exists) and does not remove apps again. The debloat card in the UI is manual only. The optimizer now tunes parameters: background scanning off, Wi-Fi suggestion notices off and animations 0.5.

v1.3.13 turned the safe optimizer back on at boot. `service.sh` waits for the phone to finish booting, waits 10 more seconds, then runs:

1. `optimize.sh apply`: turns off background Wi-Fi and Bluetooth scanning, Wi-Fi wake-up scan, nearby device scanning and Wi-Fi suggestion notices, and sets the three animation scales to 0.5 (screens open quicker, CPU stays stock).
2. `debloat.sh revert` only if `debloat.done` exists, to bring back apps removed by older versions. Automatic debloat is gone since v1.3.15.

It never applies the manual switches at boot. CPU speed, RAM, storage, Doze timers, animations and memory values stay at stock values, so the phone stays fast. Both steps stay reversible: **Apply now** runs them at once, **Restore all** brings the apps back, and removing the module puts every saved value back.

On the first boot from an older version (marker `/data/adb/battery_longer_duration/reset_v1312.done` missing), `service.sh` first runs `tweaks.sh revert-all`, `optimize.sh revert` and `debloat.sh revert` one time to put old slow switch values back to stock, then runs the safe optimizer and debloat above. **v1.3.12** did nothing at boot, and **v1.3.11** already removed the slow automatic items and the automatic storage trim.

## Automatic system optimization (v1.3.0, on at boot again since v1.3.13)

The module optimizes the system by itself. `bin/optimize.sh apply` runs at every boot from `service.sh`, and it needs no switch. **v1.3.5** cut the automatic tuning down to items that do not slow the phone. **v1.3.9** removes the CPU ramp and storage queue tuning too, because some phones felt laggy with them. Only background scanning off stays.

- Android runtime: `wifi_scan_always_enabled` = 0, `ble_scan_always_enabled` = 0, `wifi_wakeup_enabled` = 0, `nearby_scanning_enabled` = 0 and `nearby_scanning_permission_allowed` = 0 (no background, wake-up or nearby scanning, so the radios sleep more). Wi-Fi speed, mobile data, notifications and app caching stay stock.
- Animations: v1.3.7 set the three animation scales to 0.5. **v1.3.8** removes this tweak; the stock speed comes back at the next boot or Apply now.
- CPU scheduler: **v1.3.9** no longer sets `schedutil/up_rate_limit_us` or `down_rate_limit_us`. Stock values come back at the next boot or Apply now.
- Storage queue: **v1.3.9** no longer sets `read_ahead_kb`, `iostats` or `add_random`. Stock values come back at the next boot or Apply now.
- Not tuned any more: cached app freezer, app standby, auto-restriction, adaptive battery, mobile data off with Wi-Fi, Wi-Fi power save, short Doze timers (`device_idle_constants`), Samsung CPU boost settings, the cached app pool (`max_cached_processes`), kernel VM values (`swappiness`, `page-cluster`, dirty writeback, `watermark_scale_factor`, `printk`, `sched_autogroup_enabled`, `sched_boost`, `watermark_boost_factor`, `compaction_proactiveness`, `timer_migration`, `sched_migration_cost_ns`), the GPU idle timer and Adreno idler, the TCP congestion control, the CPU ramp limits and the storage read-ahead and I/O flags.

### Light maintenance (v1.3.6, manual only since v1.3.11)

`bin/maintain.sh` still exists for manual use (`force`/`status`), but **v1.3.11** stops `service.sh` from running it in the background every 3 days. `sm fstrim` could make the phone slow while it ran. Use the manual **Trim the storage** switch when you want it. **v1.3.9** already removed `cmd package bg-dexopt-job` (heavy app compile) and `pm trim-caches` (wipes app caches) from that job. The manual switches **Run the app compile job** and **Free app caches** in the UI still exist.

Every old value is saved once in `/data/adb/battery_longer_duration/auto.orig/` and `optimize.sh revert` puts all of them back (v1.3.12 calls it once at first boot, and removal calls it too). A value that the phone does not have is skipped. The Web UI has a **System optimization** card with no switches: it shows each of the 2 items as active or not and has an **Apply now** button that runs `optimize.sh apply` again. **v1.3.11** turns off every manual switch except `dark` and `bright` one time at the first boot (marker `/data/adb/battery_longer_duration/reset_v1311.done`), so old slow switches from older versions stop coming back. It also removes the automatic storage trim. If lag continues after v1.3.11, remove the module; it then does nothing. **v1.3.7** added the half-speed animations item; **v1.3.8** removes it, and the stock animation speed comes back at the next boot or Apply now. v1.3.2 removed the camera tweak. v1.3.3 added the Snapdragon 680 auto tuning. Some users found the phone slower after v1.3.3, so v1.3.4 put the CPU boost, cached app pool, storage scheduler and boost kernel values back to stock. Other users found the phone slower since v1.3.0, so **v1.3.5** puts every remaining automatic value back to stock too (app freezer, standby, auto-restriction, adaptive battery, Doze timers, mobile data off with Wi-Fi, Wi-Fi power save, kernel VM, GPU sleep, TCP). **v1.3.9** puts the CPU ramp limits and the storage queue values back to stock and removes the heavy maintenance jobs. The old saved values are restored and removed from `auto.orig` at the next boot or Apply now, so no reinstall is needed. The automatic baseline is applied again at the next boot (safe items only, since v1.3.13).

## Default switches (v1.3.15, manual only)

All switches are off by default, and none run at boot. The **Reset** button in the UI turns every switch off and puts old values back. v1.3.12 turns off every old switch once at the first boot after the update (including Dark mode and Adaptive brightness) and puts the stock values back. You can turn any of them on in the UI; they then run once, when you tap them.

## Manual debloat (automatic only in v1.3.0–v1.3.14, manual since v1.3.15)

`bin/debloat.sh apply` runs only when you tap **Apply now** in the UI (automatic in v1.3.13 and v1.3.14, manual since v1.3.15). It works on user 0 only, so the APK stays in the read-only system image and every app comes back. It removes (with `pm uninstall -k --user 0`) only safe preinstalled extras:

- Carrier app installers: `com.aura.oobe.samsung`, `com.aura.oobe.samsung.gl`, `android.autoinstalls.config.samsung`.
- Samsung extras: Samsung Free (`com.samsung.android.app.spage`), Bixby Voice / wake word / service / Vision (`com.samsung.android.bixby.agent`, `.wakeup`, `.service`, `com.samsung.android.bixbyvision.framework`, `com.samsung.android.visionintelligence`), Samsung Tips (`com.samsung.android.app.tips`), Samsung Members (`com.samsung.android.voc`), My Galaxy (`com.mygalaxy`), Knox analytics uploader (`com.samsung.android.knox.analytics.uploader`), Samsung Shop (`com.samsung.ecomm.global`), Galaxy Wearable stub (`com.samsung.android.app.watchmanagerstub`), carrier Chrome bookmarks (`com.sec.android.app.chromecustomizations`), preloaded OneDrive (`com.microsoft.skydrive`).
- New in v1.3.6, Samsung background extras: AR Zone / Emoji / stickers (`com.samsung.android.arzone`, `.aremoji`, `.aremojieditor`, `.stickercenter`), SmartThings (`com.samsung.android.oneconnect`), Game Launcher / Game Booster / Game Optimizing Service (`com.samsung.android.game.gamehome`, `.gametools`, `.gos`), Customization Service (`com.samsung.android.rubin.app`), Beacon manager (`com.samsung.android.beaconmanager`).
- New in v1.3.6, Google background extras: Google feedback (`com.google.android.feedback`), one-time setup (`com.google.android.onetimeinitializer`), partner setup (`com.google.android.partnersetup`), preloaded Google TV / Play Movies (`com.google.android.videos`).
- New in v1.3.7: Smart Switch helper (`com.samsung.android.smartswitchassistant`), SmartThings geofence (`com.samsung.android.ipsgeofence`) and Digital Wellbeing (`com.google.android.apps.wellbeing`).
- New in v1.3.14, lighter Samsung extras: Samsung Digital Wellbeing (`com.samsung.android.wellbeing`), Samsung Cloud (`com.samsung.android.scloud`), Mate agent (`com.samsung.android.mateagent`) and Smart View screen cast (`com.samsung.android.smartmirroring`). Samsung Cloud backup stops working; Google backup still works. Smart View stops working; **Restore all** brings both back.
- Disabled (not removed): Samsung DQA error reports (`com.samsung.android.dqagent`), Samsung diagnostics (`com.sec.android.diagmonagent`) and the McAfee device security scan (`com.samsung.android.sm.devicesecurity`). Samsung diagnostics and the security scan are new in v1.3.7.

Calls, SMS, mobile data, IMS/VoLTE, camera, fingerprint, Galaxy Store, Play Store, One UI Home, Samsung Keyboard, Device care and the Samsung/Google accounts are never touched. Apps you installed from the Play Store are not in the list. Every change is saved in `/data/adb/battery_longer_duration/debloat.done`. **Restore all** in the UI (or `bin/debloat.sh revert`, or removing the module) runs `cmd package install-existing --user 0` for removed apps and `pm enable` for disabled ones. Apps that the phone does not have are skipped. The UI has an **Automatic debloat** card that lists each package and whether it is done.

## Tweaks

Normal settings (runnable without root): Power saving mode, Adaptive battery, App standby with app auto-restriction (`app_standby_enabled` + `app_auto_restriction_enabled`), Dark mode (`cmd uimode night`), Adaptive brightness, Reduce animations.

Battery extras (v1.0.8, in System tweaks): `doze` sets short Android Doze timers (`device_idle_constants`), `gmsbg` blocks Google Play Services background runs (`appops`), `freezer` sets `cached_apps_freezer` to `enabled`, `screenoff` sets the screen timeout to 15 seconds, `dataon` sets `mobile_data_always_on` to 0, and `trim` runs `sm fstrim` once in the background (Performance tweaks). The old Doze values, screen timeout and app op are saved and restored when the switch goes off. `gmsbg` can delay push notifications.

Battery pack (v1.1.0, in System tweaks): `battprotect` turns on Samsung Protect battery (`protect_battery` = 1), which stops charging at 85% to slow battery aging (it does not add runtime on one charge). `deepsleep` puts a list of heavy social, video and shopping apps (Facebook, Instagram, TikTok, Snapchat, X, YouTube, Photos, Chrome, shopping apps and more) into the restricted standby bucket and blocks their background runs. `gmsdoze` takes Google Play Services and the Play Store out of the Doze whitelist and restricts the Play Store (the Universal GMS Doze idea). `datasaver` turns on Android Data Saver (`cmd netpolicy set restrict-background true`). `wifisave` sets `wifi_power_save` 1, `wifi_wakeup_enabled` 0 and turns off nearby scanning. `nospeed` sets `enhanced_processing` 0 and `sem_enhanced_cpu_responsiveness` 0, like a light performance profile. `sleep` also sets `app_auto_restriction_enabled` 1. Every switch saves the old value in `/data/adb/battery_longer_duration/<id>.orig` and restores it on off. Heavy-app sleep, GMS Doze, Data Saver and Wi-Fi save can delay notifications.

New in v1.3.10: `thermal` (System tweaks, off by default) turns off thermal throttling. It sets every `/sys/class/thermal/thermal_zone*/mode` it finds to `disabled` and sets the Qualcomm `msm_thermal` limits to 0. Every old value is saved in `/data/adb/battery_longer_duration/thermal.orig` and restored when the switch goes off. Warning: the phone can get hot; heat wears the battery and the phone can shut down by itself. If the phone has no thermal zone control, the switch stays off and shows an error.

New in v1.3.0: `lmk` (System tweaks) tunes Android's Low Memory Killer daemon with `resetprop` (`ro.lmk.kill_heaviest_task` true, `ro.lmk.psi_partial_stall_ms` 120, `ro.lmk.psi_complete_stall_ms` 500, `ro.lmk.kill_timeout_ms` 150) and sends `setprop lmkd.reinit 1` to reload them. It saves the old `ro.lmk.*` values and restores them on off. `netbuff` (Performance tweaks) raises `tcp_rmem`, `tcp_wmem`, `rmem_max` and `wmem_max` for faster downloads and restores them on off. `cachetrim` (Performance tweaks) runs `pm trim-caches` once to free app cache files.

Root tweaks: 60 Hz lock, 75% resolution (`wm size` / `wm density`), remove Bixby / Bixby Wakeup / Samsung Free for user 0 (the short list; the full list is automatic debloat), app compile job, Low RAM flag (`resetprop ro.config.low_ram` — research says it can break UI on runtime change, use it only if you need it), disable Wi-Fi and Bluetooth scanning, batch disk writes, conservative CPU governor, turn off cpu7, cap CPU top speed at 80%, disable Samsung DQA.

Performance tweaks: no animations (`animation_scale` 0), compile all apps for speed (`cmd package compile -m speed -a`), storage read-ahead (`read_ahead_kb` 512), low swap use (`vm.swappiness` 10 — this works against the automatic swappiness 60; use the automatic value on a 4 GB phone), fast GPU governor (Qualcomm), storage trim, bigger network buffers, free app caches.

The camera tweak (`cam60`, 1080p 60 fps) was removed in v1.3.2. The installer deletes its old stock folder and state line. The module never touches the Camera app now.

Floating feature tweaks (`floating_feature.xml`): `ffspeed` turns on High performance mode and enhanced CPU responsiveness, `ffsmooth` turns on flagship launcher animations, smooth scroll and 3D transitions, and `ffbattery` turns on the Ultra power saving option and turns off Samsung marketing info and Smart Switch support. It does not touch screen blur: on One UI 7 the blur flags (`SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_PARTIAL_BLUR` and `SEC_FLOATING_FEATURE_GRAPHICS_SUPPORT_CAPTURED_BLUR`) control system transparency. Old versions set them to `FALSE`; the patcher now sets them back to `TRUE` when they are `FALSE`. The script patches every `floating_feature.xml` it finds (`/system/etc`, `/vendor/etc`, `/product/etc`, `/system_ext/etc`, `/odm/etc`) into the module overlay folder. All active switches share one patched file. The switches need a reboot. The switch off removes the overlay files.

Galaxy A23 4G / Snapdragon 680 tweaks: boost the big CPU cores (Cortex-A73 cluster, `performance` governor), lock the screen to 90 Hz, storage I/O scheduler `deadline`, keep files in RAM cache (`vm.vfs_cache_pressure` 50), faster network control (`tcp_congestion_control` `bbr` or `westwood`). Every sysfs/proc value is saved in `/data/adb/battery_longer_duration/<id>.orig` and restored when the switch goes off.

Each switch runs one command. If a command fails on your phone (for example the kernel has no `conservative` governor or no `cpu7`), the switch goes back and a toast shows the error. Boot, action and uninstall scripts use the same controller, and `tweaks.sh` only applies a tweak when the phone accepts it.

## Transparency on One UI 7

- If blur and transparency in panels, menus and dialogs are off, check Settings > Accessibility > Vision enhancements > Reduce transparency and blur. Turn it off. This is a system setting; the module never changes it.
- The module no longer turns off `PARTIAL_BLUR` or `CAPTURED_BLUR`. Turn any floating feature switch off and on again, then reboot, or just update the module and reboot. The overlay is rebuilt with blur on.

## Notes on One UI 5.1 and the A23 4G

- The A23 4G runs Linux 4.19. Nodes such as `compaction_proactiveness`, `schedutil` rate limits, the Adreno idler or `watermark_scale_factor` can be missing or overwritten by Samsung. A missing node is skipped; the log shows the count of applied items.
- The debloat list is based on community lists (Universal Android Debloater, Android Debloat List, XDA). It was not tested on a real SM-A235M in this project. Restore all brings apps back if something you use disappears.
- zram size, `min_free_kbytes` and RAM Plus are left alone on purpose: wrong values can cause app kills, stutter or boot problems.
- A Magisk module cannot recreate One UI 5.1 firmware, the kernel or the modem. It tunes settings and kernel values that already exist on the phone.
- The battery time numbers in the UI are rough estimates, not measurements. The automatic optimizer and debloat add a rough +2h 30m to the estimate.
- Digital Wellbeing is removed for user 0 in v1.3.7. Screen-time limits stop working until you restore it with **Restore all**. Smart Switch still works when opened; only its background helper is removed.

## Test locally (no phone)

```sh
sh -n module/bin/tweaks.sh
sh -n module/bin/optimize.sh
sh -n module/bin/debloat.sh
sh -n module/bin/maintain.sh
sh -n module/service.sh
sh -n module/action.sh
sh -n module/uninstall.sh
sh -n module/customize.sh
node --check module/webroot/app.js
bash build.sh
```

`bin/tweaks.sh`, `bin/optimize.sh` and `bin/debloat.sh` accept `BLD_DATA=/tmp/dir` to use another state folder, and `tweaks.sh` accepts `BLD_PRIME_CORE=4` to pick the core that the `prime` tweak turns off.

## Notes

- These are root tweaks. A locked bootloader blocks them. Back up your data first.
- Do not run `apply-all` tweaks that your phone does not support; the log will show `FAILED`.
- Reboot after install or before judging battery. Measure with `dumpsys batterystats` or the Battery screen over 2–3 days.
