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

This is deliberately a first rendering/physics smoke prototype, not yet a playable football match. Player input, team AI, match rules, goal detection, animation state machines, LAN multiplayer and UI are still pending.

## X Bot and Mixamo asset bridge

The existing Godot project contains `assets/players/floodlight_xbot.glb`, with the X Bot rig and 54 animation clips. UE4.27 does not provide the same built-in GLB workflow as Godot.

The `xbot-fbx` GitHub Actions job uses Blender in headless mode to convert that GLB into an FBX containing the rig, meshes and animation takes. It also emits an animation manifest and uploads both as the `Floodlight-UE4.27-XBot-FBX` workflow artifact. The conversion is a pipeline step, not yet proof that UE4 has imported and retargeted every clip correctly. That must be verified in the UE4.27 editor before replacing the placeholder players.

Do not silently substitute the current low-poly placeholders for the final player model.

## Build

Open `FloodlightUE.uproject` with Unreal Engine 4.27, allow the C++ project to compile, then use **Platforms > Android** after installing the matching Android SDK/NDK and setting up UE4.27's Android toolchain requirements.

The GitHub-hosted workflow validates the project descriptor and prepares the X Bot FBX asset. It does **not** compile Unreal Engine or produce an Android APK: Unreal Engine binaries are not preinstalled on GitHub runners, and Unreal's EULA/licensing and Android toolchain setup require a separate, deliberate CI setup.

The existing Godot Android APK workflow is excluded from this Unreal-only branch so its artifacts cannot be mistaken for Unreal builds.

## Milestones

1. Validate the UE4.27 C++ scaffold with an actual UE4.27 editor/toolchain.
2. Generate and inspect the X Bot FBX artifact; import the skeleton and all animation takes into UE4.27.
3. Package ARM64 and ARMv7 Android builds.
4. Measure frame time, memory, draw calls and thermal behaviour on the P9 Lite.
5. Add player locomotion, ball interaction, AI and match rules.
6. Reassess whether migration is worth continuing against the Godot build.

## Performance guardrails

- No Nanite, Lumen, virtual shadow maps or desktop-only rendering features.
- Keep Mobile HDR off initially; use simple materials and static lighting.
- Profile before adding effects. Do not trade away ball physics or core player animations without a measured reason.
