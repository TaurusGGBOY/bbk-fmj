"""Blender 5.3.1 --background --python tools/fmj_kit.py. Y up, feet at zero."""
import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from craft import *

def part(name, bevel=0, height_grad=True, ao_strength=0.16):
    obj = finish(name, bevel, ao_strength=ao_strength, height_grad=height_grad)
    n = len(bpy.context.scene.objects) - 1
    obj.location = pt((n % 7 * 12, 0, n // 7 * 10))

def band(x, z, bottom, rings, sides=16):
    lathe_bands(x, bottom, z, rings, n=sides)

def trim(x, y, z, w, h):
    cbox(x, y, z, w, h, 0.10, gilt, 0.016)
    cbox(x, y, z + 0.03, w - 0.10, h - 0.08, 0.10, '202b30', 0.01)

# ---------------- Sanqing (Hero Two-Tier Taoist Palace) ----------------
for k in range(3):
    cbox(0, 0.05 + k * 0.10, 0, 7.84 - k * 0.18, 0.10, 5.60 - k * 0.18, pick(stone), ch=0.022)
cbox(0, 1.66, -0.38, 6.25, 2.80, 3.43, '782824', ch=0.02)
for s in (-1, 1):
    # Flanking ornate 回字纹 lattice windows
    for a in (1.55, 2.54):
        lattice(s * a, 1.68, 1.35, 0.79, 1.85)
    # Grand colonnade with drum bases, gilt rings, tapered columns & multi-tier dougong brackets
    for x in (0.97, 2.08, 3.17):
        band(s * x, 2.0, 0.30, [
            (0.14, 0.26, 0.24, stone[1]),
            (0.09, 0.24, 0.19, stone[2]),
            (0.13, 0.20, 0.156, gilt),
            (2.12, 0.152, 0.132, red),
            (0.07, 0.168, 0.182, gilt),
            (0.15, 0.182, 0.238, '196760'),
        ], sides=14)
        bracket_set(s * x, 2.72, 2.0, s=0.95, c_arm=red, c_cap=gilt, c_top='26594e', along_z=True)
        for j in (-1, 1):
            sweep([
                (s * x, 2.40, 2.0),
                (s * x + 0.18 * j, 2.66, 2.0),
                (s * x + 0.35 * j, 2.86, 2.0),
            ], [0.058, 0.05, 0.036], red, n=7)
    for x in (1.48, 2.65):
        lantern(s * x, 2.16, 2.44, 1.12)
    # Ornate recessed paneled nave doors with brass knockers & gold door studs
    for i in range(4):
        xx = s * (0.14 + i * 0.21)
        cbox(xx, 1.47, 1.41, 0.20, 2.31, 0.16, '532222', 0.012)
        for y in (1.0, 1.50, 1.98):
            pole((xx, y, 1.49), (xx, y, 1.54), 0.038, gilt, n=10)
    lathe(s * 0.18, 1.24, 1.52, [(0, 0.068), (0.04, 0.078), (0.07, 0.048)], gilt, n=10)
    # Sculpted side terrace balustrades with lotus-bud finials
    for j in range(4):
        band(s * 3.51, 2.39 - j * 1.51, 0.27, [
            (0.65, 0.084, 0.082, stone[0]),
            (0.05, 0.118, 0.110, stone[2]),
            (0.07, 0.098, 0.025, stone[2]),
        ], sides=10)
    for y in (0.48, 0.76):
        cbox(s * 3.51, y, 0.10, 0.108, 0.11, 4.62, stone[2], 0.016)
# Bold multi-band architrave beam
for y, c in [(2.80, red), (2.95, gilt), (3.08, '26594e')]:
    cbox(0, y, 2.20, 7.32, 0.13, 0.44, c, 0.016)
trim(0, 2.65, 2.53, 2.14, 0.59)
roof(0, 3.24, 0, 8.88, 5.92, 1.22, jade, ridge_gold=True)

# Upper gallery tier
cbox(0, 4.27, 0, 5.70, 1.41, 3.62, wood, 0.02)
for i in range(7):
    lattice((i - 3) * 0.78, 4.46, 1.84, 0.58, 0.74)
for s in (-1, 1):
    for i in range(5):
        x = s * (2.80 - i * 0.70)
        pole((x, 3.64, 2.0), (x, 5.06, 2.0), 0.074, red, n=12, tip=0.068)
        cbox(x, 4.94, 2.0, 0.43, 0.15, 0.55, gilt, 0.016)
    lantern(2.52 * s, 4.27, 2.13, 0.79)
    # Golden roof ridge spire finials tucked cleanly along the upper ridge crest
    for i in range(2):
        band(s * (2.68 + i * 0.16), 0, 5.18 + 0.08 * i, [
            (0.18, 0.11, 0.13, gilt),
            (0.24, 0.10, 0.015, gilt),
        ], sides=12)
roof(0, 5.12, 0, 7.50, 4.88, 1.31, jade, ridge_gold=True)
part('Sanqing')

# ---------------- Paifang ----------------
gate(0, 0)
for s in (-1, 1):
    lathe(s * 3.25, 0.0, 0.1, [(0, 0.24), (0.20, 0.22), (0.34, 0.15)], stone[2], n=12)
    pole((s * 3.25, 0.10, 0.1), (s * 3.25, 2.40, 0.1), 0.13, red, n=12, tip=0.118)
    cbox(s * 2.49, 2.10, 0, 1.93, 0.23, 0.29, wood, 0.016)
    roof(s * 2.65, 2.33, 0, 2.12, 1.50, 0.56, jade, ridge_gold=True)
    lantern(s * 2.81, 1.69, 0.31, 0.79)
part('Paifang')

# ---------------- Farmhouse / TileHouse ----------------
house(0, 0, 4.5, False, ['503324', '755645', '987058', '68493c', '996444'])
part('Farmhouse')

# ---------------- Enclosure ----------------
box(0, 1.03, 0, 1, 2.06, 0.38, plaster)
cbox(0, 0.24, 0, 1, 0.48, 0.421, stone[1], 0.016)
cbox(0, 1.93, 0, 1, 0.15, 0.53, wood, 0.014)
cbox(-0.46, 1.04, 0, 0.092, 2.06, 0.46, red, 0.014)
lattice(0.018, 1.16, 0.196, 0.61, 0.67)
for x in range(6):
    for s in (-1, 1):
        pole(((x - 2.5) / 6, 2.34, 0), ((x - 2.5) / 6, 2.04, 0.49 * s), 0.095, pick(tile), 8)
cbox(0, 2.37, 0, 1, 0.14, 0.17, tile[1], 0.014)
part('Enclosure')

# ---------------- GraniteStair (exact 0..0.32 height, symmetric XZ) ----------------
for i in range(4):
    cbox(0, 0.04 * (i + 1), 0.375 - i * 0.25, 0.999, 0.08 * (i + 1), 0.25, pick(stone), ch=0.012)
part('GraniteStair', ao_strength=0.12)

# ---------------- Baluster ----------------
band(0, 0, 0, [
    (0.14, 0.30, 0.30, stone[1]),
    (0.13, 0.30, 0.18, stone[3]),
    (0.63, 0.18, 0.145, stone[0]),
    (0.11, 0.203, 0.20, stone[1]),
    (0.13, 0.16, 0.21, stone[2]),
    (0.12, 0.21, 0.06, stone[2]),
], sides=14)
petal_ring(0, 1.02, 0, 8, 0.15, 0.22, 0.10, stone[2])
part('Baluster')

# ---------------- Fence ----------------
for h in (0.28, 0.63):
    cbox(0, h, 0, 1, 0.09, 0.09, wood, 0.012)
for i in (-0.33, 0, 0.33):
    pole((i, 0, 0), (i, 0.82, 0), 0.059, '915934', n=10, tip=0.045)
    lathe(i, 0.80, 0, [(0, 0.054), (0.02, 0.015)], gilt, n=8)
part('Fence')

# ---------------- Guardian (Sculpted Stone Lion on Lotus Pedestal) ----------------
for k in range(3):
    cbox(0, 0.08 + k * 0.16, 0, 1.27 - k * 0.14, 0.16, 1.09 - k * 0.12, pick(stone), ch=0.022)
petal_ring(0, 0.44, 0, 10, 0.36, 0.49, 0.14, stone[2])
# Muscular crouching lion torso
lathe(0, 0.48, -0.02, [
    (0.0, 0.36), (0.28, 0.41), (0.58, 0.38), (0.82, 0.33), (1.00, 0.42), (1.16, 0.38),
], stone[1], n=16, sx=1.02, sz=1.18)
# Broad chest & front legs + embroidered stone ball under right paw
for s in (-1, 1):
    sweep([
        (s * 0.24, 1.12, 0.22),
        (s * 0.25, 0.78, 0.38),
        (s * 0.23, 0.50, 0.46),
    ], [0.145, 0.125, 0.115], stone[2], n=10)
    cbox(s * 0.23, 0.50, 0.50, 0.18, 0.11, 0.22, stone[0], 0.022)
# Embroidered stone ball (绣球) under right front paw
lathe(0.24, 0.47, 0.52, [(0, 0.09), (0.07, 0.125), (0.14, 0.09), (0.17, 0.02)], stone[3], n=12)
# Expressive roaring head with layered curled mane whorls
lathe(0, 1.32, 0.16, [
    (0.0, 0.29), (0.10, 0.36), (0.24, 0.39), (0.38, 0.35), (0.48, 0.24), (0.54, 0.10),
], stone[2], n=16, sx=1.06, sz=1.02)
for j in range(14):
    a = j * pi / 7
    lathe(0.35 * cos(a), 1.36 + 0.12 * sin(a * 2), 0.10 + 0.26 * sin(a),
          [(0, 0.092), (0.075, 0.102), (0.14, 0.048)], stone[3], n=10)
# Sculpted chest mane ruff
for j in range(7):
    a = (j - 3) * 0.34
    lathe(sin(a) * 0.34, 1.14 - abs(j - 3) * 0.04, cos(a) * 0.38,
          [(0, 0.075), (0.07, 0.088), (0.13, 0.04)], stone[2], n=8)
# Carved mask projects past the skull even when seen from above.
oval(0,1.395,.514,.221,.109,.123,'534f43')
oval(0,1.336,.503,.212,.061,.13,'999585')
oval(0,1.53,.632,.124,.067,.081,'58594c')
for side in (-1,1):
    oval(.108*side,1.46,.563,.139,.094,.103,'c1bda4')
    oval(.063*side,1.542,.701,.034,.017,.015,'2a302d',10)
    oval(.172*side,1.619,.507,.095,.082,.051,'656456')
    oval(.172*side,1.623,.548,.057,.061,.035,'292e2b')
    oval(.154*side,1.638,.577,.015,.016,.012,'eee0b5',9)
    pole((side*.139,1.435,.605),(side*.121,1.356,.63),.029,'e5d8b1',12,.004)
    sweep([(side*.045,1.681,.535),(side*.18,1.736,.51),(side*.289,1.742,.433),
           (side*.305,1.8,.38)],[.036,.059,.048,.009],'b5b19a',10)
    oval(.319*side,1.757,.142,.115,.157,.075,'a39e89')
    for j in range(4):
        oval(side*(.127+j*.067),.525,.578,.047,.066,.096,'b5b19a',9,6)
    for row in range(3):
        for j in range(4):
            a = row*.41+.71
            base = Vector((side*.397*sin(a),1.305+j*.14,.144+.405*cos(a)))
            curl = [base+Vector((side*cos(a)*cos(t)*r0,sin(t)*r0,-sin(a)*cos(t)*r0)) for t,r0 in
                    [(i*.53,.098-i*.0056) for i in range(15)]]
            sweep(curl,[.032-.001*i for i in range(15)],stone[(row+j)%4],6)
sweep([(0,.68,-.34),(.25,.96,-.50),(.19,1.24,-.44),(0,1.21,-.45)],
      [.095,.08,.059,.015],stone[3],10)
# Cloud collar, breast bell and a chiselled curl above the ridge of the nose.
for j in range(21):
    a = (j-10)*.133
    oval(.442*sin(a),1.136+.082*(1.-cos(a)),.459*cos(a),.041,.046,.043,'757660',10,6)
oval(0,1.026,.489,.112,.121,.071,'908c72')
oval(0,1.015,.54,.071,.082,.036,'4f564e')
for s in (-1,1):
    sweep([(0,1.703,.53),(s*.066,1.794,.443),(s*.182,1.841,.337),
           (s*.207,1.771,.405),(s*.149,1.766,.441)],
          [.018,.039,.032,.027,.009],'999686',9)
    for i in range(3):
        sweep([(s*.141,1.375-i*.041,.578),(s*.242,1.351-i*.045,.487),
               (s*.315,1.404-i*.06,.398)],[.024,.033,.012],'afa992',8)
part('Guardian')

# ---------------- Well ----------------
for j in range(4):
    for i in range(12):
        a = (i + 0.5 * (j % 2)) * pi / 6
        def at(t): return (0.69 * cos(t), 0.08 + j * 0.156, 0.69 * sin(t))
        pole(at(a), at(a + 0.50), 0.118, pick(stone), n=8)
# Chamfered coping stone ring around well rim
lathe(0, 0.66, 0, [(0, 0.80), (0.04, 0.82), (0.09, 0.79), (0.10, 0.60), (0.0, 0.60)], stone[2], n=20, cap_lo=False, cap_hi=False)
for s in (-1, 1):
    pole((s * 0.81, 0.0, 0), (s * 0.81, 2.02, 0), 0.068, wood, n=12, tip=0.060)
    sweep([(s * 0.81, 1.68, 0), (s * 0.64, 1.86, 0), (s * 0.44, 1.98, 0)], [0.042, 0.038, 0.034], dark, n=6)
    # Short vertical queen-posts anchoring canopy roof to crossbeam
    cbox(s * 0.52, 2.12, 0, 0.10, 0.24, 0.10, wood, 0.012)
# Windlass roller, coiled rope & iron crank
pole((-0.86, 1.51, 0), (0.86, 1.51, 0), 0.076, wood, n=12)
cbox(0, 1.98, 0, 1.72, 0.11, 0.12, wood, 0.014)
for k in range(5):
    pole((-0.14 + k * 0.06, 1.51, 0), (-0.11 + k * 0.06, 1.51, 0), 0.092, 'c49a5c', n=12)
sweep([(0.84, 1.51, 0), (0.98, 1.51, 0), (0.98, 1.32, 0.12), (1.08, 1.32, 0.12)], [0.025] * 4, dark, n=6)
pole((0.04, 0.14, 0), (0.04, 1.52, 0), 0.020, gilt, n=8)
roof(0, 2.04, 0, 2.10, 1.45, 0.39)
part('Well')

# ---------------- Deck (top strictly <= 0.01, symmetric XZ) ----------------
for i in range(4):
    cbox((i - 1.5) * 0.25, -0.074, 0, 0.238, 0.14, 0.996, pick(['865234', 'bc8353', '9c6139']), ch=0.008)
    for z in (-0.39, 0.39):
        post((i - 1.5) * 0.25, z, -0.008, 0.018, 0.022, dark, n=8)
for z in (-0.39, 0.39):
    cbox(0, -0.156, z, 1, 0.14, 0.115, wood, 0.012)
part('Deck', height_grad=False, ao_strength=0.10)

# ---------------- Rope ----------------
pole((-0.49, -0.36, 0), (-0.49, 0.91, 0), 0.059, wood, n=10, tip=0.055)
for y in (0.07, 0.63, 0.72, 0.82):
    lathe(-0.49, y, 0, [(0, 0.076), (0.03, 0.076)], 'c59763', n=10)
for h in (0.03, 0.69):
    pts_r = [(j / 8 - 0.49, h - 0.13 * sin((j / 8) * pi), 0) for j in range(9)]
    sweep(pts_r, [0.028] * 9, 'b98951', n=8)
pole((0.01, -0.11, 0), (0.01, 0.58, 0), 0.014, 'cf9955', n=8)
part('Rope')

# ---------------- BambooGrove ----------------
for k in range(7):
    x, z = r(-0.48, 0.48), r(-0.52, 0.52)
    h, lean = r(2.9, 5.2), r(-0.62, 0.62)
    pts_b = [(x + (j / 9) * lean, h * (j / 9), z + 0.12 * (j / 9) + 0.04 * sin(j * 0.7)) for j in range(10)]
    rads_b = [max(0.018, 0.052 - j * 0.0036) for j in range(10)]
    sweep(pts_b, rads_b, pick(['386443', '63873b', '70883c']), n=8)
    for j in range(1, 9):
        px, py, pz = pts_b[j]
        lathe(px, py - 0.015, pz, [(0, rads_b[j] * 1.24), (0.03, rads_b[j] * 1.24)], 'a9bb5b', n=8)
        if j < 3:
            continue
        turn = r(0, 2 * pi)
        end = Vector((px + cos(turn) * 0.49, py + 0.25, pz + sin(turn) * 0.49))
        pole((px, py, pz), end, 0.016, '44623d', 5, 0.008)
        for i in range(18):
            a = turn + r(-1.3, 1.3)
            p = Vector((px, py, pz)).lerp(end, r(0.42, 1.12))
            q = p + Vector((cos(a) * 0.29, r(-0.13, 0.11), sin(a) * 0.29))
            v = Vector((-0.028 * sin(a), 0.023, 0.028 * cos(a)))
            blade(p,(q-p)*1.32-Vector((0,.14,0)),.037,.078,pick(green[1:]))
part('BambooGrove')

# ---------------- WinterTree & Pine (keep lush enough for Godot WEB_LOD!) ----------------
for bare in (True, False):
    core = Vector((0, -0.05, 0))
    trunk_pts = [tuple(core)]
    trunk_rads = [0.188]
    for j in range(1, 7):
        head = core + Vector((r(-0.20, 0.20), 0.68, r(-0.08, 0.08)))
        trunk_pts.append(tuple(head))
        trunk_rads.append(max(0.035, 0.188 - j * 0.025))
        if j >= 2:
            for k in range(3):
                a = j * 2.4 + k * 2.1
                b_len = 1.48 - j * 0.15
                mid_b = head + Vector((cos(a) * b_len * 0.52, 0.18, sin(a) * b_len * 0.52))
                end_b = head + Vector((cos(a) * b_len, 0.34, sin(a) * b_len))
                sweep([tuple(head), tuple(mid_b), tuple(end_b)], [0.072, 0.046, 0.024], '59402f', n=7)
                for s in (-1, 1):
                    tip = end_b + Vector((cos(a + s) * 0.38, 0.36, sin(a + s) * 0.38))
                    pole(end_b, tip, 0.030, '593c2c', 6, 0.009)
                    if bare:
                        pole(tip, tip + Vector((0.14 * s, 0.38, -0.08)), 0.015, wood, 5, 0.004)
                    else:
                        pine_bough(tuple(tip), a + s * 0.35, r(0.46, 0.72), r(0.46, 0.62), pine_pal)
        core = head
    sweep(trunk_pts, trunk_rads, '533d30', n=12)
    # Root flare buttresses gripping earth
    for ri in range(4):
        ra = ri * pi * 0.5 + 0.3
        sweep([(0, 0.45, 0), (cos(ra) * 0.22, 0.10, sin(ra) * 0.22), (cos(ra) * 0.38, -0.07, sin(ra) * 0.38)],
              [0.095, 0.068, 0.028], '4c3527', n=7)
    part('WinterTree' if bare else 'Pine')

# ---------------- Maple ----------------
tree(0, 0, 3.7, maple)
part('Maple')

# ---------------- Bush (lush multi-layered shrub, rich enough for Godot WEB_LOD!) ----------------
for j in range(10):
    ang = j * 2 * pi / 10
    rad = 0.22 + (0.14 if j % 2 else 0.0)
    spray(cos(ang) * rad, 0.28 + (0.12 if j % 2 else 0.0), sin(ang) * rad * 0.88,
                 r(0.28, 0.39), r(0.22, 0.32), r(0.26, 0.36), green, twigs=7, leaves_per=10)
for j in range(5):
    ang = j * 2 * pi / 5 + 0.3
    spray(cos(ang) * 0.16, 0.50 + r(-0.04, 0.08), sin(ang) * 0.14,
                 r(0.26, 0.34), r(0.20, 0.26), r(0.24, 0.32), green[1:], twigs=7, leaves_per=10)
for j in range(28):
    a = r(0, 2 * pi)
    dd = r(0.18, 0.55)
    bx, bz = cos(a) * dd, sin(a) * dd * 0.85
    by = r(0.18, 0.54)
    pole((bx * 0.5, 0.08, bz * 0.5), (bx, by, bz), 0.018, '4c3626', 5, 0.008)
    pole((bx, by, bz), (bx + cos(a) * 0.14, by + 0.09, bz + sin(a) * 0.12), 0.042, pick(green[1:]), 6, 0.01)
part('Bush')

# ---------------- Sedge & Wildflowers ----------------
for flowering in (False, True):
    for j in range(26):
        x, z = r(-0.46, 0.46), r(-0.41, 0.41)
        for i in range(3):
            ang = r(0, 2 * pi)
            h_ = r(0.10, 0.28)
            bend = r(0.06, 0.14)
            sweep([
                (x, -0.019, z),
                (x + cos(ang) * bend * 0.45, h_ * 0.58, z + sin(ang) * bend * 0.45),
                (x + cos(ang) * bend, h_, z + sin(ang) * bend),
            ], [0.021, 0.013, 0.003], pick(green[1:]), n=5)
        if flowering and j % 2:
            petal_ring(x, 0.25, z, 5, 0.016, 0.068, 0.028, pick(['e58797', 'fff4ca', 'e3aa37', 'ef9b8f']), width=0.58)
            lathe(x, 0.255, z, [(0, 0.028), (0.024, 0.014)], 'ffd053', n=8)
    part('Wildflowers' if flowering else 'Sedge')

# ---------------- Lotus ----------------
for j in range(9):
    x, z = r(-0.42, 0.42), r(-0.36, 0.36)
    lathe(x, 0.0, z, [(0, 0.02), (0.02, r(0.11, 0.25)), (0.032, r(0.10, 0.23))], pick(green), n=14)
    if j % 3 == 1:
        petal_ring(x, 0.025, z, 8, 0.04, 0.145, 0.12, 'e77498', width=0.45)
        petal_ring(x, 0.075, z, 6, 0.02, 0.095, 0.13, 'ffdbdb', width=0.48)
        lathe(x, 0.07, z, [(0, 0.035), (0.06, 0.025)], 'f0b842', n=8)
part('Lotus')

# ---------------- Crag & Karst ----------------
slate = ['37404d', '3a414c', '555761', '56626a', '656775']
for moss in (True, False):
    for k in range(4):
        x, z = (k % 2 - 0.5) * 0.51, (k // 2 - 0.5) * 0.51
        h = r(0.65, 1.02)
        a = r(0, 2 * pi)
        def ring(y, rad):
            points = []
            for i in range(20):
                angle = i*pi/10 + a
                width = rad*(.94+.095*sin(3*angle+y)+.086*cos(5*angle))
                points.append((x+width*cos(angle)+.06*y,
                               y+.043*sin(angle*3)+r(-.014,.014),z+width*sin(angle)))
            return points
        last = ring(-0.62, 0.49)
        for j, (y, sz) in enumerate([(0.34, 0.46), (0.48, 0.41), (0.84, 0.43), (1.0, 0.28)]):
            high = ring(h * y, sz)
            tint = pick(slate if not moss else ['646156', '686755', '7b7860', '837f71'])
            ledge = [(x+(xx-x)*1.043,yy-.058,z+(zz-z)*1.043) for xx,yy,zz in high]
            solid(last,ledge,shade_col(tint,.81))
            solid(ledge,high,pick(green[1:4]) if moss and j == 3 else shade_col(tint,1.14))
            if moss and j in (1,3):
                for q in range(1,20,4):
                    root = Vector(high[q])
                    for m in range(4):
                        tip = Vector(ledge[(q+m)%20])
                        blade(root.lerp(tip,.75), Vector((.04*cos(m),-.05-.07*sin(q+m)**2,
                              .036*sin(q))),.021,.019,green[1+(q+m)%3],False)
            last = high
    part('Crag' if moss else 'Karst')

# ---------------- CavePortal ----------------
for i in range(13):
    a = i * pi / 12
    pole((2.10 * cos(a), 0.02 + 2.75 * sin(a), -0.15), (1.56 * cos(a), 0.02 + 2.15 * sin(a), 0),
         r(0.54, 0.76), pick(slate), n=8, tip=0.40)
box(0, 1.14, -0.48, 3.21, 2.36, 0.12, '10141d')
trim(0, 2.66, 0.57, 2.17, 0.59)
for s in (-1, 1):
    lantern(s * 1.46, 1.87, 0.51, 0.90)
part('CavePortal')

# ---------------- Spar (Faceted Crystal Cluster) ----------------
for j in range(6):
    a = j * pi / 3
    pole((0.15 * cos(a), 0, 0.15 * sin(a)), (0.44 * cos(a), r(0.35, 1.10), 0.44 * sin(a)),
         0.145, pick(['427e99', '71bcd6', '7b90c8']), n=6, tip=0.012)
part('Spar')

# ---------------- Headstone & Stele ----------------
for round_top in (True, False):
    for j in range(3):
        cbox(0, 0.08 + j * 0.14, 0, 1.22 - j * 0.14, 0.157, 0.78 - j * 0.15, pick(stone), ch=0.02)
    cbox(0, 0.91, 0, 0.72, 1.08, 0.36, stone[1], ch=0.022)
    if round_top:
        pole((0, 1.41, -0.18), (0, 1.41, 0.18), 0.36, stone[1], n=20)
    else:
        cbox(0, 1.49, 0, 0.94, 0.16, 0.56, stone[3], ch=0.02)
        cbox(0, 1.61, 0, 0.77, 0.12, 0.41, stone[0], ch=0.018)
    cbox(0, 0.98, 0.186, 0.51, 0.86, 0.032, stone[2], ch=0.008)
    for j in range(12):
        box(0, 0.63 + j * 0.06, 0.208, r(0.05, 0.17), 0.027, 0.016, '50504c')
    for side in (-1,1):
        for j in range(5):
            oval(side*.303,.625+j*.165,.179,.023,.054,.019,'726a5a',8,6)
    part('Headstone'  if round_top else 'Stele')

# ---------------- Chest ----------------
for j in range(6):
    cbox(0, 0.06 + 0.105 * j, 0, 1.09, 0.105, 0.72 - 0.054 * max(j - 3, 0), pick([red, wood]), ch=0.012)
for x in (-0.44, 0.44, 0):
    cbox(x, 0.33, 0, 0.063, 0.67, 0.74, gilt, 0.008)
cbox(0, 0.36, 0.381, 0.16, 0.19, 0.056, dark, 0.01)
pole((0, 0.35, 0.41), (0, 0.35, 0.45), 0.04, gilt, n=10)
part('Chest')

# ---------------- Counter ----------------
for i in range(3):
    cbox(0, 0.12 + 0.35 * i, 0, 1, 0.14, 0.87, wood, 0.014)
cbox(0, 0.446, 0, 0.97, 0.83, 0.77, '854128', 0.014)
for x in (-0.45, 0, 0.45):
    cbox(x, 0.44, 0.40, 0.046, 0.77, 0.05, dark, 0.008)
for y in (0.25, 0.68):
    cbox(0, y, 0.41, 1, 0.048, 0.044, gilt, 0.006)
cbox(0, 0.93, 0, 1, 0.12, 1.013, 'aa6841', 0.016)
part('Counter')

# ---------------- CanopyBed & Bed ----------------
for canopy in (True, False):
    cbox(0, 0.31, 0, 2.81, 0.54, 1.51, wood, 0.022)
    cbox(0, 0.61, 0, 2.72, 0.16, 1.47, 'f1d3a1', 0.02)
    cbox(0.25, 0.71, 0, 2.08, 0.14, 1.42, '318087', 0.02)
    for x in (-0.70, -0.63, 1.07, 1.17):
        box(x, 0.788, 0, 0.044, 0.018, 1.42, gilt)
    cbox(-1.0, 0.76, 0, 0.38, 0.18, 1.11, plaster, 0.03)
    for s in (-1, 1):
        for t in (-1, 1):
            pole((s * 1.37, 0, 0.72 * t), (s * 1.37, 2.46 if canopy else 0.83, 0.72 * t), 0.070, dark, n=12, tip=0.064)
            lathe(s * 1.37, 0.80 if not canopy else 0.68, 0.72 * t, [(0, 0.088), (0.06, 0.095), (0.11, 0.06)], gilt, n=10)
        if canopy:
            cbox(1.21 * s, 1.58, 0.77, 0.33, 1.74, 0.06, red, 0.012)
            cbox(1.21 * s, 1.48, 0.78, 0.34, 0.087, 0.09, gilt, 0.012)
    if canopy:
        cbox(0, 2.49, 0, 3.06, 0.18, 1.77, red, 0.022)
        cbox(0, 1.56, -0.72, 2.68, 1.84, 0.08, 'ac5839', 0.016)
        for x in range(-6, 7):
            cbox(x * 0.21, 2.30, 0.75, 0.20, 0.20, 0.10, gilt, 0.01)
    part('CanopyBed' if canopy else 'Bed')

# ---------------- Furnace (Hero Bronze Three-Legged Incense Burner / 丹炉) ----------------
for s in (-1, 1):
    # Swept curved lion-claw bronze legs
    for t in (-1, 1):
        sweep([
            (s * 0.88, 0.02, t * 0.66),
            (s * 0.80, 0.38, t * 0.58),
            (s * 0.61, 0.98, t * 0.48),
        ], [0.105, 0.125, 0.165], '776037', n=10)
        cbox(s * 0.88, 0.05, t * 0.66, 0.22, 0.10, 0.20, gilt, 0.018)
    # Swept curved twin dragon-ear handles (冲耳)
    sweep([
        (s * 0.98, 1.24, 0),
        (s * 1.22, 1.54, 0),
        (s * 1.19, 2.12, 0),
        (s * 1.02, 2.18, 0),
    ], [0.09, 0.095, 0.085, 0.06], gilt, n=10)
bronze = '427266'
band(0, 0, 0.42, [
    (0.25, 0.54, 0.96, bronze),
    (0.13, 0.96, 1.02, gilt),
    (0.36, 1.02, 1.08, bronze),
    (0.29, 1.08, 0.89, '34564f'),
    (0.11, 0.94, 0.94, gilt),
    (0.19, 0.88, 0.87, bronze),
    (0.08, 0.95, 0.95, gilt),
    (0.17, 0.89, 0.73, 'a87532'),
    (0.26, 0.74, 0.46, bronze),
    (0.16, 0.46, 0.27, gilt),
    (0.25, 0.24, 0.38, bronze),
    (0.27, 0.38, 0.03, gilt),
], sides=24)
petal_ring(0, 1.88, 0, 12, 0.52, 0.78, 0.16, gilt)
for j in range(16):
    a = j * pi / 8
    x, z = cos(a), sin(a)
    post(x * 1.04, z * 1.04, 0.89, 0.22, 0.061, gilt, n=8)
    post(x * 0.81, z * 0.81, 1.69, 0.10, 0.059, 'ff7221', n=8, emissive=True)
# Glowing curved ember bed dish & flickering tongues beneath cauldron
lathe(0, 0.04, 0, [(0, 0.42), (0.08, 0.56), (0.14, 0.50)], dark, n=16)
lathe(0, 0.12, 0, [(0, 0.48), (0.08, 0.44), (0.18, 0.28), (0.28, 0.08)], 'ff6121', n=14, emissive=True)
for j in range(6):
    a = j * pi / 3
    sweep([
        (0.26 * cos(a), 0.16, 0.26 * sin(a)),
        (0.22 * cos(a) + 0.04, 0.30, 0.22 * sin(a)),
        (0.14 * cos(a), 0.44, 0.14 * sin(a)),
    ], [0.09, 0.06, 0.015], 'ff7e24', n=7, emissive=True)
for j in range(16):
    a = j*pi/8
    pts = [(1.067*cos(a+t*.014),1.18+.077*cos(t*.45),1.067*sin(a+t*.014)) for t in range(-10,11)]
    sweep(pts,[.015]*len(pts),gilt,6)
    oval(.936*cos(a),1.598,.936*sin(a),.036,.032,.036,'d29943',8,5)
part('Furnace')

# ---------------- Vessel & Gourd ----------------
jar(0, 0, 0, 1.42, '40706d')
part('Vessel')

# Smooth waisted Taoist medicine gourd (葫芦) with red silk cord & stopper
lathe(0, 0, 0, [
    (0.00, 0.08), (0.06, 0.19), (0.14, 0.245), (0.24, 0.23), (0.34, 0.15),
    (0.45, 0.095), (0.54, 0.14), (0.61, 0.162), (0.70, 0.145), (0.78, 0.08), (0.83, 0.044),
], 'dfa042', n=20)
lathe(0, 0.42, 0, [(0, 0.105), (0.06, 0.105)], red, n=16)
lathe(0, 0.82, 0, [(0, 0.050), (0.09, 0.050)], red, n=12)
lathe(0, 0.90, 0, [(0, 0.018), (0.66, 0.014)], wood, n=10)
part('Gourd')

# ---------------- Seat ----------------
lathe(0, 0, 0, [(0, 0.39), (0.13, 0.40), (0.14, 0.36)], gilt, n=20)
lathe(0, 0.12, 0, [(0, 0.38), (0.12, 0.40), (0.145, 0.34)], red, n=20)
part('Seat')

# ---------------- Screen ----------------
for i in (-1, 0, 1):
    cbox(i * 0.62, 0.98, 0, 0.615, 1.87, 0.088, wood, 0.014)
    lattice(i * 0.62, 1.06, 0.051, 0.49, 1.42)
part('Screen')

# ---------------- Immortal (Deity Statue on Lotus Throne with Flaming Aureole Halo) ----------------
band(0, 0, 0, [
    (0.31, 0.90, 0.90, '785b41'),
    (0.27, 0.91, 0.74, gilt),
    (0.19, 0.77, 0.81, 'b58543'),
    (1.22, 0.76, 0.44, 'ba8642'),
    (0.44, 0.46, 0.64, gilt),
    (0.46, 0.64, 0.36, 'b27e3b'),
    (0.12, 0.24, 0.22, gilt),
    (0.16, 0.23, 0.31, 'e3ad58'),
    (0.24, 0.32, 0.31, 'e3ad58'),
    (0.16, 0.31, 0.22, 'd7a14a'),
    (0.12, 0.27, 0.30, dark),
    (0.28, 0.26, 0.34, '956630'),
    (0.16, 0.36, 0.22, gilt),
    (0.16, 0.18, 0.10, gilt),
], sides=22)
petal_ring(0, 0.36, 0, 12, 0.72, 0.94, 0.26, gilt)
petal_ring(0, 0.56, 0, 12, 0.66, 0.85, 0.22, 'e3ad58', flip=True)
# Flowing draped sleeves & folded hands holding jade tablet
for s in (-1, 1):
    sweep([(0.46 * s, 2.46, 0), (0.60 * s, 1.84, 0.32), (0.56 * s, 1.40, 0.54)], [0.22, 0.28, 0.34], '9b6531', n=10)
    sweep([(0.48 * s, 1.54, 0.57), (0.28 * s, 1.84, 0.66), (0.05 * s, 2.10, 0.70)], [0.19, 0.14, 0.10], gilt, n=10)
    for j in range(5):
        a = s*(.16+j*.245)
        sweep([(sin(a)*r0,h,cos(a)*r0) for h,r0 in [(.79,.74),(1.24,.683),(1.65,.572),
                (1.96,.46),(2.24,.548)]],[.042,.063,.043,.024,.01],'d49b48',8)
    sweep([(s*.046,3.29,.322),(s*.122,3.27,.312),(s*.194,3.299,.258)],[.008,.016,.005],dark,8)
    sweep([(s*.04,3.34,.327),(s*.127,3.386,.304),(s*.22,3.36,.242)],[.018,.024,.008],'704328',9)
    oval(s*.29,3.20,.06,.053,.112,.054,gilt)
    for j in range(5):
        sweep([(s*(.03+j*.042),3.106,.277-j*.012),(s*(.05+j*.039),2.91,.414),
               (s*(.03+j*.018),2.42+.053*j,.485)], [.044,.05,.008],'885025',9)
    for j in range(4):
        oval(s*(.039+.023*j),2.087,.785,.018,.069,.031,'dfab61',10,6)
oval(0,3.21,.315,.044,.077,.054,'be8434')
cbox(0,2.202,.734,.128,.563,.052,'6b9882',.011)
pole((0, 2.92, 0.32), (0, 2.25, 0.54), 0.15, '643f27', n=10, tip=0.015)
# Serene sculpted Taoist crown & full golden mandorla aureole halo (背光)
halo_pts = [(0.88 * cos(a), 3.36 + 1.12 * sin(a), -0.34) for a in [i * 2 * pi / 28 for i in range(29)]]
sweep(halo_pts, [0.068] * len(halo_pts), gilt, n=8)
for ri in range(12):
    ra = -0.25 * pi + ri * (1.5 * pi / 11)
    pole((0.88 * cos(ra), 3.36 + 1.12 * sin(ra), -0.34),
         (1.06 * cos(ra), 3.36 + 1.32 * sin(ra), -0.36), 0.038, gilt, n=6, tip=0.006)
# Overlapping lapels, embroidered cuffs and a scalloped inner halo.
for s in (-1,1):
    sweep([(s*.22,2.92,.265),(s*.38,2.64,.424),(s*.26,2.37,.569),
           (-s*.025,2.12,.64),(-s*.35,1.86,.366)],
           [.051,.083,.064,.069,.03],'663029',10)
    for i in range(4):
        z=.027*i
        sweep([(s*(.22+z),1.73,.759-z),(s*(.41+z),1.535,.902-z),
               (s*(.63+z),1.344+.038*i,.854-z),(s*(.86-z),1.409,.606)],
               [.022,.032,.027,.015],'784422' if i%2 else gilt,8)
    for i in range(6):
        oval(s*(.25-.035*i),3.689,.203+.021*i,.026,.13,.026,gilt,10,6)
    sweep([(s*.077,3.172,.31),(s*.153,3.112,.32),(s*.239,3.18,.22)],
           [.025,.032,.013],'c48b40',10)
for ri in range(24):
    a=ri*pi/12
    oval(.786*cos(a),3.36+.999*sin(a),-.33,.045,.052,.063,'f1c76b',10,6)
sweep([(.758*cos(i*pi/40),3.36+.973*sin(i*pi/40),-.356) for i in range(81)],
      [.026]*81,'824a28',8)
part('Immortal')

# ---------------- Lamp ----------------
post(0, 0, 0.54, 0.96, 0.016, dark, n=8)
lantern(0, 0, 0, 1.04)
part('Lamp')

# ---------------- Plaque ----------------
trim(0, 0, 0, 2.32, 0.62)
for s in (-1, 1):
    post(s * 0.94, 0, 0.31, 0.57, 0.014, gilt, n=8)
    post(s * 1.07, 0, -0.58, 0.27, 0.021, red, n=8)
part('Plaque')

# ---------------- WineRack ----------------
for i in range(6):
    cbox(0, 1.28 + i * 0.12, 0, 3.2 - i * 0.21, 0.103, 1.92 - i * 0.15, pick(tile), ch=0.014)
for x in (-1.18, 1.18):
    pole((x, 0, 0), (x, 1.28, 0), 0.058, wood, n=10, tip=0.052)
    lantern(x, 0.87, 0.21, 0.62)
cbox(0, 0.39, 0, 2.61, 0.81, 0.72, '69412e', ch=0.018)
for x in range(-4, 5):
    post(x * 0.277, 0, 0.41, 0.84, 0.024, gilt, n=8)
    jar(x * 0.266, 0.80, 0.13, r(0.42, 0.68), pick(['8e2f1d', '588780', 'b36138']))
part('WineRack')

# ---------------- Gravel & Petals ----------------
for flower in (False, True):
    for i in range(27 if flower else 11):
        x, z = r(-0.54, 0.54), r(-0.48, 0.48)
        sz = r(0.018, 0.070) if flower else r(0.024, 0.11)
        col = pick(['c84617', 'dbc063', 'a57325', 'e07d22']) if flower else pick(['937a59', 'c5ab7b', '88785c', 'b5a582'])
        pole((x, -0.01, z), (x, 0.018, z + 0.011), sz, col, n=6, tip=sz * 0.82)
    part("Petals" if flower else "Gravel", height_grad=False, ao_strength=0.06)

# ---------------- Fern ----------------
for i in range(28):
    a = r(0, 2 * pi)
    t = r(0.20, 0.58)
    p = Vector((0, 0.02, 0))
    q = Vector((t * cos(a), r(0.24, 0.60), t * sin(a)))
    v = Vector((-0.037 * sin(a), 0.033, 0.037 * cos(a)))
    blade(p,q-p,.041,.081,pick(green))
    for side in (-1,1):
        for k in range(1,7):
            f = k/8
            blade(p.lerp(q,f),q*.19+v*side*3*(1-f),.022,.024,pick(green))
part('Fern')

# ---------------- Cypress ----------------
for i in range(5):
    a = i * 2.51
    p = (0.09 * cos(a), -0.05, 0.09 * sin(a))
    q = (0.34 * cos(a), r(1.75, 3.24), 0.34 * sin(a))
    pole(p, q, 0.084, '493529', n=8, tip=0.022)
    for j in range(6):
        b = a + j * 2.29
        y = q[1] * (0.28 + j * 0.11)
        d = 0.74 - j * 0.085
        spray(q[0] + cos(b) * d * 0.25, y + 0.22, q[2] + sin(b) * d * 0.25,
                     d * 0.72, 0.34, d * 0.68, green[:4], twigs=6, leaves_per=9)
part('Cypress')

# ---------------- Beam ----------------
cbox(0, 0, 0, 1, 0.145, 0.137, wood, 0.014)
cbox(0, -0.067, 0, 1, 0.023, 0.152, gilt, 0.006)
part('Beam')

# ---------------- Valance ----------------
for s in (-1, 1):
    pole((s * 0.88, -0.43, 0), (s * 0.88, 0.73, 0), 0.081, wood, n=10, tip=0.078)
    cbox(s * 0.88, 0.73, 0, 0.22, 0.086, 0.25, gilt, 0.012)
for i in range(18):
    x = (i - 8.5) * 0.10
    upper = 0.67 - 0.074 * sin(x * 4)
    cbox(x, upper - 0.37, 0, 0.098, 0.74, 0.04, '923e23' if i % 6 else 'e3b754', 0.006)
part('Valance')

# ---------------- Railing ----------------
for y in (0.23, 0.57):
    cbox(0, y, 0, 1, 0.07, 0.09, stone[0], 0.012)
for x in (-0.48, -0.18, 0.18):
    pole((x, 0, 0), (x, 0.62, 0), 0.047, stone[3], n=10)
part('Railing')

# ---------------- Scree ----------------
for i in range(13):
    x, z = r(-0.50, 0.50), r(-0.44, 0.44)
    h = r(0.19, 0.77)
    a = r(0, pi)
    pts = [(x + cos(a + j * pi / 3) * r(0.23, 0.44), -0.33, z + sin(a + j * pi / 3) * r(0.21, 0.43)) for j in range(6)]
    pts2 = [(x + (u - x) * 0.71 + r(-0.11, 0.11), h + r(-0.17, 0.15), z + (w - z) * 0.66) for u, v, w in pts]
    strata = [(x1*.6+x2*.4, y1*.4+y2*.6, z1*.6+z2*.4) for (x1,y1,z1),(x2,y2,z2) in zip(pts,pts2)]
    solid(pts, strata, '595a51')
    solid(strata, pts2, pick(['555247', '716954', '858067', '76725a', '96876b']))
part('Scree')

# ---------------- OpenDoor ----------------
box(0, 1.27, 2.031, 1.87, 1.89, 0.09, '21191a')
cbox(0, 0.401, 2.09, 1.90, 0.115, 0.35, '654733', 0.015)
for s in (-1, 1):
    cbox(s * 0.82, 1.28, 2.09, 0.21, 1.78, 0.113, red, 0.014)
    for j in range(5):
        pole((s * 0.82, 0.68 + 0.28 * j, 2.15), (s * 0.82, 0.68 + 0.28 * j, 2.20), 0.042, gilt, n=10)
    for x in (0.35, 0.59):
        box(s * x, 0.74, 2.084, 0.042, 0.58, 0.015, '58372a')
part('OpenDoor')

# ---------------- TileHouse ----------------
house(0, 0, 4.5, False, ['343845', '3d4048', '5c5960', '494755', '566670'])
part('TileHouse')

# ---------------- Banner ----------------
pole((0, 0, 0), (0, 2.93, 0), 0.036, dark, n=10, tip=0.030)
cbox(0.32, 2.81, 0, 0.87, 0.059, 0.064, gilt, 0.01)
for i in range(7):
    x = 0.14 + i * 0.085
    y = 1.87 + 0.08 * sin(4 * x)
    z = 0.04 * sin(9 * x)
    box(x, y, z, 0.088, 1.52, 0.039, 'b72a1e' if i in (0, 6) else 'ecc371')
    box(x, y - 0.74, z, 0.09, 0.076, 0.05, red)
    post(x, z, y - 0.89, 0.13, 0.015, gilt, n=8)
part('Banner')

save('fmj')
