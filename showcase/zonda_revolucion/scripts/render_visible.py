"""Stage 9: the same final frames as render_final.py, but in an open Blender window, so the picture can be watched while it renders.
blender -y zonda_v09_final.blend -P render_visible.py -- outdir:frames[:noseal] [outdir:frames ...] samples        (paths with a drive letter are fine)
Finished frames are skipped. Esc in the render window stops it; start the same command again to go on."""
import os, sys, time
import bpy
a = sys.argv[sys.argv.index("--") + 1:]; spp = int(a[-1]); JOBS = []
for q in a[:-1]:
    hide = q.endswith(":noseal"); q = q[:-7] if hide else q; d, r = q.rsplit(":", 1); x, y = map(int, r.split("-")); JOBS.append((os.path.abspath(d), x, y, hide))
PF = bpy.context.preferences; PF.use_preferences_save = False; PF.view.render_display_type = "WINDOW"       # for this window only, the saved settings stay as they are
S = bpy.context.scene; C = S.cycles; R = S.render; pr = PF.addons["cycles"].preferences; dev = "CPU"
for t in ("OPTIX", "CUDA"):
    try:
        pr.compute_device_type = t; pr.refresh_devices() if hasattr(pr, "refresh_devices") else pr.get_devices(); g = [d for d in pr.devices if d.type == t]
        if g:
            for d in pr.devices: d.use = d.type == t
            C.device = "GPU"; dev = t + " " + g[0].name; break
    except Exception as e: print("no", t, e)
R.engine = "CYCLES"; R.resolution_x, R.resolution_y, R.resolution_percentage, R.fps = 1920, 1080, 100, 24
R.use_motion_blur, R.motion_blur_shutter, R.use_persistent_data, R.use_lock_interface = True, .5, True, True
C.samples, C.use_adaptive_sampling, C.adaptive_threshold, C.adaptive_min_samples = spp, True, .012, 48
C.use_animated_seed = True; C.use_denoising, C.denoiser, C.denoising_input_passes, C.denoising_prefilter = True, "OPENIMAGEDENOISE", "RGB_ALBEDO_NORMAL", "ACCURATE"
if hasattr(C, "denoising_use_gpu"): C.denoising_use_gpu = C.device == "GPU"
S.view_settings.view_transform = "AgX"; I = R.image_settings; I.file_format, I.color_mode, I.color_depth, I.compression = "PNG", "RGB", "8", 30
R.use_overwrite, R.use_placeholder, R.use_file_extension = False, False, True
cur, T0 = {"dir": JOBS[0][0]}, [time.time()]


def say(*x):
    m = time.strftime("%H:%M:%S ") + " ".join(map(str, x)); print(m, flush=True); os.makedirs(cur["dir"], exist_ok=True)
    with open(os.path.join(cur["dir"], "render.log"), "a", encoding="utf-8") as f: f.write(m + "\n")


def start():
    while JOBS:
        d, x, y, hide = JOBS.pop(0); left = [f for f in range(x, y + 1) if not os.path.exists(os.path.join(d, "%04d.png" % f))]
        if left: break
    else:
        say("ALL DONE"); return None
    cur["dir"] = d; S.frame_start, S.frame_end = left[0], y; R.filepath = os.path.join(d, "####")
    for o in bpy.data.objects:
        if o.name.startswith("DoorSealTop"): o.hide_render = hide
    say("START in a window", dev, "frames", len(left), "samples", spp); T0[0] = time.time(); w = bpy.context.window_manager.windows[0]
    with bpy.context.temp_override(window=w, screen=w.screen, area=w.screen.areas[0]): say("operator", bpy.ops.render.render("INVOKE_DEFAULT", animation=True))
    return None


def wrote(*_): say("frame", S.frame_current, "%.1f s" % (time.time() - T0[0])); T0[0] = time.time()
def done(*_): say("END of the range"); bpy.app.timers.register(start, first_interval=5)
def stop(*_): say("CANCELLED in the window")


bpy.app.handlers.render_write.append(wrote); bpy.app.handlers.render_complete.append(done); bpy.app.handlers.render_cancel.append(stop)
bpy.app.timers.register(start, first_interval=4)
