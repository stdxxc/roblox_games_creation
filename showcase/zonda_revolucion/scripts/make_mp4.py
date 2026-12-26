"""Stage 9: PNG sequence -> MP4 (H.264, 24 fps). blender -b --factory-startup -P make_mp4.py -- framesdir out.mp4 [first last]
The frames already carry the AgX look, so the encoder works with the Standard view and does not change the colours."""
import os, sys
import bpy
a = sys.argv[sys.argv.index("--") + 1:]; d, out = os.path.abspath(a[0]), os.path.abspath(a[1]); f0, f1 = (int(a[2]), int(a[3])) if len(a) > 3 else (1, 600)
N = ["%04d.png" % f for f in range(f0, f1 + 1)]; miss = [n for n in N if not os.path.exists(os.path.join(d, n))]
if miss: sys.exit("missing frames: " + ", ".join(miss[:20]))
S = bpy.context.scene; R = S.render; S.display_settings.display_device = "sRGB"; S.view_settings.view_transform, S.view_settings.look = "Standard", "None"; S.view_settings.exposure, S.view_settings.gamma = 0, 1
Q = S.sequence_editor_create(); S.sequencer_colorspace_settings.name = "sRGB"
st = Q.strips.new_image("film", os.path.join(d, N[0]), 1, 1)
for n in N[1:]: st.elements.append(n)
st.frame_final_duration = len(N); st.colorspace_settings.name = "sRGB"
S.frame_start, S.frame_end = 1, len(N); R.fps, R.fps_base = 24, 1; R.resolution_x, R.resolution_y, R.resolution_percentage = 1920, 1080, 100; R.use_sequencer = True
if hasattr(R.image_settings, "media_type"): R.image_settings.media_type = "VIDEO"
R.image_settings.file_format = "FFMPEG"; F = R.ffmpeg; F.format, F.codec, F.constant_rate_factor, F.ffmpeg_preset, F.gopsize, F.audio_codec = "MPEG4", "H264", "HIGH", "GOOD", 24, "NONE"
R.use_file_extension = False; R.filepath = out; bpy.ops.render.render(animation=True); print("MP4", out, os.path.getsize(out), "frames", len(N))
