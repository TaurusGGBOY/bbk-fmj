"""Author reusable modules centred at their ground pivot. Layout in .blend is for inspection only."""
import sys
from pathlib import Path
sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from craft import *

def module(name, bevel=0, height_grad=True, ao_strength=0.16):
    item = finish(name, bevel, ao_strength=ao_strength, height_grad=height_grad)
    slot = len(bpy.context.scene.objects) - 1
    item.location = pt((slot % 3 * 8, 0, slot // 3 * 8))
    return item

def export_kit(name):
    save(name)
    for obj in list(bpy.context.scene.objects):
        bpy.data.objects.remove(obj, do_unlink=True)

# ---------------- Streets ----------------
house(0, 0, 5.35, True, tile)
module("Inn")

gate(0, 0)
module("Arch")

# Individually chamfered flagstones (top strictly y=0.0, symmetric XZ)
for i in range(4):
    for j in range(3):
        micro = r(-0.004, 0.0)
        cbox((j - 1) * 0.665, -0.081 + micro * 0.5, (i - 1.5) * 0.5, 0.658, 0.162 + micro, 0.491, pick(stone), ch=0.014)
module("Paving", height_grad=False, ao_strength=0.09)

# Ornate twin-lantern street lamp with carved stone plinth & curved scroll arm
cbox(0, 0.14, 0, 0.42, 0.28, 0.42, stone[1], 0.025)
cbox(0, 0.36, 0, 0.34, 0.18, 0.34, stone[0], 0.02)
lathe(0, 0.45, 0, [(0, 0.14), (0.08, 0.115), (0.14, 0.08)], stone[2], n=12)
pole((0, 0.54, 0), (0, 2.38, 0), 0.068, wood, n=12, tip=0.056)
lathe(0, 2.24, 0, [(0, 0.072), (0.06, 0.086), (0.12, 0.072)], gilt, n=12)
cbox(0, 2.36, 0, 1.24, 0.085, 0.105, dark, 0.012)
for s in (-1, 1):
    # Decorative curved iron scroll brackets under crossarm
    sweep([
        (0, 2.02, 0),
        (s * 0.18, 2.16, 0),
        (s * 0.34, 2.32, 0),
    ], [0.026, 0.022, 0.018], gilt, n=6)
    cbox(s * 0.60, 2.36, 0, 0.07, 0.11, 0.11, gilt, 0.01)
    lantern(s * 0.44, 1.92, 0, 0.94)
module("Lantern")

stall(0, 0, "9c3829")
module("Booth")

bridge(0).location = pt((16, 0, 8))
export_kit("street")

# ---------------- Indoor carpentry and furnishings ----------------
# Chamfered floorboards with end pegs (top strictly y=0.006, min=-0.18)
for k in range(8):
    zz = (k - 3.5) * 0.25
    cbox(0, -0.09, zz, 1.995, 0.18, 0.243, pick(['935534', '8d492e', '985a40', 'ae6a3d']), ch=0.010)
    for s in (-0.89, 0.89):
        post(s, zz, 0.0, 0.006, 0.022, dark, n=8)
module('Planks', height_grad=False, ao_strength=0.08)

# Plaster wall panel with ornate 回字纹 lattice windows, gilt column rings & silk lantern
box(0, 1.86, 0, 3.98, 3.72, 0.28, plaster)
for x in (-1.91, 1.91, 0):
    post(x, 0.19, 0, 3.77, 0.114, red, n=14)
    for y in (0.18, 3.13, 3.31):
        lathe(x, y, 0.19, [(0, 0.148), (0.06, 0.158), (0.12, 0.142)], gilt, n=14)
for y in (0.29, 0.78, 2.82, 3.36, 3.71):
    cbox(0, y, 0.22, 4.0, 0.14, 0.20, wood, 0.016)
for x in (-0.93, 0.93):
    lattice(x, 1.81, 0.21, 1.62, 1.81)
    # Carved dado cross-brace diamond accents
    for y in (1.21, 2.52):
        for n_ in range(7):
            xx = x + (n_ - 3) * 0.202
            for f in (-1, 1):
                pole((xx, y, 0.31), (xx + f * 0.10, y + 0.13, 0.31), 0.022, wood, 6)
lantern(0, 2.71, 0.50)
module('Window')

# Sculpted tea table with serving tray, lathed celadon teapot, tea cups & benches
for x in (-0.85, 0.85):
    for z in (-0.45, 0.45):
        cbox(x, 0.43, z, 0.115, 0.86, 0.115, dark, 0.014)
        cbox(x, 0.04, z, 0.145, 0.08, 0.145, gilt, 0.01)
    cbox(x, 0.53, 0, 0.145, 0.12, 1.04, wood, 0.014)
for i in range(6):
    cbox(0, 0.85, (i - 2.5) * 0.21, 2.10, 0.13, 0.205, wood if i % 2 else '8e4a29', ch=0.014)
# Carved apron skirt beneath tabletop
for z in (-0.52, 0.52):
    cbox(0, 0.72, z, 1.72, 0.10, 0.06, dark, 0.008)
# Wooden tea tray
cbox(-0.12, 0.93, 0.04, 1.36, 0.036, 0.68, '583222', 0.008)
# Smooth lathed celadon teapot with curved spout & handle
tp_x, tp_z = 0.21, -0.10
lathe(tp_x, 0.945, tp_z, [
    (0.0, 0.11), (0.04, 0.17), (0.12, 0.205), (0.21, 0.185),
    (0.28, 0.115), (0.31, 0.125), (0.33, 0.09), (0.36, 0.025),
], '4b847d', n=16)
lathe(tp_x, 1.29, tp_z, [(0, 0.035), (0.04, 0.045), (0.065, 0.02)], gilt, n=10)
sweep([(tp_x - 0.15, 1.08, tp_z), (tp_x - 0.26, 1.16, tp_z), (tp_x - 0.30, 1.27, tp_z)], [0.034, 0.024, 0.017], '4b847d', n=8)
sweep([(tp_x + 0.15, 1.22, tp_z), (tp_x + 0.27, 1.19, tp_z), (tp_x + 0.28, 1.06, tp_z), (tp_x + 0.16, 1.02, tp_z)], [0.024, 0.022, 0.022, 0.024], '4b847d', n=8)
# Three porcelain tea cups with dark tea liquid inside
for cx_, cz_ in [(-0.62, 0.16), (-0.30, 0.18), (0.38, 0.18)]:
    lathe(cx_, 0.945, cz_, [(0, 0.06), (0.055, 0.085), (0.09, 0.102)], 'e7d6ab', n=12)
    lathe(cx_, 1.015, cz_, [(0, 0.080), (0.012, 0.080)], 'a7632f', n=12)
# Flanking low benches with chamfered tops & angled stretcher rails
for z in (-0.97, 0.97):
    cbox(0, 0.42, z, 1.83, 0.115, 0.38, wood, 0.016)
    for x in (-0.72, 0.72):
        cbox(x, 0.21, z, 0.12, 0.42, 0.30, dark, 0.012)
    cbox(0, 0.17, z, 1.38, 0.06, 0.08, dark, 0.008)
module('TeaTable', ao_strength=0.14)

# Chamfered apothecary / wine cabinet with varied lathed glazed jars & scroll bundles
for s in (-1, 1):
    cbox(s * 1.28, 1.45, 0, 0.15, 2.90, 0.83, wood, 0.018)
cbox(0, 1.48, -0.40, 2.53, 2.75, 0.09, '5c3429', 0.01)
cbox(0, 2.86, 0.02, 2.74, 0.12, 0.92, dark, 0.018)
for j in range(5):
    cbox(0, 0.23 + 0.64 * j, 0, 2.68, 0.088, 0.86, wood, 0.012)
    if j == 4:
        break
    for i in range(5):
        ix = (i - 2) * 0.47
        iy = 0.275 + 0.64 * j
        if (i + j) % 5 == 0:
            # Stacked rolled scrolls
            for k in range(3):
                pole((ix - 0.14, iy + 0.06 + k * 0.075, -0.04 + k * 0.05),
                     (ix + 0.16, iy + 0.06 + k * 0.075, -0.04 + k * 0.05), 0.042, 'e8d7a8', n=10)
                pole((ix - 0.16, iy + 0.06 + k * 0.075, -0.04 + k * 0.05),
                     (ix - 0.14, iy + 0.06 + k * 0.075, -0.04 + k * 0.05), 0.046, gilt, n=10)
        else:
            jar(ix, iy, 0.017, r(0.56, 0.88), pick(['607f77', 'e9c78d', 'ac5e3b', '48707d']))
module('Cabinet')

# Carved multi-stepped incense altar with brass lotus candlesticks & incense burner
for i in range(4):
    cbox(0, 0.12 + 0.23 * i, 0, 3.65 - 0.36 * i, 0.24, 1.65 - 0.18 * i, pick(stone), ch=0.022)
for x in (-0.81, 0.81):
    # Turned gilded lotus candlestick
    lathe(x, 0.96, 0, [
        (0.0, 0.15), (0.08, 0.11), (0.28, 0.055), (0.58, 0.088),
        (0.84, 0.06), (0.98, 0.14), (1.04, 0.12),
    ], gilt, n=12)
    petal_ring(x, 1.94, 0, 8, 0.09, 0.16, 0.10, gilt)
    # Tapered crimson wax candle
    pole((x, 2.0, 0), (x, 2.15, 0), 0.095, red, n=12, tip=0.086)
    # Swirling candle flame (warm emissive orange-gold)
    sweep([(x, 2.13, 0), (x + 0.012, 2.26, 0.008), (x, 2.41, 0)], [0.075, 0.055, 0.008], 'ff7e24', n=8, emissive=True)
# Central ornate bronze/gilt incense censer + glowing joss sticks
lathe(0, 0.96, 0, [
    (0.0, 0.36), (0.08, 0.41), (0.19, 0.35), (0.26, 0.44), (0.31, 0.41),
], dark, n=18)
lathe(0, 1.18, 0, [(0, 0.42), (0.05, 0.445), (0.10, 0.42)], gilt, n=18)
for x in (-0.14, 0, 0.14):
    pole((x, 1.24, 0), (x * 1.1, 1.78, 0), 0.021, red, n=8)
    lathe(x * 1.1, 1.77, 0, [(0, 0.026), (0.04, 0.012)], 'ff6224', n=8, emissive=True)
for i in range(24):
    a = i*pi/12
    oval(.411*cos(a),1.19,.411*sin(a),.019,.024,.019,'e3b95b',8,5)
module('Altar')
export_kit('interior')

# ---------------- Mountain trail ----------------
def cliff(x, z, w, h, palette, strata=5):
    """Stratified stepped karst rock outcrop with organic bevelled fracture planes."""
    rings = []
    for k in range(strata):
        t = k / (strata - 1)
        # Stepped shelf narrowing upward
        spread = [1.14, 1.04, 0.88, 0.72, 0.48][min(k, 4)] if strata == 5 else (1.14 - 0.66 * (t ** 1.1))
        segs = 20
        ring = []
        for j in range(segs):
            ang = j * 2 * pi / segs
            jit = 0.84 + 0.30 * sin(ang * 3 + k * 1.9 + x * 1.3)
            ring.append((
                x + w * spread * cos(ang) * jit,
                h * t + r(-0.09, 0.09) - 0.22,
                z + 0.84 * w * spread * sin(ang) * jit,
            ))
        rings.append(ring)
    for i in range(strata - 1):
        lip = [(x+(xx-x)*1.035,yy-.055,z+(zz-z)*1.035) for xx,yy,zz in rings[i+1]]
        hue = pick(palette)
        solid(rings[i],lip,shade_col(hue,.74))
        solid(lip,rings[i+1],shade_col(hue,1.08))

for i in range(4):
    cliff((i - 1.5) * 0.78, r(-0.32, 0.32), r(0.53, 0.91), r(1.34, 3.1), stone[:4])
module('Stone')

tree(0, 0, 4.43, green)
module('Laurel')

# Meadow turf base with curving grass blades & sculpted multi-petal wildflowers
box(0, -0.114, 0, 2, 0.22, 2, '688042')
for j in range(42):
    x, z = r(-0.96, 0.96), r(-0.96, 0.96)
    for i in range(3):
        ang = r(0, 2 * pi)
        h_ = r(0.10, 0.28)
        bend = r(0.08, 0.19)
        sweep([
            (x, -0.02, z),
            (x + cos(ang) * bend * 0.45, h_ * 0.55, z + sin(ang) * bend * 0.45),
            (x + cos(ang) * bend, h_, z + sin(ang) * bend),
        ], [0.028, 0.017, 0.004], pick(green[1:]), n=4)
    if j % 4 == 0:
        fc = pick(['e8b846', 'f2deaa', 'eee6df', 'efa2aa'])
        petal_ring(x, 0.17, z, 5, 0.016, 0.064, 0.025, fc, width=0.55)
        lathe(x, 0.175, z, [(0, 0.026), (0.022, 0.016)], 'f0a928', n=7)
module('Meadow', height_grad=False, ao_strength=0.10)

# Chamfered mountain boardwalk trail with crossbeams & double guardrails
for i in range(12):
    cbox((i - 5.5) * 0.332, -0.09, 0, 0.317, 0.18, 2.41, pick(['9a5c3d', 'a97950', wood]), ch=0.014)
for i in (-1, 1):
    cbox(0, -0.32, 1.03 * i, 4.0, 0.34, 0.16, dark, 0.015)
    for x in (-1.8, 0, 1.8):
        cbox(x, -0.675, 1.08 * i, 0.16, 2.91, 0.16, wood, 0.018)
        cbox(x, 0.79, 1.08 * i, 0.21, 0.07, 0.21, gilt, 0.012)
    cbox(0, 0.71, 1.08 * i, 4.0, 0.10, 0.12, dark, 0.012)
module("Trail", ao_strength=0.14)

# Carved directional signpost with stone collar, notched arrow boards & brass nail studs
cbox(0, 0.09, 0, 0.34, 0.18, 0.34, stone[1], 0.02)
pole((0, 0.16, 0), (0, 2.00, 0), 0.084, wood, n=12, tip=0.074)
cbox(0, 2.01, 0, 0.24, 0.06, 0.24, dark, 0.01)
for y, f in [(1.28, 1), (1.71, -1)]:
    cbox(0, y, 0.08, 1.38, 0.32, 0.09, wood, 0.012)
    for j in (1, -1):
        pole((f * 0.48, y + j * 0.14, 0.15), (f * 0.70, y, 0.15), 0.030, gilt, 8)
    for j in (-1, 0, 1):
        box(j * 0.19, y, 0.135, 0.094, 0.045, 0.014, 'd9b374')
    for bx in (-0.52, 0.52):
        pole((bx, y, 0.125), (bx, y, 0.15), 0.018, gilt, 8)
module("Marker")
export_kit("ridge")

# ---------------- Karst, steps and torch baskets ----------------
cave = ['2c3940', '4b505a', '465260', '514956', '686368']
box(0, -0.107, 0, 2, 0.2, 2, cave[1])
for i in range(9):
    micro = r(-0.004, 0.0)
    cbox((i % 3 - 1) * 0.663, -0.061 + micro * 0.5, (i // 3 - 1) * 0.666, 0.661, 0.121 + micro, 0.662, pick(cave), ch=0.018)
module('Slate', height_grad=False, ao_strength=0.10)

for i in range(9):
    x = (i - 4) * 0.49
    cliff(x, 0, r(0.56, 1.04), r(3.45, 5.05), cave, strata=6)
    # Tapered hanging limestone stalactites along upper overhangs
    for s_i in range(2):
        ox = x + r(-0.18, 0.18)
        pole((ox, 3.85, 0.47 + r(-0.1, 0.15)), (ox, r(1.67, 3.0), 0.78), r(0.14, 0.34), pick(cave), n=8, tip=0.018)
module('Cliff')

# Fluted karst cavern column with basal buttress stalagmites
lathe(0, -0.10, 0, [
    (0.0, 0.62), (0.45, 0.54), (1.0, 0.42), (1.6, 0.36), (2.2, 0.45),
    (2.9, 0.38), (3.5, 0.49), (4.1, 0.56), (4.50, 0.58),
], pick(cave), n=14, lobes=7, lobe_amp=0.11)
for i in range(11):
    a = i * pi * 2 / 11
    pole((0.56 * cos(a), -0.14, 0.56 * sin(a)), (0.34 * cos(a), r(0.55, 1.48), 0.34 * sin(a)), 0.148, pick(cave), n=8, tip=0.022)
module('Pillar')

# Wrought-iron brazier torch basket with curved ribs, coal bed & swirling flame tongues
lathe(0, 0, 0, [(0, 0.32), (0.08, 0.31), (0.18, 0.24), (0.24, 0.15)], dark, n=12)
pole((0, 0.20, 0), (0, 1.46, 0), 0.088, wood, n=10, tip=0.075)
lathe(0, 1.24, 0, [(0, 0.11), (0.07, 0.16), (0.13, 0.13)], dark, n=12)
for j in range(6):
    a = j * pi / 3
    ca, sa = cos(a), sin(a)
    sweep([
        (0.09 * ca, 1.22, 0.09 * sa),
        (0.24 * ca, 1.44, 0.24 * sa),
        (0.28 * ca, 1.66, 0.28 * sa),
    ], [0.028, 0.026, 0.024], dark, n=6)
    # Curved swirling flame tongue (warm emissive)
    sweep([
        (0.12 * ca, 1.49, 0.12 * sa),
        (0.16 * ca + 0.04, 1.72, 0.16 * sa),
        (0.09 * ca + 0.06, r(1.86, 2.06), 0.09 * sa),
    ], [0.095, 0.062, 0.008], 'ff6e22', n=7, emissive=True)
lathe(0, 1.46, 0, [(0, 0.17), (0.06, 0.20), (0.14, 0.13), (0.31, 0.02)], 'ff9829', n=10, emissive=True)
module('Torch')

# Dressed chamfered stone stairs (preserving exact 3.0 x 2.28 x 0.96 bounds)
for j in range(6):
    cbox(0, 0.08 * (j + 1), (2.5 - j) * 0.38, 3.0, 0.16 * (j + 1), 0.38, pick(cave), ch=0.018)
module('Steps', ao_strength=0.14)

# Stepped dark-stone dais with chamfered lacquered relic chest
for j in range(3):
    cbox(0, 0.10 + j * 0.20, 0, 2.38 - 0.28 * j, 0.20, 1.84 - 0.18 * j, pick(cave), ch=0.022)
for j in range(6):
    cbox(0, 0.65 + j * 0.102, 0, 1.37, 0.102, 0.89 - 0.048 * max(j - 3, 0), wood if j % 2 else '874126', ch=0.012)
for x in (-0.52, 0.52, 0):
    cbox(x, 0.911, 0, 0.093, 0.65, 0.92, gilt, 0.01)
cbox(0, 0.90, 0.49, 0.21, 0.21, 0.076, dark, 0.012)
pole((0, 0.90, 0.52), (0, 0.90, 0.555), 0.042, gilt, n=10)
module('Plinth')
export_kit('cavern')

# ---------------- Canal modules ----------------
# Planked pier dock with chamfered boards, mooring bollards & braided rope lashings
for i in range(12):
    cbox(0, -0.09, (i - 5.5) * 0.25, 2.42, 0.18, 0.239, pick([wood, '935736', 'ae7451']), ch=0.012)
for x in (-1.14, 1.14):
    for z in (-1.29, 1.29):
        pole((x, -2.0, z), (x, 0.29, z), 0.108, dark, n=12, tip=0.104)
        cbox(x, 0.28, z, 0.23, 0.04, 0.23, wood, 0.008)
        for j in range(4):
            lathe(x, 0.04 + 0.045 * j, z, [(0, 0.125), (0.032, 0.125)], 'c19154', n=12)
module('Pier', ao_strength=0.14)

# Smoothly lofted Jiangnan sampan skiff with curved hull strakes, woven bamboo canopy, oar & bow lantern
segs_s = 20
def skiff_w(t): return 0.88 - 0.64 * t ** 4
def skiff_y(t): return 0.16 + 0.32 * t ** 4
for i in range(segs_s):
    t0 = (i / segs_s) * 2 - 1
    t1 = ((i + 1) / segs_s) * 2 - 1
    z0, z1 = t0 * 2.68, t1 * 2.68
    w0, w1 = skiff_w(t0), skiff_w(t1)
    y0, y1 = skiff_y(t0), skiff_y(t1)
    # Smoothly lofted hull bottom slab (subtle plank alternation)
    pcol = wood if i % 2 else '81432a'
    lo0 = [(-w0, y0 - 0.09, z0), (w0, y0 - 0.09, z0), (w0, y0 + 0.08, z0), (-w0, y0 + 0.08, z0)]
    lo1 = [(-w1, y1 - 0.09, z1), (w1, y1 - 0.09, z1), (w1, y1 + 0.08, z1), (-w1, y1 + 0.08, z1)]
    solid(lo0, lo1, pcol)
    # Smooth flared gunwale side walls & bright varnished rub-rails
    for s in (-1, 1):
        gw0 = [(s * (w0 - 0.07), y0 + 0.04, z0), (s * (w0 + 0.08), y0 + 0.04, z0),
               (s * (w0 + 0.10), y0 + 0.42, z0), (s * (w0 - 0.05), y0 + 0.42, z0)]
        gw1 = [(s * (w1 - 0.07), y1 + 0.04, z1), (s * (w1 + 0.08), y1 + 0.04, z1),
               (s * (w1 + 0.10), y1 + 0.42, z1), (s * (w1 - 0.05), y1 + 0.42, z1)]
        solid(gw0, gw1, '5e3421')
        rr0 = [(s * (w0 - 0.07), y0 + 0.41, z0), (s * (w0 + 0.12), y0 + 0.41, z0),
               (s * (w0 + 0.12), y0 + 0.48, z0), (s * (w0 - 0.07), y0 + 0.48, z0)]
        rr1 = [(s * (w1 - 0.07), y1 + 0.41, z1), (s * (w1 + 0.12), y1 + 0.41, z1),
               (s * (w1 + 0.12), y1 + 0.48, z1), (s * (w1 - 0.07), y1 + 0.48, z1)]
        solid(rr0, rr1, 'c28c4a')
# Interior transverse thwarts / seat benches
for tz in (-1.35, -0.45, 0.45, 1.35):
    tw = skiff_w(tz / 2.68) * 1.90
    ty = skiff_y(tz / 2.68) + 0.24
    cbox(0, ty, tz, tw, 0.055, 0.24, '9c6036', 0.01)
# Upturned bow & stern transom caps
for end_s in (-1, 1):
    ew = skiff_w(end_s) * 2.04
    ey = skiff_y(end_s) + 0.26
    cbox(0, ey, end_s * 2.68, ew, 0.42, 0.14, '5e3421', 0.016)
    cbox(0, ey + 0.21, end_s * 2.68, ew + 0.05, 0.07, 0.18, 'c28c4a', 0.012)
# Woven bamboo canopy with distinct arched ribs
for i in range(12):
    def arc(k, z):
        ang = k * pi / 12
        return (0.87 * cos(ang), 0.54 + 0.89 * sin(ang), z)
    p0, p1, p2, p3 = arc(i, -1.04), arc(i + 1, -1.04), arc(i + 1, 1.04), arc(i, 1.04)
    solid([p0, p1, p2, p3],
          [(q[0], q[1] + 0.048, q[2]) for q in (p0, p1, p2, p3)],
          '6b4a30' if i % 2 else '5c3e27')
    for z in (-1.04, -0.35, 0.35, 1.04):
        pole(arc(i, z), arc(i + 1, z), 0.042, 'ab733c', n=8)
# Resting wooden oar along port gunwale
sweep([(-0.78, 0.62, -1.35), (-0.72, 0.66, 0.0), (-0.62, 0.64, 1.25)], [0.032, 0.036, 0.028], '8c5a32', n=8)
cbox(-0.78, 0.61, -1.62, 0.14, 0.032, 0.58, 'a6703d', 0.008)
# Bow lantern pole + silk lantern
pole((0.64, 0.33, 1.78), (0.64, 1.91, 1.78), 0.044, wood, n=10, tip=0.034)
lantern(0.64, 1.37, 1.78, 0.68)
module('Skiff')

# Gracefully arching reed stalks with velvety cattail heads
for j in range(34):
    x, z = r(-0.68, 0.68), r(-0.46, 0.46)
    y = r(0.43, 1.18)
    lean = r(0.16, 0.30)
    sweep([
        (x, -0.63, z),
        (x + lean * 0.4, (y - 0.63) * 0.5, z + r(-0.05, 0.05)),
        (x + lean, y, z + r(-0.08, 0.08)),
    ], [0.052, 0.036, 0.020], pick(green), n=6)
    if j % 2:
        lathe(x + lean, y - 0.02, z, [
            (0.0, 0.028), (0.04, 0.052), (0.18, 0.050), (0.22, 0.022),
        ], '7e4c2a', n=8)
module('Reed')

# Stratified mossy river-bank boulders
for j in range(7):
    cliff(r(-0.55, 0.90), r(-0.34, 0.34), r(0.24, 0.46), r(0.42, 0.72), stone, strata=4)
for edge in (-1,1):
    cliff(.76*edge,.04*edge,.32,.48,stone,strata=4)
module('Shore')

# Exact water surface pool (4 x 4 x 0.112, top strictly y=0.0)
box(0, -0.056, 0, 4, 0.112, 4, '338985')
module('Pool', height_grad=False, ao_strength=0.0)
export_kit('water')
