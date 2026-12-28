"""Frames of the animation. usage: render_anim.py file.blend outdir frames(1,72 or 1-600 or 1-600:2) samples percent"""
import os, sys, bpy, addon_utils
addon_utils.enable("cycles"); f, out, fr, spp, pct = sys.argv[1:6]; bpy.ops.wm.open_mainfile(filepath=os.path.abspath(f)); S = bpy.context.scene; L = []
for q in fr.split(","):
    a, _, s = q.partition(":"); a, _, b = a.partition("-"); L += list(range(int(a), int(b or a) + 1, int(s or 1)))
S.cycles.samples, S.render.resolution_percentage = int(spp), int(float(pct)); S.render.use_persistent_data = True; S.render.use_motion_blur = os.environ.get("BLUR", "1") == "1"
for n in L:
    p = os.path.join(os.path.abspath(out), "%04d.png" % n)
    if os.path.exists(p) and os.environ.get("SKIP") == "1": continue
    S.frame_set(n); S.render.filepath = p; bpy.ops.render.render(write_still=True)
