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

The project starts on **Godot 4.8 stable** using the **Compatibility renderer**. This is the intended baseline for older Android devices and OpenGL ES 3.0-class hardware. Device support and performance must still be verified with real builds and real phones.

## Current state

The prototype now has a first playable single-player match foundation: a controllable home-team player, touch joystick, pass/shoot/switch buttons, keyboard fallback for desktop testing, physics-based ball nudges and kicks, basic away-team AI, and a camera that tracks the play. The match is still an early prototype: scoring, match rules, polished animations, full tactical AI, Android export testing, and LAN multiplayer are not implemented yet.

### Prototype controls

- **Move:** on-screen joystick (or WASD / arrow keys)
- **Pass:** PASS button (or J)
- **Shoot:** SHOOT button (or K)
- **Switch player:** SWITCH button (or Tab)

The first build uses a simple chase-and-support AI. It is intended for testing the feel of movement and ball interaction, not realistic match tactics yet.

See [the roadmap](docs/ROADMAP.md) for milestones and technical constraints.


### Android test build

Every successful GitHub Actions run on this development branch exports a debug APK for both ARMv7 and ARM64 Android devices. Open the run linked from the [Floodlight pull request](https://github.com/Space4414/Floodlight/pull/1), then download the `Floodlight-Android-debug` artifact from the run's Artifacts section. Extract the ZIP and install `Floodlight-debug.apk`. This is a debug-signed testing build, not a Play Store release.
