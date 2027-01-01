# Lidless

A macOS menu bar app that keeps a MacBook running with the lid closed while it sits still and is online. Pick it up and normal sleep comes back.

## Requirements

An Apple silicon MacBook with the built-in motion sensor, macOS 14 or later, and Xcode to build. Developed on an M5 MacBook Pro with macOS 27. Other models are untested. To check yours:

```sh
ioreg -r -c AppleSPUHIDDevice -d1 | grep '"accel"'
```

## Install

```sh
./scripts/build-app.sh --install
```

This builds the app, copies it to `/Applications` and opens it. It offers to start at login the first time. It does not need an administrator password.

## When the Mac is allowed to sleep

Lidless stops holding the Mac awake at the first of these, and starts again after the lid opens. Every rule and threshold is in Settings.

| Rule | Default |
| --- | --- |
| Tilted | more than 5° |
| Shaken | above 0.04 g for about 1.5 seconds |
| Offline | 30 seconds |
| Battery low, off the adapter | below 10% |
| Motion sensor silent | 3 seconds, fixed |

Movement in the first 5 seconds after closing is ignored, so closing the lid does not count.

Letting go means macOS decides. With an external display and power connected, it normally stays awake with the lid closed.

## How it works

- The lid override is `kPMSetClamshellSleepState`, a call to the kernel's power manager. Apple does not document it, and a macOS update could break it.
- The kernel keeps that override after the app dies. A second Lidless process waits for the app to exit, including after a crash, and clears it.
- Motion comes from the `AppleSPUHIDDevice` accelerometer, also undocumented. It is read only while the lid is closed or the Movement settings are open.
- The internet check requests `https://captive.apple.com/hotspot-detect.html` and expects status 200. You can change the address.

## Logs

```sh
log show --last 1h --predicate 'subsystem == "com.mihaibold.lidless"'
```

## Tests

```sh
swift test
```
