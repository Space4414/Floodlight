# UE4.27 Porting Checklist

This branch is an experiment, not a replacement for the Godot game.

## Gate 1: Project and assets
- [ ] UE4.27 editor opens `FloodlightUE.uproject` and compiles the C++ module.
- [ ] The CI-generated X Bot FBX contains the expected rig and at least 50 animation takes.
- [ ] UE4 imports the FBX without skeleton warnings or missing animation tracks.
- [ ] Confirm player scale, facing direction, materials and animation root motion settings.

## Gate 2: Device build
- [ ] Package an ARM64 development APK.
- [ ] Package an ARMv7 development APK.
- [ ] Confirm Android 7 installation and launch on the Huawei P9 Lite.
- [ ] Measure CPU/GPU frame time, RAM use and thermal throttling after 10 minutes.

## Gate 3: Gameplay parity
- [ ] Physics-driven ball and contact response.
- [ ] 22 players with the existing formations and teammate/opponent AI.
- [ ] User movement, passing, shooting, tackling and player switching.
- [ ] Goalkeeper behaviour, goal restarts and match clock.
- [ ] LAN/hotspot multiplayer between two phones.

## Migration decision
Do not retire or merge away the Godot prototype unless the Unreal build is demonstrably playable on the target phone and meets the project's Android 7, ARM32/ARM64 and performance requirements.
