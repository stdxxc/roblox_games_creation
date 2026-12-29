"""Объединяет тело с ножницами, запекает текстуры и сохраняет FBX для Roblox.
python tools/blender/bake.py gardener.blend папка [размер]"""
import json, os, sys
import bpy

blend, out = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
size = int(sys.argv[3]) if len(sys.argv) > 3 else 1024
bpy.ops.wm.open_mainfile(filepath=blend)
s = bpy.context.scene
s.render.engine = "CYCLES"
s.cycles.samples, s.cycles.use_denoising = 12, False
s.render.bake.margin = 6
s.render.bake.use_pass_direct = s.render.bake.use_pass_indirect = False
ob, tool = bpy.data.objects["Body"], bpy.data.objects["Shears"]
for o in bpy.data.objects:
    o.select_set(o in (ob, tool))
bpy.context.view_layer.objects.active = ob
bpy.ops.object.join()
ob.name = "Gardener"
me = ob.data
me.name = "Gardener"
me.uv_layers.new(name="UV")
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.0, scale_to_bounds=False)
bpy.ops.object.mode_set(mode="OBJECT")
# лицу и рукам — больше пикселей, скрытому — меньше
gain = {"burlap": 1.7, "skin": 1.4, "thread": 1.3, "nail": 1.2, "trousers": 0.6, "coat": 0.9, "boot": 0.8}
uv = me.uv_layers.active.data
for f in me.polygons:
    k = gain.get(me.materials[f.material_index].name, 1)
    for i in f.loop_indices:
        uv[i].uv = uv[i].uv * k
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.pack_islands(rotate=True, margin_method="FRACTION", margin=0.0022, scale=True)
bpy.ops.object.mode_set(mode="OBJECT")

imgs = {}
for kind, what in (("Color", "DIFFUSE"), ("Normal", "NORMAL"), ("Roughness", "ROUGHNESS"), ("Metalness", "EMIT")):
    im = bpy.data.images.new(f"Gardener{kind}", size, size, alpha=False)
    im.colorspace_settings.name = "sRGB" if kind == "Color" else "Non-Color"
    imgs[kind] = im
    keep = []
    for m in me.materials:
        q = m.node_tree.nodes.new("ShaderNodeTexImage")
        q.image = im
        m.node_tree.nodes.active = q
        b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs
        v = b["Metallic"].default_value
        keep.append((b, v))
        if kind == "Metalness":
            b["Emission Color"].default_value, b["Emission Strength"].default_value = (v, v, v, 1), 1
        b["Metallic"].default_value = 0  # иначе у металла нет собственного цвета
    bpy.ops.object.bake(type=what, use_clear=True)
    for b, v in keep:
        b["Metallic"].default_value = v
        b["Emission Strength"].default_value = 0
    im.filepath_raw = os.path.join(out, f"Gardener{kind}.png")
    im.file_format = "PNG"
    im.save()
m = bpy.data.materials.new("Gardener")
m.use_nodes = True
t = m.node_tree
b = t.nodes["Principled BSDF"]
for kind, sock in (("Color", "Base Color"), ("Roughness", "Roughness"), ("Metalness", "Metallic"), ("Normal", None)):
    q = t.nodes.new("ShaderNodeTexImage")
    q.image = imgs[kind]
    if sock:
        t.links.new(q.outputs[0], b.inputs[sock])
    else:
        nm = t.nodes.new("ShaderNodeNormalMap")
        t.links.new(q.outputs[0], nm.inputs["Color"])
        t.links.new(nm.outputs[0], b.inputs["Normal"])
me.materials.clear()
me.materials.append(m)
for v in me.vertices:  # Roblox берёт не больше четырёх костей на точку
    assert 1 <= len(v.groups) <= 4 and abs(sum(g.weight for g in v.groups) - 1) < 0.05, len(v.groups)
me.calc_loop_triangles()
assert len(me.loop_triangles) < 20000
print("в одной сетке:", len(me.loop_triangles))
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, "gardener_game.blend"))
arm = bpy.data.objects["Rig"]
for o in bpy.data.objects:
    o.select_set(o in (ob, arm))
bpy.ops.export_scene.fbx(filepath=os.path.join(out, "gardener.fbx"), use_selection=True, object_types={"ARMATURE", "MESH"}, apply_scale_options="FBX_SCALE_UNITS",
    add_leaf_bones=False, bake_anim=False, path_mode="COPY", embed_textures=True, mesh_smooth_type="FACE", use_armature_deform_only=False)
print("fbx", os.path.getsize(os.path.join(out, "gardener.fbx")))
