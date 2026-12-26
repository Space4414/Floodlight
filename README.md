# Project Floodlight ⚽

A mobile-first 3D football game focused on believable football gameplay, responsive controls, and local multiplayer over Wi-Fi or a phone hotspot.

## Goals

- Full 11v11 football.
- Two players, each controlling a complete team with AI support for teammates and goalkeepers.
- Offline local multiplayer. No internet connection required for a hotspot match.
- Android 7.0+ with ARMv7 and ARM64 builds.
- Designed for low-end devices, with 1 GB RAM as an important profiling constraint.
- Customisable match duration.
- Realistic ball movement, passing, shooting, first touch, player movement and physical challenges take priority over graphics.

## Engine

The project uses **Godot 4.8 stable** with the **Compatibility renderer**. This is the intended baseline for older Android devices and OpenGL ES 3.0-class hardware. Device support and performance still require real-device testing.

## Current prototype

The current build is an early single-player match prototype. It includes 22 player bodies, a physics-driven ball, a broadcast camera, a score HUD, basic goalkeeper behavior, ball containment around the pitch, attacking/defending AI foundations, and touch controls. It is not yet a complete football simulation: LAN multiplayer, full match rules, robust passing decisions for AI, player animations, fouls, offsides, substitutions, and polished tactics remain future work.

### Controls

- **Move:** on-screen joystick (or WASD / arrow keys)
- **Pass:** PASS button (or J)
- **Shoot:** SHOOT button (or K)
- **Switch player:** SWITCH button (or Tab)
- **Defending:** PRESS and TACKLE appear when the home side is not in possession.

Controls use landscape layout and rounded-rectangle action buttons. The AI is still being tuned and should be treated as prototype behavior rather than finished match intelligence.

## Android debug APKs

Each successful GitHub Actions run on the development branch produces two separate APK artifacts:

- **Floodlight-ARM64-debug:** for 64-bit ARM Android phones.
- **Floodlight-ARM32-debug:** for 32-bit ARM Android phones.

Open the [Floodlight pull request](https://github.com/Space4414/Floodlight/pull/1), open its latest Actions run, and download the artifact matching your phone. Extract the ZIP and install the APK inside. Do not install both variants at once. The APKs are debug-signed test builds, not Play Store releases. The workflow reuses a cached test signing key so later builds can update the installed test version; the first build using this new signing key may require uninstalling an older prototype first.

See [the roadmap](docs/ROADMAP.md) for milestones and technical constraints.
