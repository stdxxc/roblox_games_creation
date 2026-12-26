"""Stage 9: final frames on the GPU. blender -b zonda_v08_animation.blend -P render_final.py -- outdir frames samples [percent]
frames: 1-600 or 20,140,230. Finished frames are skipped, so the render can be stopped and started again. A file named STOP in outdir ends it after the current frame."""
import os, sys, time
import bpy
a = sys.argv[sys.argv.index("--") + 1:]; out = os.path.abspath(a[0]); spp = int(a[2]); pct = int(a[3]) if len(a) > 3 else 100
os.makedirs(out, exist_ok=True); L = []
for q in a[1].split(","):
    x, _, y = q.partition("-"); L += range(int(x), int(y or x) + 1)
S = bpy.context.scene; C = S.cycles; R = S.render
pr = bpy.context.preferences.addons["cycles"].preferences; dev = "CPU"
for t in ("OPTIX", "CUDA"):
    try:
        pr.compute_device_type = t; pr.refresh_devices() if hasattr(pr, "refresh_devices") else pr.get_devices(); g = [d for d in pr.devices if d.type == t]
        if g:
            for d in pr.devices: d.use = d.type == t
            C.device = "GPU"; dev = t + " " + g[0].name; break
    except Exception as e: print("no", t, e)
R.engine = "CYCLES"; R.resolution_x, R.resolution_y, R.resolution_percentage, R.fps = 1920, 1080, pct, 24
R.use_motion_blur, R.motion_blur_shutter, R.use_persistent_data = True, .5, True
C.samples, C.use_adaptive_sampling, C.adaptive_threshold, C.adaptive_min_samples = spp, True, .012, 48
C.use_animated_seed = True; C.use_denoising, C.denoiser, C.denoising_input_passes, C.denoising_prefilter = True, "OPENIMAGEDENOISE", "RGB_ALBEDO_NORMAL", "ACCURATE"
if hasattr(C, "denoising_use_gpu"): C.denoising_use_gpu = C.device == "GPU"
S.view_settings.view_transform = "AgX"; I = R.image_settings; I.file_format, I.color_mode, I.color_depth, I.compression = "PNG", "RGB", "8", 30
log = open(os.path.join(out, "render.log"), "a", encoding="utf-8")


def say(*x): m = time.strftime("%H:%M:%S ") + " ".join(map(str, x)); print(m, flush=True); log.write(m + "\n"); log.flush()


say("START", dev, "frames", len(L), "samples", spp, "size", R.resolution_x * pct // 100)
done = 0
for f in L:
    if os.path.exists(os.path.join(out, "STOP")): say("STOPPED by file"); break
    p = os.path.join(out, "%04d.png" % f)
    if os.path.exists(p): continue
    t = time.time(); S.frame_set(f); R.filepath = os.path.join(out, "part_%04d.png" % f); bpy.ops.render.render(write_still=True)
    os.replace(R.filepath, p); done += 1; say("frame", f, "%.1f s" % (time.time() - t))
say("END rendered", done)
