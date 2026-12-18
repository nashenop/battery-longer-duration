# Battery Longer Duration — Magisk module with WebView UI

A Magisk / KernelSU / APatch module that gives One UI 5.1 users a battery screen with real root tweaks and a WebView UI.

## What is in the zip

```
module.prop            module info (id: battery_longer_duration)
customize.sh           installer (needs Android 13+)
service.sh             applies saved tweaks at each boot
action.sh              Magisk action button: apply saved tweaks and print state
uninstall.sh           reverts every saved tweak, then removes the state folder
bin/tweaks.sh          controller: on <id> | off <id> | list | reset | apply-all | revert-all | status
webroot/index.html     WebView UI page (plus styles.css and app.js)
```

State is kept in `/data/adb/battery_longer_duration/state.conf`. Logs go to `tweaks.log` in the same folder.

## Install

1. Run `bash build.sh` to make `dist/battery_longer_duration-v1.0.0.zip`.
2. Flash the zip in the Magisk app (or KernelSU / APatch) and reboot.
3. Open the Web UI from your root manager. Magisk itself has no WebView, so use one of these:
   - the WebUI X or MMRL app (they open `webroot/` of any installed module),
   - KernelSU / KernelSU-Next / APatch, which open the Web UI from the module card.

The UI talks to root through `window.ksu.exec()`, which those managers inject. Without it, the page still opens in a normal browser in preview mode: switches only change the estimate and no command runs.

## Tweaks

Normal settings (runnable without root): Power saving mode, Adaptive battery, App standby, Dark mode (`cmd uimode night`), Adaptive brightness, Reduce animations.

Root tweaks: 60 Hz lock, 75% resolution (`wm size` / `wm density`), remove Bixby / Bixby Wakeup / Samsung Free for user 0, app compile job, Low RAM flag (`resetprop ro.config.low_ram`), disable Wi-Fi and Bluetooth scanning, batch disk writes, conservative CPU governor, turn off cpu7, disable Samsung DQA.

Each switch runs one command. If a command fails on your phone (for example the kernel has no `conservative` governor or no `cpu7`), the switch goes back and a toast shows the error. Boot, action and uninstall scripts use the same controller, and `tweaks.sh` only applies a tweak when the phone accepts it.

## Test locally (no phone)

```sh
sh -n module/bin/tweaks.sh
node --check module/webroot/app.js
bash build.sh
```

`bin/tweaks.sh` accepts `BLD_DATA=/tmp/dir` to use another state folder, and `BLD_PRIME_CORE=4` to pick the core that the `prime` tweak turns off.

## Notes

- These are root tweaks. A locked bootloader blocks them. Back up your data first.
- The battery time numbers in the UI are rough estimates, not measurements.
- Do not run `apply-all` tweaks that your phone does not support; the log will show `FAILED`.
