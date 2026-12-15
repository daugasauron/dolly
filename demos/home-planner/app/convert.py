# A 3D file as one GLB, its textures packed in: blender -b --factory-startup --python convert.py --
# IN OUT.glb, IN a glTF, OBJ or FBX file (`models add` brings a person's file this way).
import bpy, sys

source, out = sys.argv[sys.argv.index("--") + 1:][:2]
bpy.ops.wm.read_factory_settings(use_empty=True)
kind = source.lower().rsplit(".", 1)[-1]
if kind in ("gltf", "glb"):
    bpy.ops.import_scene.gltf(filepath=source)
elif kind == "obj":
    bpy.ops.wm.obj_import(filepath=source)
elif kind == "fbx":
    bpy.ops.import_scene.fbx(filepath=source)
else:
    sys.exit(f"convert: {source}: not a glTF, OBJ or FBX file")
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_apply=True, export_yup=True)
print(f"convert: {source} -> {out}")
