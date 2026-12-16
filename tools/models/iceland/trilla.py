"""Iceland's working boats, with their insides: the trilla (an 8 m inshore gillnetter) and Húsavík's
whale-watching boat (an old 15 m oak boat). Both have a proper hull with bulwarks round a deck you
could stand on, and a wheelhouse you can sit in: open window frames (the game glazes them), a
console, a helm chair, the overhead shelf, a bench, oilskins on the hook by the door. The trilla's
working deck aft has the fish tubs, the net bin with its pile of net and floats, the stern roller,
the dan buoy; the whale boat's has benches for the passengers and a lookout up the mast.

The game builds what moves or lights up on top of this (scripts/trilla_cockpit.gd): the glass, the
wheel, the throttle, the gauges, the compass, the chart plotter and the sounder, the VHF, the nav
lights, the net hauler. It places them from the same numbers as here: the wheelhouse's "cabin
space" has its origin on the wheelhouse floor at the middle of the aft wall, +X to starboard, +Y up,
-Z forward (the boat's forward); in the boat that origin is at (0, DK, ZA) (see BOATS).

Coordinates below are the game's (x port, y up, z forward, origin on the waterline amidships) and
turned into Blender's (forward -Y) by B().
    python3 trilla.py        builds trilla_blue.glb, trilla_red.glb and whaleboat.glb
"""
import os, sys, math, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bmesh
from mathutils import Vector
import iceland
from iceland import mat, new_obj, select, apply_mods, displace, shade, smooth, join, export, ones, paint_faces
from iceland2 import tube, cube, loft

# kind: length, half beam, depth of keel, deck height, bulwark, bow rise, wheelhouse aft wall (ZA)
BOATS = {
    'trilla':    dict(L=8.2, hb=1.45, depth=0.95, DK=1.0, bul=0.5, rise=0.45, ZA=0.1),
    'whaleboat': dict(L=15.2, hb=2.75, depth=1.55, DK=1.35, bul=0.8, rise=0.7, ZA=1.6),
}
WH_W, WH_LEN, WH_H = 1.9, 2.3, 2.0        # the wheelhouse: outer width, length, floor to ceiling
WIN0, WIN1 = 0.95, 1.8                    # the window band, over the floor

def B(p): return (p[0], -p[2], p[1])

def gbox(name, size, c, m, bevel=0.0):
    return cube(name, (size[0], size[2], size[1]), B(c), m, bevel=bevel)

def gtube(name, pts, r, m, **kw):
    o = tube(name, [B(p) for p in pts], r, m, **kw)
    ones(o)
    return o

def gcyl(name, r, h, c, axis, m, segs=16, r2=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r, radius2=r if r2 is None else r2, depth=h)
    o = new_obj(name, bm)
    o.rotation_euler = {'y': (0, 0, 0), 'x': (0, math.pi / 2, 0), 'z': (math.pi / 2, 0, 0)}[axis]
    o.location = B(c)
    select(o); bpy.ops.object.transform_apply(location=True, rotation=True)
    o.data.materials.append(m); ones(o)
    return o

def gsphere(name, r, c, m, squash=1.0):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=9, radius=r)
    o = new_obj(name, bm)
    o.scale = (1, 1, squash)
    o.location = B(c)
    select(o); bpy.ops.object.transform_apply(location=True, scale=True)
    o.data.materials.append(m); ones(o)
    return o

def gtorus(name, R, r, c, m, upright=False):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=24, minor_segments=8,
                                     location=B(c), rotation=((math.pi / 2, 0, 0) if upright else (0, 0, 0)))
    o = bpy.context.view_layer.objects.active
    o.name = name
    o.data.materials.append(m); ones(o)
    return o

def open_box(parts, name, size, c, m, wall=0.03, fill=None, fill_m=None):
    """A tub or bin: a floor and four walls, open at the top; fill is how full (0..1) of fill_m."""
    sx, sy, sz = size
    x, y, z = c
    parts.append(gbox(name, (sx, wall, sz), (x, y - sy / 2 + wall / 2, z), m))
    for s in (-1, 1):
        parts.append(gbox(name, (wall, sy, sz), (x + s * (sx - wall) / 2, y, z), m))
        parts.append(gbox(name, (sx, sy, wall), (x, y, z + s * (sz - wall) / 2), m))
    if fill:
        parts.append(gbox(name + 'f', (sx - 2 * wall, 0.02, sz - 2 * wall), (x, y - sy / 2 + sy * fill, z), fill_m))

# ------------------------------------------------------------------ the hull
def hull(name, P, top_hex, stripe_hex, bottom_hex=0x9a2a22, inside_hex=0xcfd6d8, deck_hex=0x8a8f84):
    L, hb, depth, DK, bul, rise = P['L'], P['hb'], P['depth'], P['DK'], P['bul'], P['rise']
    z0 = -L * 0.475
    N = 30
    w = 0.08
    def half(t):
        if t < 0.45: return hb * (0.84 + 0.16 * math.sin(t / 0.45 * math.pi / 2))
        u = (t - 0.45) / 0.55
        return hb * max(0.015, 1.0 - u ** 2.1) ** 0.62
    def sheer(t): return DK + bul + rise * t ** 3
    def keel(t): return depth * (1.0 - 0.85 * max(0.0, (t - 0.68) / 0.32) ** 1.6)
    st = []
    for i in range(N + 1):
        t = i / N
        h, S, D = half(t), sheer(t), keel(t)
        hi = max(h - w, 0.006)
        di = DK if hi > 0.05 else S - 0.02
        ring = [(h, S), (h * 0.995, S - 0.11), (h * 0.985, S - 0.31), (h * 0.96, DK * 0.55), (h * 0.88, 0.0), (h * 0.78, -D * 0.3), (h * 0.62, -D * 0.58), (h * 0.4, -D * 0.82),
                (h * 0.18, -D * 0.96), (0.0, -D),
                (-h * 0.18, -D * 0.96), (-h * 0.4, -D * 0.82), (-h * 0.62, -D * 0.58), (-h * 0.78, -D * 0.3), (-h * 0.88, 0.0),
                (-h * 0.96, DK * 0.55), (-h * 0.985, S - 0.31), (-h * 0.995, S - 0.11), (-h, S),
                (-hi, S), (-hi, di + 0.06), (-hi * 0.9, di), (hi * 0.9, di), (hi, di + 0.06), (hi, S)]
        # the loft wants (blender y, [(x, z)]): game z -> blender -y
        st.append((-(z0 + t * L), [(x, y) for x, y in ring]))
    h = loft(name, st, mat('hull%x' % top_hex, top_hex))
    try:
        select(h); bpy.ops.object.shade_smooth_by_angle(angle=math.radians(38))
    except Exception:
        smooth(h)
    def t_of(p): return min(1.0, max(0.0, (-p.y - z0) / L))
    def outer(p, n): return p.x * n.x > 0.02 and abs(n.z) < 0.85
    paint_faces(h, mat('antifoul', bottom_hex), lambda p, n: p.z < 0.06 and n.z < 0.9)
    paint_faces(h, mat('stripe%x' % stripe_hex, stripe_hex), lambda p, n: outer(p, n) and sheer(t_of(p)) - 0.31 < p.z < sheer(t_of(p)) - 0.11)
    paint_faces(h, mat('inside%x' % inside_hex, inside_hex), lambda p, n: p.z > DK + 0.02 and p.x * n.x < -0.02 and abs(n.z) < 0.7)
    paint_faces(h, mat('deck%x' % deck_hex, deck_hex), lambda p, n: n.z > 0.8 and abs(p.z - DK) < 0.1)
    paint_faces(h, mat('cap', 0x6a4a30), lambda p, n: n.z > 0.8 and p.z > DK + 0.2)
    # a little darker down in the corner of deck and bulwark, and below the waterline
    shade(h, lambda p, n: (0.82,) * 3 if p.z < 0.0 else ((0.78 + 0.22 * min(1.0, (p.z - DK) / 0.25),) * 3 if p.z > DK - 0.01 and p.x * n.x <= 0.02 else (1, 1, 1)))
    return h, sheer, half

# ------------------------------------------------------------------ the wheelhouse
def wheelhouse(parts, P, white, kind):
    DK, ZA = P['DK'], P['ZA']
    def C(x, y, z): return (-x, DK + y, ZA - z)              # cabin space -> boat
    def cbox(nm, size, c, m, bevel=0.0): parts.append(gbox(nm, size, C(*c), m, bevel)); return parts[-1]
    t = 0.05
    hw = WH_W / 2
    lining = mat('lining', 0xe6e2d6)
    wood = mat('teak', 0x7a5232)
    blue = mat('vinyl', 0x24324e)
    rubber = mat('floor_mat', 0x2a2c2e)
    black = mat('black', 0x1a1b1d)
    # front wall: below and above the windows, the mullions between three panes
    cbox('wf', (WH_W, WIN0, t), (0, WIN0 / 2, -WH_LEN + t / 2), white)
    cbox('wf', (WH_W, WH_H - WIN1, t), (0, (WIN1 + WH_H) / 2, -WH_LEN + t / 2), white)
    for x in (-hw + 0.04, -0.31, 0.31, hw - 0.04):
        cbox('mul', (0.08, WIN1 - WIN0, t + 0.01), (x, (WIN0 + WIN1) / 2, -WH_LEN + t / 2), white)
    # the sides: a post aft, the long window, a post forward
    for s in (-1, 1):
        x = s * (hw - t / 2)
        cbox('ws', (t, WIN0, WH_LEN), (x, WIN0 / 2, -WH_LEN / 2), white)
        cbox('ws', (t, WH_H - WIN1, WH_LEN), (x, (WIN1 + WH_H) / 2, -WH_LEN / 2), white)
        cbox('ws', (t, WIN1 - WIN0, 0.75), (x, (WIN0 + WIN1) / 2, -0.375), white)
        cbox('ws', (t, WIN1 - WIN0, 0.15), (x, (WIN0 + WIN1) / 2, -WH_LEN + 0.075), white)
        cbox('wsm', (t + 0.01, WIN1 - WIN0, 0.06), (x, (WIN0 + WIN1) / 2, -1.45), white)     # a sliding pane's frame
        # the sill inside, and a strip of lining
        cbox('sill', (0.07, 0.035, WH_LEN - 0.1), (s * (hw - 0.07), WIN0, -WH_LEN / 2), wood)
    # the aft wall: the door on the port side (cabin -X), a window to starboard
    d0, d1, dh = -0.8, -0.15, 1.8
    cbox('wa', (hw + d0, WH_H, t), ((-hw + d0) / 2, WH_H / 2, -t / 2), white)
    cbox('wa', (d1 - d0, WH_H - dh, t), ((d0 + d1) / 2, (dh + WH_H) / 2, -t / 2), white)
    cbox('wa', (hw - d1, WIN0, t), ((d1 + hw) / 2, WIN0 / 2, -t / 2), white)
    cbox('wa', (hw - d1, WH_H - WIN1, t), ((d1 + hw) / 2, (WIN1 + WH_H) / 2, -t / 2), white)
    cbox('wa', (0.2, WIN1 - WIN0, t), (d1 + 0.1, (WIN0 + WIN1) / 2, -t / 2), white)
    cbox('wa', (0.2, WIN1 - WIN0, t), (hw - 0.1, (WIN0 + WIN1) / 2, -t / 2), white)
    # the door, hooked open, sticking out aft
    cbox('door', (0.04, dh - 0.04, d1 - d0 - 0.02), (d0 - 0.02, (dh - 0.04) / 2, (d1 - d0) / 2 + 0.02), white)
    cbox('door', (0.045, 0.5, 0.4), (d0 - 0.02, 1.35, (d1 - d0) / 2 + 0.02), black)          # (its little window, dark)
    cbox('dhandle', (0.06, 0.03, 0.12), (d0 + 0.02, 1.0, 0.58), mat('steel', 0xb8bcc0))
    # roof, with a lip, and the rail round it
    cbox('roof', (WH_W + 0.2, 0.08, WH_LEN + 0.35), (0, WH_H + 0.04, -WH_LEN / 2 - 0.05), white, bevel=0.02)
    cbox('ceil', (WH_W - 0.1, 0.01, WH_LEN - 0.1), (0, WH_H - 0.005, -WH_LEN / 2), lining)
    rail = mat('rail', 0xd8dcde)
    for s in (-1, 1):
        parts.append(gtube('rr', [C(s * (hw + 0.02), WH_H + 0.3, -0.05), C(s * (hw + 0.02), WH_H + 0.3, -WH_LEN + 0.15)], 0.02, rail))
        for z in (-0.1, -WH_LEN / 2, -WH_LEN + 0.2):
            parts.append(gtube('rp', [C(s * (hw + 0.02), WH_H + 0.08, z), C(s * (hw + 0.02), WH_H + 0.3, z)], 0.018, rail))
    parts.append(gtube('rr', [C(-hw - 0.02, WH_H + 0.3, -0.05), C(hw + 0.02, WH_H + 0.3, -0.05)], 0.02, rail))
    # inside: the floor mat, the console across the front, the overhead shelf
    cbox('mat', (WH_W - 0.12, 0.02, WH_LEN - 0.1), (0, 0.01, -WH_LEN / 2), rubber)
    cbox('console', (WH_W - 0.1, 0.9, 0.42), (0, 0.45, -WH_LEN + 0.26), lining)
    cbox('console_top', (WH_W - 0.08, 0.04, 0.46), (0, 0.92, -WH_LEN + 0.27), wood, bevel=0.01)
    cbox('kick', (WH_W - 0.12, 0.08, 0.02), (0, 0.04, -WH_LEN + 0.48), rubber)
    # the overhead console under the ceiling, over the windows (the game fits the electronics in its face)
    cbox('overhead', (WH_W - 0.1, 0.2, 0.3), (0, WH_H - 0.1, -WH_LEN + 0.2), lining)
    cbox('overhead_trim', (WH_W - 0.1, 0.02, 0.31), (0, WH_H - 0.2, -WH_LEN + 0.2), wood)
    # the helm chair on its pedestal, to starboard (cabin +X)
    hx, hz = 0.45, -1.2
    parts.append(gcyl('ped', 0.06, 0.62, C(hx, 0.31, hz), 'y', mat('steel', 0xb8bcc0)))
    parts.append(gcyl('ped_foot', 0.2, 0.03, C(hx, 0.02, hz), 'y', mat('steel', 0xb8bcc0)))
    cbox('seat', (0.48, 0.1, 0.44), (hx, 0.68, hz), blue, bevel=0.03)
    cbox('back', (0.46, 0.52, 0.09), (hx, 1.0, hz + 0.24), blue, bevel=0.03)
    for s in (-1, 1):
        cbox('arm', (0.06, 0.05, 0.32), (hx + s * 0.25, 0.9, hz + 0.02), black)
        cbox('arm_post', (0.04, 0.18, 0.04), (hx + s * 0.25, 0.8, hz + 0.16), black)
    cbox('footrest', (0.36, 0.03, 0.05), (hx, 0.3, hz - 0.3), mat('steel', 0xb8bcc0))
    # the bench along the port side, a locker under it
    cbox('locker', (0.48, 0.44, 1.25), (-hw + 0.3, 0.22, -0.95), lining)
    cbox('cushion', (0.46, 0.08, 1.23), (-hw + 0.3, 0.48, -0.95), blue, bevel=0.025)
    cbox('backcush', (0.08, 0.36, 1.2), (-hw + 0.1, 0.72, -0.95), blue, bevel=0.025)
    # on the console top: a thermos, a mug, the binoculars, the log book
    parts.append(gcyl('thermos', 0.045, 0.3, C(-0.72, 1.09, -2.0), 'y', mat('red', 0xb02a22)))
    parts.append(gcyl('cup', 0.04, 0.09, C(-0.6, 0.985, -1.95), 'y', mat('mug', 0xe8e4da)))
    for s in (-1, 1):
        parts.append(gcyl('bino', 0.032, 0.14, C(-0.35 + s * 0.04, 0.975, -2.05), 'z', black))
    cbox('log', (0.22, 0.025, 0.3), (-0.62, 0.955, -2.2), mat('logbook', 0x2a4a2a))
    # oilskins on the hook by the door, the boots under them
    yel = mat('oilskin', 0xf2c21a)
    cbox('jacket', (0.42, 0.62, 0.12), (0.55, 1.18, -0.1), yel, bevel=0.04)
    cbox('hood', (0.24, 0.18, 0.1), (0.55, 1.55, -0.09), yel, bevel=0.04)
    for s in (-1, 1):
        parts.append(gtube('sleeve', [C(0.55 + s * 0.2, 1.42, -0.1), C(0.55 + s * 0.26, 0.98, -0.13)], 0.055, yel))
    cbox('bib', (0.36, 0.5, 0.08), (0.2, 1.05, -0.08), mat('oilskin_g', 0x2f5a34), bevel=0.03)
    cbox('hook', (0.5, 0.03, 0.04), (0.38, 1.5, -0.05), wood)
    boot = mat('boot', 0x1c1d1e)
    for bx in (0.48, 0.66):
        cbox('boot', (0.11, 0.36, 0.14), (bx, 0.18, -0.25), boot, bevel=0.02)
        cbox('boot', (0.11, 0.08, 0.26), (bx, 0.04, -0.31), boot, bevel=0.02)
    # the fire extinguisher by the door, a lamp on the ceiling, a clock and barometer over the port window
    parts.append(gcyl('ext', 0.06, 0.42, C(-hw + 0.08, 0.5, -0.18), 'y', mat('red', 0xb02a22)))
    cbox('lamp', (0.3, 0.04, 0.12), (0, WH_H - 0.03, -1.0), mat('lampglass', 0xf4f0e0))
    for z, face in ((-1.75, 0xf4f0e6), (-1.95, 0xe8dcc0)):
        parts.append(gcyl('dial', 0.075, 0.03, C(-hw + 0.06, WIN1 + 0.1, z), 'x', mat('brass', 0xb08a3a)))
        parts.append(gcyl('dialf', 0.062, 0.01, C(-hw + 0.08, WIN1 + 0.1, z), 'x', mat('dial%x' % face, face)))
    # on the roof: the mast with its crosstree and lights, the radar, the antennas, the searchlight,
    # the liferaft, buoys tied to the rail; the exhaust up the starboard aft corner
    mz = -0.7
    parts.append(gtube('mast', [C(0, WH_H + 0.08, mz), C(0, WH_H + 2.7, mz)], 0.05, white))
    parts.append(gtube('xtree', [C(-0.45, WH_H + 2.2, mz), C(0.45, WH_H + 2.2, mz)], 0.03, white))
    parts.append(gbox('mlamp', (0.1, 0.14, 0.1), C(0, WH_H + 2.6, mz - 0.07), mat('lampglass', 0xf4f0e0)))
    parts.append(gtube('rbr', [C(0, WH_H + 1.6, mz), C(0, WH_H + 1.6, mz - 0.45)], 0.025, white))
    parts.append(gcyl('radar', 0.3, 0.26, C(0, WH_H + 1.75, mz - 0.5), 'y', mat('radar', 0xf0f0ec)))
    parts.append(gtube('vhf_ant', [C(hw - 0.1, WH_H + 0.08, -0.2), C(hw - 0.1, WH_H + 2.2, -0.2)], 0.012, mat('antenna', 0xf2f2ee)))
    parts.append(gcyl('gps', 0.08, 0.08, C(-hw + 0.2, WH_H + 0.14, -0.3), 'y', mat('antenna', 0xf2f2ee), r2=0.06))
    parts.append(gcyl('search', 0.11, 0.2, C(0.4, WH_H + 0.2, -WH_LEN + 0.15), 'z', black))
    parts.append(gcyl('raft', 0.26, 0.85, C(-0.35, WH_H + 0.36, -0.55), 'x', mat('raft', 0xf4f4f0)))
    for z in (-0.4, -0.85):
        parts.append(gtube('band', [C(-0.36, WH_H + 0.36, z), C(-0.36, WH_H + 0.36, z)], 0.27, black, caps=False))
    for k, (x, z) in enumerate(((0.55, -0.2), (0.7, -0.6), (0.55, -1.0))):
        parts.append(gsphere('buoy', 0.17, C(x, WH_H + 0.28, z), mat('buoy', 0xf26a1a)))
    ex = mat('exhaust', 0x202124)
    parts.append(gtube('stack', [C(hw + 0.1, 0.2, 0.08), C(hw + 0.1, WH_H + 0.75, 0.08)], 0.07, ex))
    parts.append(gcyl('cap', 0.1, 0.04, C(hw + 0.1, WH_H + 0.78, 0.08), 'y', ex))
    # side lights: red to port, green to starboard (the game lights them up)
    for s, hx2 in ((-1, 0xb01a14), (1, 0x1a8a2a)):
        cbox('sidelight', (0.06, 0.14, 0.22), (s * (hw + 0.04), WIN1 + 0.08, -WH_LEN + 0.3), mat('side%x' % hx2, hx2))
    # a life ring on the aft wall
    parts.append(gtorus('ring', 0.26, 0.06, C(0.5, 1.3, 0.04), mat('buoy', 0xf26a1a), upright=True))
    return C

# ------------------------------------------------------------------ the boats
def trilla(name, stripe_hex):
    P = BOATS['trilla']
    DK = P['DK']
    white = mat('house', 0xf2f2ee)
    h, sheer, half = hull(name, P, 0xf0eee8, stripe_hex)
    parts = [h]
    wheelhouse(parts, P, white, 'trilla')
    rng = random.Random(7)
    # fish tubs along the port side, iced
    tub = mat('tub', 0x2a62b8)
    ice = mat('ice', 0xe4eef2)
    for z in (-0.75, -1.55):
        open_box(parts, 'tub', (0.62, 0.6, 0.72), (0.85, DK + 0.3, z), tub, fill=0.55, fill_m=ice)
    # the hold hatch amidships
    parts.append(gbox('hatch', (0.8, 0.14, 0.8), (0.0, DK + 0.07, -1.55), mat('hatch', 0x6a6e66), bevel=0.02))
    parts.append(gbox('hatch_lid', (0.7, 0.03, 0.7), (0.0, DK + 0.155, -1.55), mat('hatch_lid', 0x7f8579)))
    # the net bin across the stern, with the net in it and its floats and the lead line
    nb = mat('bin', 0x7a6a50)
    open_box(parts, 'netbin', (2.1, 0.5, 0.9), (0.0, DK + 0.25, -3.05), nb, wall=0.04)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=18, ring_count=10, radius=1.0, location=B((0.0, DK + 0.2, -3.05)))
    pile = bpy.context.view_layer.objects.active
    pile.name = 'net'
    pile.scale = (0.95, 0.4, 0.28)
    select(pile); bpy.ops.object.transform_apply(scale=True)
    displace(pile, 0.12, 0.25, 31)
    pile.data.materials.append(mat('net', 0x3a6a5a))
    shade(pile, lambda p, n: (0.7 + 0.3 * max(0.0, n.z),) * 3)
    parts.append(pile)
    flo = mat('float', 0xf2d21a)
    for k in range(16):
        x = rng.uniform(-0.8, 0.8)
        z = -3.05 + rng.uniform(-0.3, 0.3)
        parts.append(gcyl('fl', 0.045, 0.09, (x, DK + 0.42 + rng.uniform(-0.03, 0.05), z), 'x', flo, segs=8))
    # the stern roller on the transom, the dan buoy standing in its holder
    P_s = sheer(0.0)
    parts.append(gcyl('roller', 0.08, 0.9, (0.0, P_s + 0.08, -P['L'] * 0.475 + 0.04), 'x', mat('roller', 0x2a2c2e)))
    for s in (-1, 1):
        parts.append(gbox('rb', (0.05, 0.18, 0.12), (s * 0.48, P_s + 0.06, -P['L'] * 0.475 + 0.04), mat('steel', 0xb8bcc0)))
    parts.append(gtube('danpole', [(-1.05, DK + 0.1, -2.4), (-1.05, DK + 2.6, -2.4)], 0.02, mat('pole', 0xd8c8a0)))
    parts.append(gsphere('danfloat', 0.16, (-1.05, DK + 0.75, -2.4), mat('buoy', 0xf26a1a), squash=1.2))
    parts.append(gbox('danflag', (0.015, 0.28, 0.4), (-1.05, DK + 2.45, -2.2), mat('flag_black', 0x18191a)))
    # the Icelandic ensign on a staff at the stern, to port
    fz = -P['L'] * 0.475 + 0.25
    parts.append(gtube('staff', [(0.95, DK + 0.3, fz), (0.95, DK + 1.9, fz)], 0.018, mat('pole', 0xd8c8a0)))
    _flag(parts, (0.95, DK + 1.7, fz - 0.33))
    # rope coils on deck, the mooring bitts, a bucket, fenders over the side
    rope = mat('rope', 0xc8b888)
    parts.append(gtorus('coil', 0.24, 0.03, (-0.75, DK + 0.035, -1.9), rope))
    parts.append(gtorus('coil', 0.2, 0.03, (-0.75, DK + 0.09, -1.9), rope))
    parts.append(gtorus('coil', 0.2, 0.028, (0.0, DK + 0.03, 3.0), rope))
    steel = mat('bitt', 0x3a3c40)
    for x, z in ((0.25, 3.4), (-0.25, 3.4), (1.0, -3.2), (-1.0, -3.2), (1.15, 0.6), (-1.15, 0.6)):
        parts.append(gcyl('bitt', 0.06, 0.3, (x, DK + 0.15, z), 'y', steel, segs=10))
    parts.append(gcyl('bucket', 0.14, 0.28, (-0.55, DK + 0.14, -2.45), 'y', mat('bucket', 0xf26a1a), r2=0.16))
    fend = mat('fender', 0xf4f4f0)
    for s in (-1, 1):
        for z in (1.4, -1.8):
            hz = half(min(1.0, max(0.0, (z + P['L'] * 0.475) / P['L'])))
            parts.append(gcyl('fender', 0.11, 0.5, (s * (hz + 0.1), DK - 0.05, z), 'y', fend))
            parts.append(gtube('fline', [(s * (hz + 0.1), DK + 0.2, z), (s * (hz - 0.02), DK + 0.52, z)], 0.008, rope))
    # the anchor windlass on the foredeck, a hand rail along the wheelhouse sides
    parts.append(gbox('windlass', (0.4, 0.3, 0.3), (0.0, DK + 0.15, 2.9), mat('windlass', 0x2a4a6a), bevel=0.03))
    parts.append(gcyl('drum', 0.1, 0.55, (0.0, DK + 0.28, 2.9), 'x', steel))
    return _finish(parts, name)

def whaleboat(name):
    P = BOATS['whaleboat']
    DK = P['DK']
    white = mat('house', 0xf2f2ee)
    h, sheer, half = hull(name, P, 0xa8281e, 0xf2f2ee, bottom_hex=0x1c1d1f, inside_hex=0xe8e4da, deck_hex=0x9a7a56)
    parts = [h]
    wheelhouse(parts, P, white, 'whaleboat')
    wood = mat('teak', 0x7a5232)
    # benches for the passengers: along both rails aft, back to back down the middle
    for s in (-1, 1):
        for z0, z1 in ((-6.5, -1.0),):
            zc = (z0 + z1) / 2
            hz = half(0.3)
            parts.append(gbox('bench', (0.42, 0.06, z1 - z0), (s * (hz - 0.35), DK + 0.45, zc), wood, bevel=0.01))
            for z in (z0 + 0.3, zc, z1 - 0.3):
                parts.append(gbox('bleg', (0.34, 0.42, 0.06), (s * (hz - 0.35), DK + 0.21, z), wood))
        parts.append(gbox('mbench', (0.4, 0.06, 4.0), (s * 0.3, DK + 0.45, -4.0), wood, bevel=0.01))
    for z in (-5.6, -4.0, -2.4):
        parts.append(gbox('mleg', (0.9, 0.42, 0.06), (0.0, DK + 0.21, z), wood))
    parts.append(gbox('mback', (0.06, 0.4, 4.0), (0.0, DK + 0.7, -4.0), wood))
    # the mast forward, with the lookout's barrel; a boom along the deck
    parts.append(gtube('fmast', [(0.0, DK, 4.6), (0.0, DK + 8.5, 4.6)], 0.1, mat('spar', 0xc8a878)))
    open_box(parts, 'nest', (0.8, 0.75, 0.8), (0.0, DK + 6.0, 4.6), mat('nest', 0xf2f2ee), wall=0.05)
    parts.append(gtube('fstay', [(0.0, DK + 8.3, 4.6), (0.0, sheer(1.0), P['L'] * 0.525)], 0.01, mat('wire', 0x5a5e62)))
    for s in (-1, 1):
        parts.append(gtube('shroud', [(0.0, DK + 7.5, 4.6), (s * (half(0.8) - 0.1), DK + 0.6, 4.4)], 0.01, mat('wire', 0x5a5e62)))
    parts.append(gtube('boom', [(0.0, DK + 2.4, 4.4), (0.0, DK + 2.2, 1.9)], 0.06, mat('spar', 0xc8a878)))
    # life rings on the bulwarks, a heap of rope at the bow
    for s in (-1, 1):
        for z in (-2.0, -5.5):
            hz = half(min(1.0, max(0.0, (z + P['L'] * 0.475) / P['L'])))
            parts.append(gtorus('ring', 0.3, 0.07, (s * (hz - 0.12), DK + P['bul'] - 0.1, z), mat('buoy', 0xf26a1a), upright=True))
    parts.append(gtorus('coil', 0.3, 0.04, (0.0, DK + 0.04, 6.0), mat('rope', 0xc8b888)))
    fz = -P['L'] * 0.475 + 0.35
    parts.append(gtube('staff', [(0.0, sheer(0.0) - 0.2, fz), (0.0, sheer(0.0) + 1.6, fz)], 0.025, mat('pole', 0xd8c8a0)))
    _flag(parts, (0.0, sheer(0.0) + 1.35, fz - 0.4), 1.3)
    for x, z in ((0.3, 6.2), (-0.3, 6.2), (1.9, -6.2), (-1.9, -6.2)):
        parts.append(gcyl('bitt', 0.08, 0.35, (x, DK + 0.17, z), 'y', mat('bitt', 0x3a3c40), segs=10))
    return _finish(parts, name)

def _flag(parts, c, k=1.0):
    """Iceland's flag: blue with a red cross edged in white, flying aft from c."""
    x, y, z = c
    w, hgt = 0.6 * k, 0.43 * k
    parts.append(gbox('fl_b', (0.012, hgt, w), (x, y, z), mat('flag_blue', 0x02529c)))
    parts.append(gbox('fl_w', (0.016, hgt, 0.1 * k), (x, y, z + w * 0.1), mat('flag_white', 0xf4f4f0)))
    parts.append(gbox('fl_w', (0.016, 0.1 * k, w), (x, y, z), mat('flag_white', 0xf4f4f0)))
    parts.append(gbox('fl_r', (0.02, hgt, 0.05 * k), (x, y, z + w * 0.1), mat('flag_red', 0xd72828)))
    parts.append(gbox('fl_r', (0.02, 0.05 * k, w), (x, y, z), mat('flag_red', 0xd72828)))

def _finish(parts, name):
    for o in parts:
        if not o.data.color_attributes: ones(o)
    ob = join(parts, name)
    return ob

if __name__ == '__main__':
    bpy.ops.wm.read_factory_settings(use_empty=True)
    iceland._mats.clear()
    print('Iceland boats with insides:')
    export(trilla('trilla_blue', 0x2a5aa8), 'trilla_blue')
    export(trilla('trilla_red', 0xb02a22), 'trilla_red')
    export(whaleboat('whaleboat'), 'whaleboat')
    for k, P in BOATS.items():
        print('  %s: wheelhouse cabin origin at (0, %.2f, %.2f) in the boat' % (k, P['DK'], P['ZA']))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(os.path.dirname(os.path.abspath(__file__)), 'trilla.blend'))
