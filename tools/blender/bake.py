"""Запекает материалы в текстуры и сохраняет игровой вариант модели.
python tools/blender/bake.py gardener.blend папка [размер]"""
import os, sys
import bpy

blend, out = sys.argv[1], os.path.abspath(sys.argv[2])
size = int(sys.argv[3]) if len(sys.argv) > 3 else 1024
bpy.ops.wm.open_mainfile(filepath=os.path.abspath(blend))
s = bpy.context.scene
s.render.engine = "CYCLES"
s.cycles.samples, s.cycles.use_denoising = 12, False
s.render.bake.margin = 6
s.render.bake.use_pass_direct = s.render.bake.use_pass_indirect = False
for name, px in (("Body", size), ("Shears", size // 4)):
    ob = bpy.data.objects[name]
    for o in bpy.data.objects:
        o.select_set(o == ob)
    bpy.context.view_layer.objects.active = ob
    me = ob.data
    me.uv_layers.new(name="UV")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.0, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    # лицу и рукам — больше пикселей, скрытому — меньше
    gain = {"burlap": 1.7, "skin": 1.4, "thread": 1.3, "nail": 1.2, "trousers": 0.6, "coat": 0.9, "boot": 0.8, "rope": 1.0}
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
    for kind, what in (("Color", "DIFFUSE"), ("Normal", "NORMAL"), ("Roughness", "ROUGHNESS")):
        im = bpy.data.images.new(f"{name}{kind}", px, px, alpha=False)
        im.colorspace_settings.name = "sRGB" if kind == "Color" else "Non-Color"
        imgs[kind] = im
        metal = []
        for m in me.materials:
            q = m.node_tree.nodes.new("ShaderNodeTexImage")
            q.image = im
            m.node_tree.nodes.active = q
            b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
            metal.append((b, b.inputs["Metallic"].default_value))
            b.inputs["Metallic"].default_value = 0  # иначе у металла нет собственного цвета
        bpy.ops.object.bake(type=what, use_clear=True)
        for b, v in metal:
            b.inputs["Metallic"].default_value = v
        im.filepath_raw = os.path.join(out, f"{name}{kind}.png")
        im.file_format = "PNG"
        im.save()
    m = bpy.data.materials.new(name + "Game")
    m.use_nodes = True
    t = m.node_tree
    b = t.nodes["Principled BSDF"]
    for kind, sock in (("Color", "Base Color"), ("Roughness", "Roughness"), ("Normal", None)):
        q = t.nodes.new("ShaderNodeTexImage")
        q.image = imgs[kind]
        if sock:
            t.links.new(q.outputs[0], b.inputs[sock])
        else:
            nm = t.nodes.new("ShaderNodeNormalMap")
            t.links.new(q.outputs[0], nm.inputs["Color"])
            t.links.new(nm.outputs[0], b.inputs["Normal"])
    if name == "Shears":
        b.inputs["Metallic"].default_value = 0.6
    me.materials.clear()
    me.materials.append(m)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, "gardener_game.blend"))
