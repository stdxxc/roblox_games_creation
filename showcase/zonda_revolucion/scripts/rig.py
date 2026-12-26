# Rig: every moving part hangs on an Empty; all controls are custom properties of CTRL_Car. Runs inside build_stage5.py.
# Drivers are simple expressions only, so the file works with Python auto-run switched off.
import json

RIG = collection("Rig", CAR)
ROOT = OB["ZONDA_ROOT"]
sx = lambda p, s: (p[0] * s, p[1], p[2])


def empty(name, M, parent, shape="PLAIN_AXES", size=.05):
    """Empty whose own transform is zero in the closed pose: the rest matrix lives in the parent inverse."""
    o = bpy.data.objects.new(name, None); RIG.objects.link(o)
    o.empty_display_type, o.empty_display_size = shape, size
    M = M if isinstance(M, Matrix) else Matrix.Translation(M)
    o.parent = OB[parent]
    bpy.context.view_layer.update()
    o.matrix_parent_inverse = OB[parent].matrix_world.inverted() @ M
    bpy.context.view_layer.update()
    return o


def frame(p, z, x=(1, 0, 0)):
    z = Vector(z).normalized(); y = z.cross(Vector(x)).normalized(); x = y.cross(z)
    return Matrix.Translation(p) @ Matrix((x, y, z)).transposed().to_4x4()


CTRL = empty("CTRL_Car", (0, 1.32, 1.75), "ZONDA_ROOT", "CIRCLE", .35)
CTRL.show_name = True
PROPS = [  # name, default, min, max, what it does
    ("door_left", 0., 0, 1, "Левая дверь: 0 закрыта, 1 открыта на 62°"),
    ("door_right", 0., 0, 1, "Правая дверь: 0 закрыта, 1 открыта на 62°"),
    ("front_clip", 0., 0, 1, "Передний капот вместе с крыльями: 1 = 50° вперёд"),
    ("rear_clip", 0., 0, 1, "Задний капот вместе с крыльями и антикрылом: 1 = 45° назад"),
    ("steer", 0., -15, 15, "Поворот передних колёс в градусах, плюс = влево. Руль идёт следом, 8:1"),
    ("wheel_roll", 0., -1000, 1000, "Пройденный путь в метрах: крутит все колёса, плюс = вперёд"),
    ("wing_flap", 0., -9, 16, "Закрылок в градусах: -9 = DRS открыт (плоско), 0 = обычное положение, 16 = максимум прижима"),
    ("headlights", 0., 0, 1, "Фары"), ("taillights", 0., 0, 1, "Задние габариты"),
    ("brake_lights", 0., 0, 1, "Стоп-сигналы"), ("display", 0., 0, 1, "Дисплей и светодиоды в салоне")]
for n, d, lo_, hi_, txt in PROPS:
    CTRL[n] = d
    CTRL.id_properties_ui(n).update(min=lo_, max=hi_, soft_min=lo_ if n != "wheel_roll" else -20, soft_max=hi_ if n != "wheel_roll" else 20, default=d, description=txt)
    CTRL.property_overridable_library_set('["%s"]' % n, True)


def drive(target, path, index, expr, *props):
    """expr uses the names of the listed CTRL_Car properties."""
    f = target.driver_add(path, index) if index is not None else target.driver_add(path)
    d = f.driver; d.type = "SCRIPTED"
    for p in props:
        v = d.variables.new(); v.name = p; v.targets[0].id = CTRL; v.targets[0].data_path = '["%s"]' % p
    d.expression = expr
    assert len(expr) < 256 and d.is_simple_expression, expr


# ----------------------------------------------------------------- doors: two-pivot hinges, found by search, clear over the whole travel
A_DOOR, LINK = 62, .060
q = (.9154, .3613, -.0881, .1432, .0207, -.0212)
ax = Vector((q[2], q[3], 1)).normalized(); P0 = Vector((q[0], q[1], .55)); v = Vector((q[4], q[5], 0)); v -= ax * v.dot(ax)
B0 = P0 + v / 2 + ax.cross(v.normalized()) * math.sqrt(LINK ** 2 - v.length_squared / 4) * (-1 if ax.cross(v).y > 0 else 1)
PHI = math.atan2((P0 - B0).cross(P0 + v - B0).dot(ax), (P0 - B0).dot(P0 + v - B0))
for s, L in SIDES:
    prop = "door_left" if s > 0 else "door_right"
    fold = "sin(min(1,%s*%g)*pi/2)*%.6f" % (prop, A_DOOR / 7, PHI * s)
    axs = (ax.x * s, ax.y, ax.z)
    li = empty("Hinge_DoorLink_" + L, frame(sx(B0, s), axs), "Monocoque_JambFront_" + L, "SINGLE_ARROW", .10)
    drive(li, "rotation_euler", 2, fold, prop)
    hi = empty("Hinge_Door_" + L, frame(sx(P0, s), axs), li.name, "SINGLE_ARROW", .14)
    drive(hi, "rotation_euler", 2, "-%.6f*%s-%s" % (math.radians(A_DOOR) * s, prop, fold), prop)
    mw = OB["Door_" + L].matrix_world.copy()
    for c in OB["Door_" + L].children: c["_mw"] = 1
    kids = [(c, c.matrix_world.copy()) for c in OB["Door_" + L].children]
    set_origin(OB["Door_" + L], sx(P0, s)); bpy.context.view_layer.update()
    for c, m in kids: c.matrix_parent_inverse = OB["Door_" + L].matrix_world.inverted(); c.matrix_world = m; del c["_mw"]
    bpy.context.view_layer.update(); under("Door_" + L, hi.name)
    # hardware: fixed bracket on the jamb, folding link, gooseneck bolted to the inside of the door (it has to reach round the edge of the wing)
    M_ = C["Mechanics"]; br, lk, ar, fj, pins = [], [], [], [], []
    dt = dt if s < 0 else bvh(OB["Door_L"])              # the right side is a mirrored copy
    for z, neck in ((.512, ((0, 0), (-12, 2), (-26, 5), (-40, 18), (-54, 32), (-59, 45), (-51, 57), (-37, 70), (-24, 77), (-4, 78), (12, 84), (27.5, 97.5))),
                    (.560, ((0, 0), (-12, .5), (-26, 2), (-40, 13), (-55, 28), (-59.5, 41), (-50, 53), (-37, 66), (-24, 74), (-4, 75), (16, 78), (31.5, 91)))):
        t = (z - .55) / ax.z
        Pz, Bz = P0 + ax * t, B0 + ax * t
        F = frame(Pz, ax); I = F.inverted(); loc = lambda p: np.array((I @ Vector(p)).to_2d())
        up = lambda c, dz: F @ Vector((*c, dz))
        b2 = loc(Bz)

        def strap(name, pts, w0, w1, th, dz, mat, holes):
            """Flat lever of varying half width along a smooth centre line, round eye at the first point."""
            from scipy.interpolate import CubicSpline
            P = np.array(pts, float); k = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
            n = 2 if len(P) == 2 else 60
            Q = CubicSpline(k, P)(np.linspace(0, k[-1], n)) if n > 2 else P
            T = np.gradient(Q, axis=0); T /= np.linalg.norm(T, axis=1)[:, None]; N_ = np.stack([-T[:, 1], T[:, 0]], 1)
            W_ = np.linspace(w0, w1, n)[:, None]; a0 = math.atan2(N_[0, 1], N_[0, 0])
            eye = [tuple(Q[0] + w0 * np.array((math.cos(a0 + e), math.sin(a0 + e)))) for e in np.linspace(0, math.pi, 17)[1:-1]]
            pl = [tuple(x) for x in (Q + N_ * W_)[::-1]] + eye + [tuple(x) for x in Q - N_ * W_]
            return plate(name, pl, th, F @ Matrix.Translation((0, 0, dz)), TMP, mat, [disc_poly(h_, .0042, 20) for h_ in holes], .0006)

        PZ = .0125
        jb = up(b2, PZ); jb = Vector((.880, .4105, jb.z))
        jb.z += (Bz.y - .4105) * ax.y / ax.z                # stay in the hinge plane while going back to the jamb
        br += [strap("_h", (b2, loc(jb)), .0095, .012, .006, PZ, MACH, (b2,)),
               plate("_h", round_poly([(-.022, -.012), (.022, -.012), (.022, .012), (-.022, .012)], .004, 4), .005, basis((.880, .4093, jb.z + .006), (1, 0, 0), (0, 0, 1)), TMP, MACH)]
        fj += [((x_, .4068, jb.z + .006), (0, -1, 0)) for x_ in (.864, .896)]
        lk += [strap("_h", (b2, np.zeros(2)), .0095, .0095, .0035, dz, METAL, (b2, (0, 0))) for dz in (-.0058, .0058)]
        d_ = b2 / np.linalg.norm(b2)
        for dz in (-.0058, .0058): lk.append(lathe("_h", up((0, 0), dz - .00175), up((0, 0), dz + .00175), [(0, .0090), (.0005, .0095), (.0030, .0095), (.0035, .0090)], TMP, METAL, 32))
        for c, top in ((b2, .0175), ((0, 0), .0100)):
            Lp = top + .0100
            lk.append(lathe("_h", up(c, -.0100), up(c, top), [(0, .0045), (.0008, .0062), (.0024, .0062), (.0024, .0040), (Lp - .0020, .0040), (Lp - .0020, .0062), (Lp - .0006, .0062), (Lp, .0045)], TMP, METAL, 24))
        nk = [(x_ * .001, y_ * .001) for x_, y_ in neck]
        e_ = up(nk[-1], 0)
        h = dt.ray_cast(Vector((.86, e_.y, e_.z)), Vector((1, 0, 0)))
        n_ = Vector(h[1]); n_ = n_ if n_.x < 0 else -n_
        pc = Vector((h[0].x, e_.y, e_.z)) + n_ * .0022
        nk[-1] = tuple(loc(pc))
        Mp = basis(pc, (0, 1, 0), (0, 0, 1))
        ar += [strap("_h", nk, .0085, .0065, .007, 0, MACH, ((0, 0),)),
               plate("_h", round_poly([(-.026, -.014), (.026, -.014), (.026, .014), (-.026, .014)], .005, 4), .005, Mp, TMP, MACH)]
        for dy in (-.018, .018): pins.append((pc + Mp.col[0].to_3d() * dy + n_ * .0024, n_))
        if s > 0: SLOTS = (SLOTS if z > .55 else []) + [up((-.043, .053), 0).z]
    for z in SLOTS:                                        # window in the jamb plate for the gooseneck
        boolean(OB["Monocoque_JambFront_" + L], prism("_h", round_poly([(.838, z - .0085), (.930, z - .0085), (.930, z + .0085), (.838, z + .0085)] if s > 0 else [(-.930, z - .0085), (-.838, z - .0085), (-.838, z + .0085), (-.930, z + .0085)], .003, 4), .40, .43, "y", TMP), "DIFFERENCE")
    bolts("Fasteners_DoorHingeJamb_" + L, fj, M_, METAL, .0045, .003); bolts("Fasteners_DoorHingeDoor_" + L, pins, M_, METAL, .0045, .003)
    for n, obs, par in (("DoorHinge_Bracket_", br, "Monocoque_JambFront_"), ("DoorHinge_Link_", lk, "Hinge_DoorLink_"), ("DoorHinge_Arm_", ar, "Door_")):
        o = join(obs, n + L)
        for c in list(o.users_collection): c.objects.unlink(o)
        M_.objects.link(o)
    for n, par in (("DoorHinge_Bracket_", "Monocoque_JambFront_"), ("DoorHinge_Link_", "Hinge_DoorLink_"), ("DoorHinge_Arm_", "Door_"),
                   ("Fasteners_DoorHingeJamb_", "DoorHinge_Bracket_"), ("Fasteners_DoorHingeDoor_", "DoorHinge_Arm_")):
        o = OB[n + L]
        if s < 0:
            for vv in o.data.vertices: vv.co.x = -vv.co.x
            o.data.flip_normals()
        set_origin(o, sx({"J": B0, "D": P0}["J" if "Bracket" in n or "Link" in n or "Jamb" in n else "D"], s)); bpy.context.view_layer.update()
        under(n + L, par + L)
    if s > 0: DOOR = dict(P=list(P0), B=list(B0), ax=list(ax), phi=PHI)
tick("rig: doors")

# ----------------------------------------------------------------- front and rear clips lift as one piece with the wings
A_FRONT, A_REAR = 50, 45
FC = ("FrontHood", "FrontFender_", "FrontInnerPanel_", "FrontDuct", "CanardUpper", "CanardLower", "NoseKeel", "NoseUnderpan")
RCL = ("RearHood", "RearFender", "RearBumper", "RearFascia", "RearRing", "RearPocket", "RearWing_Main", "WingStay", "WingEndplate", "DeckWinglet",
       "CentralFin", "RearInnerPanel", "RearCornerPost", "RearArchLip", "RearFlick", "TailLight", "FenderScoop")
for nm, prop, ang, sg, (py, pz, d0, D, U, t0, t1), pre in (
        ("Hinge_FrontClip", "front_clip", A_FRONT, 1, (-1.033, .1118, -.0208, -.0035, .053, 4.6105, 15.6685), FC),
        ("Hinge_RearClip", "rear_clip", A_REAR, -1, (3.7016, .0896, .0195, .1251, .1022, 2.311, 14.9704), RCL)):
    h = empty(nm, (0, py, pz), "ZONDA_ROOT", "ARROWS", .18)
    drive(h, "rotation_euler", 0, "%.6f*%s" % (sg * math.radians(ang), prop), prop)
    drive(h, "location", 1, "%.4f*sin(min(1,%s*%.6f)*pi/2)+%.4f*smoothstep(%.6f,%.6f,%s)" % (d0, prop, ang / 1.5, D, t0 / ang, t1 / ang, prop), prop)
    drive(h, "location", 2, "%.4f*smoothstep(0,%.6f,%s)" % (U, t1 / ang, prop), prop)
    for o in list(ROOT.children):
        if o.name.startswith(pre): under(o.name, nm)
tick("rig: clips")

# ----------------------------------------------------------------- steering: kingpin through both ball joints (kept vertical so the tyres stay on the ground), rack and tie rods of constant length
UBf, LBf, TOf, TIf = Vector((.742, .012, .466)), Vector((.757, -.006, .170)), Vector((.750, -.150, .318)), Vector((.345, -.200, .305))
KP = Vector((0, 0, 1)); K0 = (UBf + LBf) / 2; K0.z = .322
S_MAX = 15
turn = lambda a: Matrix.Rotation(a, 3, KP) @ (TOf - K0) + K0
LEN = (TOf - TIf).length


def rack(a):
    p = turn(a); d = p - TIf                               # rack shift that keeps the left tie rod length at left wheel angle a
    return d.x - math.sqrt(LEN ** 2 - d.y ** 2 - d.z ** 2)


tab = np.array([(a, rack(math.radians(a))) for a in np.linspace(-32, 32, 129)])
R_MAX = np.interp(S_MAX, tab[:, 0], tab[:, 1]) / 2 - np.interp(-S_MAX, tab[:, 0], tab[:, 1]) / 2      # rack travel for the average of S_MAX degrees
s_ = np.linspace(-S_MAX, S_MAX, 61); la = np.radians(np.interp(s_ / S_MAX * R_MAX, tab[:, 1], tab[:, 0]))
cf = np.linalg.lstsq(np.stack([s_ ** k for k in range(1, 6)], 1), la, rcond=None)[0]
print("rack travel +-%.1f mm, wheels at full left lock %.1f / %.1f deg, fit error %.4f deg" % (
    R_MAX * 1000, math.degrees(la[-1]), -math.degrees(la[0]), np.degrees(np.abs(np.stack([s_ ** k for k in range(1, 6)], 1) @ cf - la)).max()))
rk = empty("Steer_Rack", (0, -.200, .305), "Suspension_F", "SINGLE_ARROW", .08)
drive(rk, "location", 0, "%.8f*steer" % (R_MAX / S_MAX), "steer")
under("SteeringRack", rk.name)
for s, L in SIDES:
    st = empty("Steer_F" + L, frame(sx(K0, s), sx(KP, s)), "ZONDA_ROOT", "SINGLE_ARROW", .22)
    sg = [c * (1 if s > 0 or k % 2 == 0 else -1) for k, c in enumerate(cf)]                   # right wheel = mirrored function
    drive(st, "rotation_euler", 2, "steer*(%.9g+steer*(%.9g+steer*(%.9g+steer*(%.9g+steer*%.9g))))" % tuple(sg), "steer")
    under("Hub_F" + L, st.name)
    tg = empty("Steer_TieRodEnd_" + L, sx(TOf, s), st.name, "SPHERE", .015)
    d = Vector(sx(TOf, s)) - Vector(sx(TIf, s))
    pv = empty("Steer_TieRod_" + L, frame(sx(TIf, s), d.cross(Vector((0, 0, 1))).cross(d), (d.cross(Vector((0, 0, 1))))), rk.name, "ARROWS", .04)
    set_origin(OB["TieRod_" + L], sx(TIf, s)); bpy.context.view_layer.update()
    c = pv.constraints.new("DAMPED_TRACK"); c.target = tg
    y = pv.matrix_world.to_3x3().inverted() @ d.normalized(); c.track_axis = "TRACK_Y" if y.y > 0 else "TRACK_NEGATIVE_Y"
    assert abs(abs(y.y) - 1) < 1e-4, tuple(y)
    bpy.context.view_layer.update(); under("TieRod_" + L, pv.name)
for L in "LR":                                             # liners get room for the turned tyre
    o = OB["WheelWell_F" + L]
    for vv in o.data.vertices:
        w_ = o.matrix_world @ vv.co; r_ = math.hypot(w_.y, w_.z - .322); w_.y += (.012 + .007 * min(1, max(0, (.90 - abs(w_.x)) / .16))) * w_.y / r_
        vv.co = o.matrix_world.inverted() @ w_
    x_ = sorted((SX * v for v in (.862, .96) for SX in ((1,) if L == "L" else (-1,))))       # window for the door hinge
    boolean(o, prism("_h", [(x_[0], .20), (x_[1], .20), (x_[1], .580), (x_[0], .580)], .20, .45, "y", TMP), "DIFFERENCE")
sw = OB["SteeringWheel"].matrix_world.copy()
pw = empty("Steer_Wheel", sw, "SteeringColumn", "CIRCLE", .20)
drive(pw, "rotation_euler", 2, "radians(8*steer)", "steer")
under("SteeringWheel", pw.name)
# coiled lead: its upper end follows the wheel without being twisted flat
cd = OB["SteeringCord"]; a = sw @ Vector((.012, -.060, -.020))
e1 = empty("Steer_CordEnd", a, pw.name, "SPHERE", .01); e2 = empty("Steer_CordHook", a, "ZONDA_ROOT", "SPHERE", .012)
k = e2.constraints.new("COPY_LOCATION"); k.target = e1
g = cd.vertex_groups.new(name="Hook"); g0 = cd.vertex_groups.new(name="Plug")
for vv in cd.data.vertices:
    r = ((cd.matrix_world @ vv.co) - a).length
    w = 1 - min(1, max(0, (r - .015) / .30)); w = w * w * (3 - 2 * w); n = 1 - min(1, max(0, (r - .020) / .035))
    g.add([vv.index], w * (1 - n), "REPLACE"); g0.add([vv.index], n, "REPLACE")
m = cd.modifiers.new("PlugTurns", "HOOK"); m.object = e1; m.vertex_group = "Plug"; m.falloff_type = "NONE"      # the plug itself turns with the wheel
bpy.context.view_layer.update(); m.matrix_inverse = e1.matrix_world.inverted() @ cd.matrix_world
m = cd.modifiers.new("FollowWheel", "HOOK"); m.object = e2; m.vertex_group = "Hook"; m.falloff_type = "NONE"
bpy.context.view_layer.update(); m.matrix_inverse = e2.matrix_world.inverted() @ cd.matrix_world
e3 = empty("Steer_CordSwing", a, "ZONDA_ROOT", "SPHERE", .012)   # and its middle swings round the side of the column
drive(e3, "location", 0, "-0.105*(1-cos(radians(8*steer)))/2", "steer")
g = cd.vertex_groups.new(name="Swing")
for vv in cd.data.vertices:
    w = 1 - min(1, max(0, (((cd.matrix_world @ vv.co) - a).length - .015) / .30)); w = w * w * (3 - 2 * w); g.add([vv.index], 4 * w * (1 - w), "REPLACE")
m = cd.modifiers.new("SwingClear", "HOOK"); m.object = e3; m.vertex_group = "Swing"; m.falloff_type = "NONE"
bpy.context.view_layer.update(); m.matrix_inverse = e3.matrix_world.inverted() @ cd.matrix_world
tick("rig: steering")

# ----------------------------------------------------------------- rolling: calipers stay on the hubs, half shafts turn with the rear wheels
for t in ("FL", "FR", "RL", "RR"):
    r = OB["Hub_" + t].matrix_world.translation.z
    assert OB["Spin_" + t].matrix_basis.is_identity or OB["Spin_" + t].rotation_euler.x == 0
    drive(OB["Spin_" + t], "rotation_euler", 0, "wheel_roll/%.4f" % r, "wheel_roll")
    if t[0] == "R":
        for n in ("DriveShaft_", "DriveJointInner_", "DriveJointOuter_"): under(n + t[1], "Spin_" + t)
drive(OB["RearWing_Flap"], "rotation_euler", 0, "radians(wing_flap)", "wing_flap")

# ----------------------------------------------------------------- lamps and display: own materials so nothing else lights up with them


def emitter(name, src, off, color, expr, *props):
    m = MATS[src].copy(); m.name = name; MATS[name] = m
    b = m.node_tree.nodes["Principled BSDF"]
    c0 = tuple(b.inputs["Base Color"].default_value)
    b.inputs["Base Color"].default_value = (*(c0[i] * off for i in range(3)), 1)
    b.inputs["Emission Color"].default_value = (*(color or c0[:3]), 1)
    f = b.inputs["Emission Strength"].driver_add("default_value"); d = f.driver; d.type = "SCRIPTED"
    for p in props:
        v = d.variables.new(); v.name = p; v.targets[0].id = CTRL; v.targets[0].data_path = '["%s"]' % p
    d.expression = expr; assert d.is_simple_expression
    return m


def swap(ob, src, new):
    o = OB[ob]
    for i, m in enumerate(o.data.materials):
        if m and m.name == src: o.data.materials[i] = new


LENS = emitter("EMIT_Headlight", "BLK_Clear", 1, (1, .96, .88), "35*headlights", "headlights")
TAIL = emitter("EMIT_TailLight", "BLK_Red", 1, (1, .012, .006), "1.2*taillights+5*brake_lights", "taillights", "brake_lights")
UIM = emitter("EMIT_DisplayUI", "BLK_ScreenUI", .03, None, "2.2*display", "display")
SCR = emitter("EMIT_DisplayPanel", "BLK_Screen", 1, (.10, .16, .30), "0.06*display", "display")
LED = {n: emitter("EMIT_Led" + n[4:], n, .12, None, "6*display", "display") for n in ("BLK_ButtonGreen", "BLK_Yellow", "BLK_Red")}
swap("Display_UI", "BLK_ScreenUI", UIM); swap("Display_Screen", "BLK_Screen", SCR)
for n, m in LED.items(): swap("Display_ShiftLights", n, m)
swap("ConsoleBox_ButtonRings", "BLK_ButtonGreen", LED["BLK_ButtonGreen"])
for s, L in SIDES:
    swap("TailLight_" + L, "BLK_Red", TAIL)
    for j in "12":
        n = "Headlight_%s%s" % (L, j)
        swap(n, "BLK_Clear", LENS)
        l = bpy.data.lights.new("Beam_%s%s" % (L, j), "SPOT"); l.spot_size, l.spot_blend, l.shadow_soft_size, l.color = math.radians(38), .6, .022, (1, .96, .88)
        o = bpy.data.objects.new(l.name, l); C["Lights"].objects.link(o)
        g_ = OB["HeadlightGlass_%s%s" % (L, j)]; ys = [(g_.matrix_world @ v.co) for v in g_.data.vertices]
        p = OB[n].matrix_world.translation; h = bvh(g_).ray_cast(p, Vector((0, -1, 0)))
        o.matrix_world = Matrix.Translation((p.x, (h[0].y if h[0] else p.y - .05) - .012, p.z)) @ Vector((0, -1, -.045)).to_track_quat("-Z", "Z").to_matrix().to_4x4()
        bpy.context.view_layer.update(); under(o.name, "HeadlightProjector_%s%s" % (L, j))
        drive(l, "energy", None, "120*headlights", "headlights")
ROOT["rig_info"] = "Все контроллеры: пустышка CTRL_Car, вкладка Object Properties, Custom Properties"
bpy.context.view_layer.update()
tick("rig: done")
