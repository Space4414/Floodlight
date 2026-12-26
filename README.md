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

The initial prototype branch contains a 3D pitch, simple goal frames, 22 placeholder players, a physics-driven ball, and an elevated camera. It is a foundation scene, not a playable match yet.

See [the roadmap](docs/ROADMAP.md) for milestones and technical constraints.
