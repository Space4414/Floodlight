# UE4.27 Player Asset Conversion

The Unreal branch stores the source player asset in the existing Godot-compatible GLB file:

- Input: `assets/players/floodlight_xbot.glb`
- Converter: `tools/convert_glb_to_ue4_fbx.py`
- Output: `build/ue4-assets/floodlight_xbot.fbx`
- Manifest: `build/ue4-assets/floodlight_xbot.manifest.json`

The GitHub Actions job installs Blender from Ubuntu packages. On Ubuntu 24.04, Blender 4.0.2 uses CPython 3.12, so the workflow stages the matching NumPy 1.26.4 CPython 3.12 wheel in Blender's Python path for the bundled glTF importer.

The converter exports all imported Blender actions as FBX animation takes, disables leaf bones, and avoids animation simplification. The manifest records the number and names of imported actions. The pipeline fails if it finds fewer than 50 actions.

A successful FBX export is only the asset-conversion gate. UE4.27 editor import and animation retarget validation remain separate required checks.
