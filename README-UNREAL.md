# Floodlight Unreal Engine 4.27 Prototype

This is an isolated Unreal Engine experiment. The production Godot prototype remains intact on `prototype/3d-pitch-ball`; this branch does not replace it.

## Engine target

- Unreal Engine **4.27.x**
- Android baseline: Android 7.0 / API 24, subject to the exact UE4.27 toolchain and device validation
- Android architectures: ARMv7 and ARM64
- Initial renderer target: mobile forward rendering, Mobile HDR disabled, 2x MSAA
- Initial performance target: stable 30 FPS on the Huawei P9 Lite (Kirin 650, Mali-T830 MP2, 3 GB RAM); 60 FPS is a stretch target, not assumed

## Current prototype scaffold

The C++ runtime creates:
- a simple pitch surface,
- 22 low-poly placeholder players in two teams,
- a physics-simulated football,
- an elevated broadcast camera.

This is deliberately a first rendering/physics smoke prototype, not yet a playable football match. Player input, team AI, match rules, goal detection, animation state machines, LAN multiplayer, UI and the Mixamo/X Bot import are still pending.

## X Bot and Mixamo asset bridge

The existing Godot project contains `assets/players/floodlight_xbot.glb`. Unreal Engine 4.27 does not provide the same out-of-the-box GLB workflow as Godot. Before importing the production rig, convert the existing GLB or original X Bot FBX plus the 54 animation FBXs into UE4-compatible FBX assets using a verified conversion pipeline. Preserve the source skeleton and validate retargeting before replacing the placeholder players.

Do not silently substitute the current low-poly placeholders for the final player model.

## Build

Open `FloodlightUE.uproject` with Unreal Engine 4.27, allow the C++ project to compile, then use **Platforms > Android** after installing the matching Android SDK/NDK and setting up UE4.27's CodeWorks/toolchain requirements.

The GitHub-hosted Godot workflow cannot compile this project: Unreal Engine binaries are not freely preinstalled on GitHub runners, and Unreal's EULA/licensing and Android toolchain setup require a separate, deliberate CI setup. No Android APK is claimed by this scaffold commit.

## Milestones

1. Compile and launch the UE4.27 scaffold on desktop.
2. Package ARM64 and ARMv7 Android builds.
3. Measure frame time, memory, draw calls and thermal behaviour on the P9 Lite.
4. Import X Bot and all 54 Mixamo clips; verify skeleton, scale, orientation and animation playback.
5. Add player locomotion, ball interaction, AI and match rules.
6. Reassess whether migration is worth continuing against the Godot build.

## Performance guardrails

- No Nanite, Lumen, virtual shadow maps or desktop-only rendering features.
- Keep mobile HDR off initially; use simple materials and static lighting.
- Profile before adding effects. Do not trade away ball physics or core player animations without a measured reason.
