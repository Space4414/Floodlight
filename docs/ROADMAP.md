# Project Floodlight Roadmap

## Product goals

- 3D, 11-versus-11 association football.
- Two players control opposing teams over a local Wi-Fi network or mobile hotspot.
- No internet connection required for a local match.
- Android 7.0 (API 24) minimum target.
- Android ARMv7 (32-bit) and ARM64 support.
- Designed and profiled for low-memory phones, including 1 GB RAM devices.
- Gameplay feel and ball/player physics take priority over visual detail.
- Match duration is configurable.

## Engine decision

Use **Godot 4.8 stable** with the **Compatibility renderer** as the initial engine baseline. Godot's current system requirements list Android 7.0 for Compatibility exports and 1 GB RAM as the minimum for native exports. The official 4.7 Android download also explicitly provides ARM32 and ARM64 APK variants. We will verify the 4.8 export templates and both target ABIs in CI before treating the Android build matrix as complete.

References:
- https://godotengine.org/download/archive/4.8-stable/
- https://docs.godotengine.org/en/stable/about/system_requirements.html
- https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html

## Milestones

1. **World foundation:** pitch, goals, two placeholder teams, ball physics, broadcast camera.
2. **Player movement:** responsive movement, acceleration, deceleration, turning, stamina.
3. **Ball control:** first touch, dribbling, loose-ball behavior, tackles and contact.
4. **Ball actions:** grounded/lofted/through passes, shooting, spin and trajectory.
5. **Camera and controls:** touch joystick, action buttons, player switching, camera tracking and zoom.
6. **Team AI:** off-ball movement, formations, pressing, defensive shape and goalkeeper behavior.
7. **Local multiplayer:** host-authoritative match simulation, input messages, state snapshots, interpolation and reconnect handling.
8. **Match flow:** kickoff, halves, configurable duration, goals, out-of-play, pause and results.
9. **Device optimization:** profile on real low-end hardware, reduce memory/CPU/GPU costs, and tune scalable settings.

## Performance principles

- Keep player and stadium meshes deliberately low-poly.
- Avoid expensive real-time shadows and post-processing on the baseline profile.
- Prefer simple materials, small textures and baked/static visual detail.
- Use a fixed physics tick and keep network updates separate from render frames.
- Pool transient effects and avoid per-frame allocations in hot gameplay paths.
- Target a stable 30 FPS baseline, with 60 FPS on capable devices where testing confirms it.
- Treat 1 GB RAM as a constraint to measure against, not a performance guarantee.

## Current prototype status

The first scene is a visual/physics foundation only. The 22 player placeholders are not yet controllable, the camera is not yet tracking the ball, and multiplayer is not implemented.
