import bpy
import json
import sys
from pathlib import Path

# Ubuntu's packaged Blender uses its own Python runtime. Supply a matching
# manylinux CPython wheel from CI rather than assuming system site-packages
# are visible inside Blender.
wheel_site = Path("/tmp/blender-python-deps")
if wheel_site.is_dir():
    sys.path.insert(0, str(wheel_site))

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
if len(args) != 2:
    raise SystemExit("Usage: blender --background --python tools/convert_glb_to_ue4_fbx.py -- input.glb output.fbx")

source = Path(args[0]).resolve()
destination = Path(args[1]).resolve()
destination.parent.mkdir(parents=True, exist_ok=True)

if not source.is_file():
    raise SystemExit("Missing source GLB: " + str(source))

try:
    import numpy  # noqa: F401
except ImportError as error:
    raise SystemExit("Blender's glTF importer requires NumPy in its Python environment: " + str(error))

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(source))

scene_objects = list(bpy.context.scene.objects)
armatures = [obj for obj in scene_objects if obj.type == "ARMATURE"]
meshes = [obj for obj in scene_objects if obj.type == "MESH"]
actions = sorted(list(bpy.data.actions), key=lambda action: action.name)

if not armatures:
    raise SystemExit("GLB import produced no armature.")
if not meshes:
    raise SystemExit("GLB import produced no skinned meshes.")
if len(actions) < 50:
    raise SystemExit("Expected at least 50 Mixamo clips, imported only " + str(len(actions)))

bpy.ops.object.select_all(action="DESELECT")
for obj in armatures + meshes:
    obj.select_set(True)

active_armature = armatures[0]
bpy.context.view_layer.objects.active = active_armature

bpy.ops.export_scene.fbx(
    filepath=str(destination),
    use_selection=True,
    object_types={"ARMATURE", "MESH"},
    apply_unit_scale=True,
    apply_scale_options="FBX_SCALE_UNITS",
    add_leaf_bones=False,
    bake_anim=True,
    bake_anim_use_all_actions=True,
    bake_anim_use_nla_strips=False,
    bake_anim_force_startend_keying=True,
    bake_anim_simplify_factor=0.0,
    use_armature_deform_only=False,
    primary_bone_axis="Y",
    secondary_bone_axis="X",
    axis_forward="-Z",
    axis_up="Y",
)

if not destination.is_file() or destination.stat().st_size < 100000:
    raise SystemExit("FBX export missing or unexpectedly small.")

manifest = {
    "source": source.name,
    "output": destination.name,
    "armature_count": len(armatures),
    "mesh_count": len(meshes),
    "animation_count": len(actions),
    "animations": [action.name for action in actions],
    "export_settings": {
        "all_actions_as_takes": True,
        "leaf_bones": False,
        "simplify_factor": 0.0,
        "axis_forward": "-Z",
        "axis_up": "Y"
    }
}
manifest_path = destination.with_suffix(".manifest.json")
manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")

print("UE4 FBX export complete")
print("Blender Python:", sys.version)
print("Armatures:", len(armatures))
print("Meshes:", len(meshes))
print("Animation actions:", len(actions))
print("FBX bytes:", destination.stat().st_size)
print("Manifest:", manifest_path)
