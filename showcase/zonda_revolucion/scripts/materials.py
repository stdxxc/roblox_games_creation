"""Stage 6 materials. Everything is procedural (no image files), scales are in metres."""
import bpy

TOW = .0020                                              # 3K tow, 2.0 mm wide: the 2x2 pattern repeats every 8 mm


class X:
    """A node socket with arithmetic, so shader maths reads like maths."""
    def __init__(s, t, k): s.t, s.k = t, k

    def _m(s, op, *a, clamp=False):
        n = s.t.nodes.new("ShaderNodeMath"); n.operation = op; n.use_clamp = clamp
        for i, v in enumerate((s,) + a): link(s.t, v, n.inputs[i])
        return X(s.t, n.outputs[0])
    def __add__(s, o): return s._m("ADD", o)
    __radd__ = __add__
    def __sub__(s, o): return s._m("SUBTRACT", o)
    def __rsub__(s, o): return (s * -1.) + o
    def __mul__(s, o): return s._m("MULTIPLY", o)
    __rmul__ = __mul__
    def __truediv__(s, o): return s._m("DIVIDE", o)
    def __lt__(s, o): return s._m("LESS_THAN", o)
    def __gt__(s, o): return s._m("GREATER_THAN", o)
    def abs(s): return s._m("ABSOLUTE")
    def floor(s): return s._m("FLOOR")
    def frac(s): return s._m("FRACT")
    def sign(s): return s._m("SIGN")
    def mod(s, o): return s._m("FLOORED_MODULO", o)
    def pow(s, o): return s._m("POWER", o)
    def min(s, o): return s._m("MINIMUM", o)
    def max(s, o): return s._m("MAXIMUM", o)
    def smin(s, o, k): return s._m("SMOOTH_MIN", o, k)
    def sqrt(s): return s._m("SQRT")
    def sat(s): return s._m("ADD", 0., clamp=True)
    def map(s, a, b, c=0., d=1.):
        n = s.t.nodes.new("ShaderNodeMapRange"); n.clamp = True
        for i, v in enumerate((s, a, b, c, d)): link(s.t, v, n.inputs[i])
        return X(s.t, n.outputs[0])
    def xyz(s):
        n = s.t.nodes.new("ShaderNodeSeparateXYZ"); link(s.t, s, n.inputs[0]); return [X(s.t, o) for o in n.outputs]


def link(t, v, sock):
    if isinstance(v, X): t.links.new(v.k, sock)
    elif isinstance(v, (tuple, list)) and len(v) == 3 and sock.type == "RGBA": sock.default_value = (*v, 1)
    else: sock.default_value = v


class G:
    """Thin wrapper over a node tree."""
    def __init__(s, t): s.t = t
    def node(s, kind, out=0, props=None, **inp):
        n = s.t.nodes.new("ShaderNode" + kind)
        for k, v in (props or {}).items(): setattr(n, k, v)
        for k, v in inp.items(): link(s.t, v, n.inputs[k.replace("_", " ")] if not k.startswith("i") or not k[1:].isdigit() else n.inputs[int(k[1:])])
        return X(s.t, n.outputs[out])
    def vec(s, x, y, z=0.): return s.node("CombineXYZ", i0=x, i1=y, i2=z)
    def attr(s, name, out="Vector"): return s.node("Attribute", out, dict(attribute_name=name))
    def uv(s, name="CarbonUV"): return s.node("UVMap", 0, dict(uv_map=name))
    def obj(s): return s.node("TexCoord", "Object")
    def mix(s, f, a, b):
        n = s.t.nodes.new("ShaderNodeMix"); n.data_type = "RGBA"
        link(s.t, f, n.inputs[0]); link(s.t, a, n.inputs[6]); link(s.t, b, n.inputs[7]); return X(s.t, n.outputs[2])
    def noise(s, v, scale, detail=2., rough=.5, dist=0.): return s.node("TexNoise", 0, None, Vector=v, Scale=scale, Detail=detail, Roughness=rough, Distortion=dist)
    def voro(s, v, scale, feature="F1", out="Distance"): return s.node("TexVoronoi", out, dict(feature=feature), Vector=v, Scale=scale)
    def white(s, v, out=0): return s.node("TexWhiteNoise", out, dict(noise_dimensions="2D"), Vector=v)
    def ramp(s, f, stops):
        n = s.t.nodes.new("ShaderNodeValToRGB"); link(s.t, f, n.inputs[0]); e = n.color_ramp.elements
        while len(e) < len(stops): e.new(.5)
        for q, (p, c) in zip(e, stops): q.position = p; q.color = (*c, 1)
        return X(s.t, n.outputs[0])
    def bump(s, h, dist, strength=1., **k): return s.node("Bump", 0, None, Strength=strength, Distance=dist, Height=h, **k)
    def scale(s, v, x, y, z): return s.node("Mapping", 0, None, i0=v, i3=(x, y, z)) if False else s.vec(*[q * m for q, m in zip(v.xyz(), (x, y, z))])


def carbon_group():
    ng = bpy.data.node_groups.get("ZR_CarbonTwill")
    if ng: return ng
    ng = bpy.data.node_groups.new("ZR_CarbonTwill", "ShaderNodeTree")
    I = ng.interface
    for n, v, lo, hi in (("Tow width", TOW, 1e-4, .02), ("Relief", 1., 0., 3.)):
        q = I.new_socket(n, in_out="INPUT", socket_type="NodeSocketFloat"); q.default_value, q.min_value, q.max_value = v, lo, hi
    for n, k in (("Shade", "Float"), ("Normal", "Vector"), ("Rotation", "Float"), ("Tangent", "Vector")): I.new_socket(n, in_out="OUTPUT", socket_type="NodeSocket" + k)
    g = G(ng); gi, go = ng.nodes.new("NodeGroupInput"), ng.nodes.new("NodeGroupOutput")
    t, rel = X(ng, gi.outputs[0]), X(ng, gi.outputs[1])
    u, v, _ = g.uv().xyz()
    side = u.sign(); a, b = u.abs() / t, v / t            # mirrored about the centre line
    ia, ib = a.floor(), b.floor(); fa, fb = a - ia, b - ib
    m = (ia - ib).mod(4.); warp = m < 1.5                 # 2 over, 2 under, one step per tow: 45 degree ribs
    weft = 1. - warp
    across = fa * warp + fb * weft                        # position across and along the tow on top
    along = ((1. - m) + fb) * warp + ((m - 2.) + fa) * weft
    c1 = (across - .5) * .42 * rel; c2 = (along - 1.) * .13 * rel
    na = (c1 * warp + c2 * weft) * side; nb = c2 * warp + c1 * weft
    fibre = g.noise(g.vec(across * 9., (ia * warp + ib * weft) * 3.7 + warp * 91., (b * warp + a * weft) * .12), 1., 1.)
    na = na + (fibre - .5) * .22 * rel * warp * side; nb = nb + (fibre - .5) * .22 * rel * weft
    col = g.vec(na * .5 + .5, nb * .5 + .5, 1.)
    nm = g.node("NormalMap", 0, dict(uv_map="CarbonUV"), Strength=1., Color=col)
    tow = g.white(g.vec(ia * warp + ib * weft, warp * 7. + side))
    edge = (across - .5).abs().map(.36, .5, 1., .45); end = (along - 1.).abs().map(.80, 1., 1., .62)
    shade = edge * end * (tow * .30 + .85) * (fibre * .5 + .75)
    link(ng, shade, go.inputs[0]); link(ng, nm, go.inputs[1]); link(ng, weft * .25, go.inputs[2])
    link(ng, g.node("Tangent", 0, dict(direction_type="UV_MAP", uv_map="CarbonUV")), go.inputs[3])
    return ng


RED, WHITE, YELLOW = (.68, .008, .007), (.84, .84, .82), (.93, .430, .004)
NEW = {}


def fresh(name, view, **inp):
    m = bpy.data.materials.new(name); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    for k, v in inp.items(): link(m.node_tree, v, b.inputs[k.replace("_", " ")])
    m.diffuse_color = (*view, 1); m["zr"] = 6; NEW[name] = m
    return m, G(m.node_tree), b


def put(b, **inp):
    for k, v in inp.items(): link(b.id_data, v, b.inputs[k.replace("_", " ")])


def carbon(name, coat=1., coat_rough=.012, base=.056, rough=.36, relief=1., stripe=None):
    m, g, b = fresh(name, (.03, .03, .033), Coat_IOR=1.5)
    n = m.node_tree.nodes.new("ShaderNodeGroup"); n.node_tree = carbon_group(); n.inputs["Relief"].default_value = relief
    sh, nm, rot, tan = (X(m.node_tree, o) for o in n.outputs)
    col = g.vec(sh * base, sh * base, sh * base * 1.06)
    # clear lacquer: very faint long-wave texture, the rest is a mirror
    o = g.attr("P0")
    cn = g.bump(g.noise(o, 55., 1.), .00005, .5)
    put(b, Coat_Weight=coat, Coat_Roughness=coat_rough, Tangent=tan, Anisotropic_Rotation=rot, Coat_Normal=cn, Specular_IOR_Level=.5)
    if stripe is None:
        put(b, Base_Color=col, Metallic=1., Roughness=rough, Anisotropic=.72, Normal=nm)
        return m
    lo, r, w, y = stripe                                  # limits in metres of the bands on the stored distance field
    d1, d2, cut = g.attr("Stripe").xyz(); on = g.attr("Paint", "Fac")
    d = d1.smin(d2, .030) if lo is None else d1.min(d2)
    on = (on > .5) * (d < y) * (cut > 0.)
    if lo is not None: on = on * (d > lo)
    paint = g.mix(d > w, g.mix(d > r, RED, WHITE), YELLOW)
    ns = g.node("NewGeometry", "Normal")
    mv = m.node_tree.nodes.new("ShaderNodeMix"); mv.data_type = "VECTOR"
    link(m.node_tree, on, mv.inputs[0]); link(m.node_tree, nm, mv.inputs[4]); link(m.node_tree, ns, mv.inputs[5])
    off = 1. - on
    put(b, Base_Color=g.mix(on, col, paint), Metallic=off, Roughness=off * (rough - .5) + .5, Anisotropic=off * .72, Normal=X(m.node_tree, mv.outputs[1]))
    return m


def paint(name, col, rough=.4, coat=1., coat_rough=.03, **k):
    m, g, b = fresh(name, col, Base_Color=col, Roughness=rough, Coat_Weight=coat, Coat_Roughness=coat_rough, **k); return m


def metal(name, col, rough, kind=None, depth=1., **k):
    """kind: brushed / cast / anodised / None."""
    m, g, b = fresh(name, col, Base_Color=col, Metallic=1., Roughness=rough, **k); o = g.obj()
    if kind == "brushed":                                 # fine tool marks, slightly uneven gloss
        n = g.noise(g.vec(*[q * f for q, f in zip(o.xyz(), (900., 900., 40.))]), 1., 2.); c = g.noise(o, 25., 3.)
        put(b, Roughness=c * .18 + (rough - .09), Normal=g.bump(n, .00002 * depth, .6))
    elif kind == "cast":
        n = g.noise(o, 900., 4., .65); c = g.noise(o, 18., 4.)
        put(b, Roughness=c * .25 + (rough - .12), Normal=g.bump(n, .00025 * depth, .7), Base_Color=g.mix(c.map(.3, .7), tuple(x * .72 for x in col), col))
    elif kind == "anodised":
        n = g.noise(o, 2600., 2.); put(b, Normal=g.bump(n, .00002 * depth, .5))
    else:
        c = g.noise(o, 30., 3.); put(b, Roughness=c.map(.35, .75, rough * .8, rough * 1.35))
    return m


def plastic(name, col, rough, grain=0., **k):
    m, g, b = fresh(name, col, Base_Color=col, Roughness=rough, **k)
    if grain: put(b, Normal=g.bump(g.noise(g.obj(), 1500., 2.), .0001 * grain, .6))
    return m


def glass(name, col, rough=0., ior=1.5, shadow=.9, **k):
    """Real refraction for the camera; shadow rays pass straight through, so the cabin gets light without caustics."""
    m, g, b = fresh(name, col, Base_Color=col, Roughness=rough, IOR=ior, Transmission_Weight=1., **k)
    if name == "Glass_Screen":                            # black ceramic band along the top edge of the windscreen (stored on the vertices)
        on = g.attr("Frit", "Fac") > 0.; put(b, Transmission_Weight=1. - on, Base_Color=g.mix(on, col, (.006, .006, .007)), Roughness=on * .08)
    else: on = 0.
    t = m.node_tree; out = t.nodes["Material Output"]
    tr = t.nodes.new("ShaderNodeBsdfTransparent"); tr.inputs[0].default_value = (*[c * shadow for c in col], 1)
    mx = t.nodes.new("ShaderNodeMixShader"); lp = t.nodes.new("ShaderNodeLightPath")
    f = X(t, lp.outputs["Is Shadow Ray"]).max(X(t, lp.outputs["Is Diffuse Ray"]))
    link(t, f * (1. - on), mx.inputs[0]); t.links.new(b.outputs[0], mx.inputs[1]); t.links.new(tr.outputs[0], mx.inputs[2]); t.links.new(mx.outputs[0], out.inputs[0])
    return m


def lamp_materials():
    metal("Lamp_Chrome", (.66, .67, .69), .06); metal("Lamp_Reflector", (.17, .172, .18), .16); plastic("Lamp_Dark", (.012, .010, .008), .12, Coat_Weight=1.)
    glass("Lamp_Cover", (.985, .99, .99), ior=1.27, shadow=.96)             # thin coated cover: low reflectance
    return NEW


def build():
    # ---- carbon
    carbon("Carbon_Gloss")
    carbon("Carbon_Stripe_Centre", stripe=(None, .0, .0090, .0260))
    carbon("Carbon_Stripe_Side", stripe=(0., .0150, .0240, .0450))
    carbon("Carbon_Stripe_Corner", stripe=(0., .0092, .0148, .0285))
    carbon("Carbon_Interior", coat=.9, coat_rough=.10, base=.045, rough=.40)
    carbon("Carbon_Satin", coat=.45, coat_rough=.32, base=.040, rough=.45)
    # ---- paint and plastic
    paint("Paint_Red_Gloss", RED)
    paint("Paint_White_Gloss", WHITE)
    paint("Paint_Yellow_Gloss", YELLOW)
    paint("Rim_YellowRing", (.95, .56, .008), .42, .3, .15)
    paint("Caliper_Red", (.56, .010, .008), .45, .8, .10)
    paint("Rim_BlackSatin", (.014, .014, .015), .42, .35, .28)
    paint("PowderCoat_Black", (.012, .012, .013), .45, .5, .2)
    m, g, b = fresh("Shock_YellowAnodised", (.86, .47, .01), Base_Color=(.90, .47, .015), Metallic=.75, Roughness=.32)
    plastic("Plastic_Black", (.016, .016, .017), .42, .6)
    plastic("Plastic_Black_Gloss", (.010, .010, .011), .16)
    plastic("Plastic_White", (.78, .78, .76), .38)
    plastic("Plastic_Red", (.60, .012, .010), .28, Coat_Weight=.4)
    plastic("Button_Blue", (.01, .10, .55), .18, Coat_Weight=.8)
    plastic("Button_Green", (.01, .30, .11), .18, Coat_Weight=.8)
    m, g, b = fresh("Reflector_Amber", (.85, .33, .008), Roughness=.24, Coat_Weight=1., Coat_Roughness=.02)      # moulded prisms under a smooth face
    c = g.voro(g.obj(), 330., "DISTANCE_TO_EDGE"); put(b, Base_Color=g.mix(c.map(0., .10), (.42, .13, .002), (.88, .36, .008)), Normal=g.bump(c.map(0., .4), .0012, .8))
    plastic("Lettering_White", (.86, .86, .85), .35)
    plastic("Void_Black", (.004, .004, .0045), .85)
    plastic("Hose_Grey", (.36, .36, .35), .68, 2.)
    # ---- metals
    metal("Alu_Machined", (.72, .73, .745), .30, "brushed")
    metal("Alu_Satin", (.62, .625, .635), .36, "anodised")
    metal("Tube_Chromoly", (.52, .525, .535), .30, "brushed", .6)
    metal("Steel_Polished", (.80, .80, .81), .10)
    metal("Steel_Bolt", (.60, .595, .59), .26)
    metal("Alloy_Cast", (.27, .26, .25), .52, "cast")
    metal("Titanium_Bronze", (.30, .17, .105), .36, "brushed")
    metal("Anodised_Blue", (.015, .10, .52), .30, "anodised")
    metal("Anodised_Gold", (.78, .44, .10), .30, "anodised")
    metal("Anodised_Red", (.60, .018, .016), .30, "anodised")
    metal("Anodised_Black", (.030, .030, .033), .38, "anodised")
    metal("CamCover_Gold", (.66, .42, .14), .40, "cast", .5)
    metal("Mirror_Silver", (.93, .94, .95), .006)
    plastic("Paint_ChassisWhite", (.74, .74, .72), .40, .6, Coat_Weight=.3)
    plastic("Ceramic_Coating", (.70, .66, .58), .62, 3.)
    # titanium tips: burnt colours, strongest where the pipe leaves the collector, fading to bare metal at the mouth
    m, g, b = fresh("Titanium_Burnt", (.45, .36, .30), Metallic=1., Roughness=.24)
    o = g.attr("P0"); y = o.xyz()[1]; h = y.map(3.50, 3.735) + (g.noise(o, 22., 3.) - .5) * .22
    put(b, Base_Color=g.ramp(h, [(0., (.42, .36, .30)), (.22, (.46, .30, .14)), (.40, (.36, .16, .22)), (.55, (.16, .16, .42)), (.70, (.15, .30, .42)), (.86, (.38, .36, .28)), (1., (.50, .46, .42))]),
        Roughness=g.noise(o, 60., 3.) * .2 + .16)
    # ---- brakes: chopped-fibre carbon ceramic with a turned face
    m, g, b = fresh("Disc_CarbonCeramic", (.35, .33, .31), Metallic=.55, Anisotropic=.5)
    o = g.obj(); x, y, z = o.xyz(); r = (y * y + z * z).sqrt()
    v = g.voro(g.vec(x * 200., y * 340., z * 900.), 1., "F1", "Color").xyz()[0]; w = g.voro(g.vec(x * 200., y * 860., z * 320.), 1., "F1", "Color").xyz()[1]
    k = (v * .5 + w * .5); ring = g.noise(g.vec(r * 900., 0., 0.), 1., 2.)
    tn = g.node("Tangent", 0, dict(direction_type="RADIAL", axis="X"))
    put(b, Base_Color=g.mix(k.map(.2, .8), (.165, .152, .142), (.31, .288, .268)), Roughness=k * .16 + ring * .14 + .20, Tangent=tn, Normal=g.bump(ring, .00006, .5))
    plastic("BrakePad", (.10, .095, .09), .85, 4.)
    # ---- rubber
    m, g, b = fresh("Tyre_Rubber", (.018, .018, .019), Specular_IOR_Level=.32)
    o = g.obj(); n1, n2 = g.noise(o, 700., 3., .6), g.noise(o, 14., 4., .6)
    put(b, Base_Color=g.mix(n2.map(.35, .75), (.0135, .0135, .0145), (.027, .0265, .026)), Roughness=n2 * .16 + .74, Normal=g.bump(n1, .00018, .55))
    plastic("Rubber_Seal", (.011, .011, .0115), .58, 1.5)
    # ---- trim
    m, g, b = fresh("Alcantara_Black", (.02, .02, .021), Roughness=.95, Sheen_Weight=.55, Sheen_Roughness=.42, Sheen_Tint=(.55, .55, .58), Specular_IOR_Level=.12)
    o = g.obj(); nap, fz = g.noise(o, 38., 4., .6, .6), g.noise(o, 2600., 3., .7)
    put(b, Base_Color=g.mix(nap.map(.32, .70), (.0085, .0085, .009), (.026, .026, .0275)), Normal=g.bump(fz, .00045, .8))
    m, g, b = fresh("Leather_Red", (.42, .018, .012), Specular_IOR_Level=.42, Coat_Weight=.12, Coat_Roughness=.35)
    o = g.obj(); cell = g.voro(g.node("VectorMath", 0, dict(operation="ADD"), i0=o, i1=g.scale(g.node("TexNoise", "Color", None, Vector=o, Scale=300.), .0012, .0012, .0012)), 760., "DISTANCE_TO_EDGE")
    fine, big = g.noise(o, 3200., 2.), g.noise(o, 30., 3.)
    pore = cell.map(0., .16)
    put(b, Base_Color=g.mix(pore, (.27, .010, .007), g.mix(big.map(.3, .7), (.47, .020, .013), (.55, .026, .016))), Roughness=.52 - pore * .10 + big * .06, Normal=g.bump(pore * .8 + fine * .2, .00016, .65))
    for nm_, c_ in (("Webbing_Black", (.030, .030, .033)),):
        m, g, b = fresh(nm_, c_, Base_Color=c_, Roughness=.62, Sheen_Weight=.25, Sheen_Roughness=.4)
        u, v, _ = g.uv().xyz(); p, q = u / .0011, v / .0011
        rib = ((p.frac() - .5).abs() * -2. + 1.); step = ((q + (p.floor() * .5)).frac() - .5).abs() * -2. + 1.
        put(b, Normal=g.bump(rib * .5 + step * .5, .0004, .8), Base_Color=g.mix(rib * step, tuple(x * .35 for x in c_), c_))
    m, g, b = fresh("Radiator_Fins", (.05, .05, .05), Base_Color=(.10, .10, .105), Metallic=.9, Roughness=.5)
    f = (g.obj().xyz()[2] / .0022).frac(); put(b, Normal=g.bump((f - .5).abs() * 2., .001, 1.), Base_Color=g.mix((f - .5).abs() * 2., (.012, .012, .013), (.16, .16, .165)))
    # ---- glass
    glass("Glass_Screen", (.955, .975, .965), ior=1.52, shadow=.92)
    glass("Glass_Lamp", (.985, .99, .99), ior=1.50, shadow=.96)
    lamp_materials()
    # the lamp materials keep the rig drivers of stage 5; only the unlit look is refined
    m = bpy.data.materials["EMIT_TailLight"]; b = m.node_tree.nodes["Principled BSDF"]; g = G(m.node_tree)
    s_, t_, _ = g.attr("Lamp").xyz(); a = (s_ / .030).frac() * .030 - .015; c = t_ - .0185                       # one row of round LED modules along the lamp
    r = (a * a + c * c).sqrt(); dome = (1. - (r / .0118).pow(2.)).max(0.).sqrt(); ring = r.map(.0118, .0128, 0., 1.) * r.map(.0128, .0140, 1., 0.)
    put(b, Base_Color=g.mix(dome, (.16, .003, .003), (.62, .014, .010)), Roughness=.22, Coat_Weight=1., Coat_Roughness=.015, Normal=g.bump(dome + ring * .4, .006, .8))
    m = bpy.data.materials["EMIT_DisplayPanel"]; put(m.node_tree.nodes["Principled BSDF"], Coat_Weight=1., Coat_Roughness=.03)
    return NEW


# old placeholder -> new material; exceptions by object name come first
DEFAULT = dict(Alcantara="Alcantara_Black", Amber="Reflector_Amber", Belt="Webbing_Black", BlackPart="Plastic_Black", Body="Carbon_Gloss", Doors="Carbon_Gloss", Aero="Carbon_Gloss", Bronze="Titanium_Bronze",
               ButtonBlue="Button_Blue", ButtonGreen="Button_Green", Cast="Alloy_Cast", Ceramic="Ceramic_Coating", Clear="Glass_Lamp", Coil="PowderCoat_Black", Disc="Disc_CarbonCeramic", Fitting="Anodised_Blue",
               Glass="Glass_Screen", GoldAnodised="Anodised_Gold", GoldCover="CamCover_Gold", Hose="Hose_Grey", Leather="Leather_Red", Machined="Alu_Machined", Metal="Steel_Bolt", Opening="Void_Black", Polished="Steel_Polished",
               Red="Plastic_Red", Rim="Rim_BlackSatin", Seal="Rubber_Seal", ShockYellow="Shock_YellowAnodised", TipMetal="Titanium_Burnt", Trim="Paint_White_Gloss", Tyre="Tyre_Rubber", WhitePlate="Paint_ChassisWhite", Yellow="Paint_Yellow_Gloss")
RULES = [                                                 # (names, only this placeholder or None, new material)
    ("FrontHood RoofScoop RearHood RearRing", "Body", "Carbon_Stripe_Centre"),
    ("RearFender_", "Body", "Carbon_Stripe_Side"), ("Door_L Door_R", "Doors", "Carbon_Stripe_Side"),
    ("FrontFender_ FrontFenderLower_", "Body", "Carbon_Stripe_Corner"),
    ("BrakeBell_ RockerPlate_", "Aero", "Anodised_Black"),
    ("BrakeHose_ DriveJointOuter_ WiperBlade ServiceConnector_Foot", "Aero", "Plastic_Black"),
    ("FrontGrille RearPocketMesh_ Exhaust_Hanger WiperArm WiperPivot MirrorStalk_", "Aero", "PowderCoat_Black"),
    ("SteeringWheel_Paddles", "Aero", "Carbon_Gloss"),
    ("Dashboard DoorCard_ Console_ ConsoleBox CentreTunnel Seat_ SteeringWheel_Body Footwell_ FootRest_ Vent_Duct_ Monocoque_", "Aero", "Carbon_Interior"),
    ("Floor_Panel FrontDuct_ HoodDuct_ WheelWell_ Underfloor NoseUnderpan", "Aero", "Carbon_Satin"),
    ("RimStripe_", "Yellow", "Rim_YellowRing"),
    ("NoseKeel", "Red", "Paint_Red_Gloss"), ("Caliper_", "Red", "Caliper_Red"), ("TowHook_ CutOff_Key", "Red", "Anodised_Red"),
    ("Seat_Piping_ SteeringWheel_Stitching", "Red", "Leather_Red"),
    ("Dashboard", "BlackPart", "Alcantara_Black"), ("Gauge_Dials Tacho_Dial", "BlackPart", "Plastic_Black"),
    ("SteeringWheel_Knob Display_Keys Console_Knobs", "BlackPart", "Plastic_Black_Gloss"),
    ("Gauge_Figures Tacho_Figures SteeringWheel_Labels Tacho_Needle CutOff_Ring", "WhitePlate", "Lettering_White"),
    ("SteeringWheel_Buttons ConsoleBox_Buttons", "WhitePlate", "Plastic_White"), ("ToeLink_", "WhitePlate", "Alu_Satin"),
    ("Cage_ Frame_ SteeringColumn", "Machined", "Tube_Chromoly"), ("PullRod_ TieRod_ Wishbone RollBar", "Machined", "Tube_Chromoly"),
    ("Upright_ Pedal_ Display_ Gauge Console_ ConsoleBox_ HeelPlate Vent_ Tacho_", "Machined", "Alu_Satin"),
    ("SideWindowSlider_", "Trim", "Plastic_Black"),
    ("MirrorGlass_", "Metal", "Mirror_Silver"), ("HeadlightProjector_ CentreNut_ FuelFiller_ Shock_ MirrorCap_", "Metal", "Alu_Satin"),
    ("Radiator_Core", "Opening", "Radiator_Fins"), ("BrakePads_", "Opening", "BrakePad"), ("Engine_CoilPack_ Intake_Regulator", "Opening", "Plastic_Black"), ("CentreNut_", "Opening", "Plastic_Black"),
]


def pick(ob, old):
    k = old[4:]
    for names, only, new in RULES:
        if (only is None or only == k) and any(ob.startswith(n) for n in names.split()): return new
    return DEFAULT[k]
