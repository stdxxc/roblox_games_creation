"""Stage 2 cages. Lines of BODY2 from centre to rocker:
A centre, B1 spine edge, B2 foot of the spine step, C hood, D valley, E pod inner, F crown, G pod outer,
H shoulder, I max width, J stripe crease, K, L, M bottom."""
from spec import BODY

B12 = [   # (B1, B2, C) replacing (B, C) of the blockout, first rows are the nose
 [(.050,-1.046,.380), (.059,-1.043,.369), (.35,-.985,.367)],
 [(.092,-.892,.441), (.107,-.889,.421), (.34,-.845,.409)],
 [(.170,-.668,.513), (.189,-.664,.478), (.38,-.640,.462)],
 [(.272,-.440,.582), (.290,-.436,.530), (.43,-.430,.511)],
 [(.366,-.220,.637), (.385,-.220,.588), (.49,-.210,.578)],
 [(.515,.000,.669), (.530,.000,.664), (.555,.000,.662)],
 [(.45,.200,.683), (.50,.200,.685), (.55,.200,.687)],
 [(.45,.420,.688), (.52,.420,.692), (.58,.420,.702)],
]
BODY2 = []
for i, r in enumerate(BODY):
    if i < len(B12):
        mid = B12[i]
    else:
        y0, z0 = r[1][1], r[1][2]
        x2 = r[2][0]
        mid = [(x2 * .5, y0, z0), (x2 * .72, y0, (z0 + r[2][2]) / 2), r[2]]
    BODY2.append([r[0]] + mid + list(r[3:]))
# folded lip in front of the nose edge: the panel edge seen from the front is about 25 mm deep
n0 = BODY2[0]
lip = []
for k, (x, y, z) in enumerate(n0):
    f = min(1, max(0, (k - 7) / 4))               # turns from "down" at the hood to "inwards" at the corner
    lip.append((x - .020 * f, y + .010 + .006 * f, z - .024 * (1 - f)))
BODY2 = [lip] + BODY2

ZC = lambda y: float(__import__("numpy").interp(y, [.437, .9, 1.3, 1.541, 2.41], [.314, .326, .344, .369, .443]))
# sill: T top edge, U lip over the channel, V channel ceiling, W channel floor, X shelf, Y bottom
def _s(y, x, u=0, v=0, w=0, dx=0, dyv=0, dyw=0, dyx=0, zv=None):
    zt = ZC(y) - .002
    zu = zt - .020
    return [(x, y, zt), (x, y + u, zu), (x - dx, y + u + dyv, zv or zu - .030), (x - dx - .004, y + u + dyw, .160),
            (x - .001, y + u + dyx, .147), (x - .001, y + u + dyx, .106)]


SILL2 = [
 _s(.30, .956), _s(.44, .955), _s(.525, .952), _s(.555, .951, dyv=.004, dyw=.012, dyx=.0),
 _s(.66, .949, dx=.052), _s(.80, .947, dx=.076), _s(1.05, .944, dx=.086), _s(1.30, .946, dx=.082), _s(1.52, .952, dx=.070, dyv=.03, dyw=.20, dyx=.26),
 _s(1.62, .958, dx=.040, dyv=.045, dyw=.27, dyx=.35),
 _s(1.665, .962, dyv=.055, dyw=.30, dyx=.375),
 _s(1.82, .973, dyv=.03, dyw=.20, dyx=.25), _s(2.15, .994), _s(2.45, 1.004)]
SILL_CREASE_U, SILL_CREASE_V = (3, 10), (1, 3, 4)
