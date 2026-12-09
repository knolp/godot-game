class_name RocketCockpit
extends CockpitKit
## Nordstjärnan's cabin: you sit facing the nose (on the pad, straight up at the sky) through a big
## round window. Round it, the padded white cabin wall. Below the window the panel: on the left a
## display of height, climb, speed, throttle and gravity; in the middle an attitude ball (blue sky
## over brown ground, turning as the ship does); on the right a screen from the camera under the
## engine, looking straight down past the legs, to land by; the ENGINE and LEGS buttons and the
## throttle lever by the right hand. On the window glass a small diamond shows where the Moon is
## (from the Moon, where the Earth is). Cabin space: +X right, +Y up, -Z ahead (the nose).

const EYE := Vector3(0.0, 0.0, 0.35)

var ship
var cam: Camera3D
var active_view := false
var mfd: Label3D
var target: Label3D
var ball: MeshInstance3D
var thr_n: Node3D
var down_vp: SubViewport
var down_cam: Camera3D

func setup(s) -> void:
	ship = s
	var wall := mat(0xe8e8e4, 0.9)
	var dark := mat(0x2a2e33, 0.7)
	var black := mat(0x121416, 0.6)
	# the cabin: a padded cylinder round you, open ahead to the window
	var shell := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.55; cm.bottom_radius = 1.55; cm.height = 2.4; cm.radial_segments = 28; cm.rings = 3
	cm.cap_top = false; cm.cap_bottom = false
	shell.mesh = cm
	var wm := wall.duplicate()
	wm.cull_mode = BaseMaterial3D.CULL_DISABLED
	shell.material_override = wm
	shell.rotation.x = PI / 2
	shell.position = Vector3(0, 0, 0.1)
	add_child(shell)
	# the window: a thick round frame ahead
	var fr := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.95; tm.outer_radius = 1.25; tm.rings = 48; tm.ring_segments = 10
	fr.mesh = tm
	fr.material_override = dark
	fr.rotation.x = PI / 2
	fr.position = Vector3(0, 0.15, -1.05)
	add_child(fr)
	# the seat behind you, the headrest at the edges of sight
	box(self, Vector3(0.7, 0.12, 0.6), Vector3(0, -0.6, 0.6), black)
	box(self, Vector3(0.7, 1.0, 0.12), Vector3(0, -0.05, 0.95), black)
	# the panel below the window
	var panel := node(self, Vector3(0, -0.62, -0.72), Vector3(-0.75, 0, 0))
	box(panel, Vector3(1.5, 0.52, 0.05), Vector3(0, 0, -0.03), mat(0x23272b, 0.6))
	# the display
	box(panel, Vector3(0.44, 0.3, 0.01), Vector3(-0.46, 0.04, 0.0), glow(0x040805))
	mfd = label(panel, "", Vector3(-0.46, 0.04, 0.008), 0.034, Color(0.45, 1.0, 0.55), 64)
	# the attitude ball in its bezel
	disc(panel, 0.13, 0.02, Vector3(0, 0.06, 0.0), black, 28)
	ball = MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.115; bm.height = 0.23; bm.radial_segments = 24; bm.rings = 12
	ball.mesh = bm
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded;
varying vec3 op;
void vertex() { op = VERTEX; }
void fragment() {
	vec3 d = normalize(op);
	vec3 c = d.y > 0.0 ? vec3(0.25, 0.55, 0.95) : vec3(0.45, 0.3, 0.15);
	c = mix(c, vec3(1.0), smoothstep(0.03, 0.0, abs(d.y)));
	float lat = asin(clamp(d.y, -1.0, 1.0));
	c = mix(c, c * 0.6, smoothstep(0.012, 0.0, abs(mod(lat + 0.2618, 0.5236) - 0.2618)) * 0.8);
	ALBEDO = c;
}
"""
	var ballm := ShaderMaterial.new()
	ballm.shader = sh
	ball.material_override = ballm
	ball.position = Vector3(0, 0.06, 0.04)
	panel.add_child(ball)
	box(panel, Vector3(0.18, 0.008, 0.01), Vector3(0, 0.06, 0.16), glow(0xffc020))     # the ship's own wings marker
	# the down camera's screen
	down_vp = SubViewport.new()
	down_vp.size = Vector2i(320, 240)
	down_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(down_vp)
	down_cam = Camera3D.new()
	down_cam.fov = 65.0
	down_cam.near = 0.3
	down_cam.far = 4000.0
	down_vp.add_child(down_cam)
	var scr := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.4, 0.3)
	scr.mesh = qm
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.albedo_texture = down_vp.get_texture()
	scr.material_override = smat
	scr.position = Vector3(0.46, 0.04, 0.004)
	panel.add_child(scr)
	label(panel, "DOWN", Vector3(0.46, 0.21, 0.004), 0.02, Color(0.7, 0.75, 0.8))
	label(panel, "DISPLAY", Vector3(-0.46, 0.21, 0.004), 0.02, Color(0.7, 0.75, 0.8))
	button(panel, Vector3(-0.16, -0.19, 0.006), 0.12, 0.06, "ENGINE", "Engine: light / stop (I)", "ENGINE")
	button(panel, Vector3(0.16, -0.19, 0.006), 0.12, 0.06, "LEGS", "Landing legs out / up (G)", "LEGS")
	# the throttle lever by the right hand
	thr_n = node(self, Vector3(0.55, -0.55, -0.2))
	box(self, Vector3(0.08, 0.06, 0.4), Vector3(0.55, -0.6, -0.2), dark)
	box(thr_n, Vector3(0.025, 0.2, 0.025), Vector3(0, 0.1, 0), mat(0x9aa1a8, 0.3, 0.8))
	box(thr_n, Vector3(0.06, 0.05, 0.05), Vector3(0, 0.21, 0), mat(0xd01818, 0.5))
	# the pointer on the glass
	target = Label3D.new()
	target.text = "◇"
	target.font_size = 64
	target.pixel_size = 0.0009
	target.modulate = Color(0.5, 1.0, 0.7)
	target.no_depth_test = true
	target.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(target)

func press(act: String, _dir: int) -> void:
	match act:
		"ENGINE": ship.start_stop()
		"LEGS": ship.toggle_legs()

func update(_dt: float) -> void:
	if not visible:
		down_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var p: Vector3 = ship.global_position
	var B: Basis = ship.global_basis
	var zone: int = ship.zone
	var where: String = ["EARTH", "SPACE", "MOON"][zone]
	var vs: float = ship.vel.y if zone != 1 else ship.vel.dot((p - Space.E).normalized())
	mfd.text = "ALT %6d m\nV/S %+6.1f\nSPD %5d km/h\nTHR %3d%%\nG %4.1f  %s" % [int(ship.altitude()), vs, int(ship.vel.length() * 3.6), int(ship.throttle * 100), ship.gravity(), where]
	# the ball keeps the sky's way up: away from the planet in space
	# a navball: the point of it facing you is where the nose points, sky above the line, ground
	# below (in space, "up" is away from the Earth)
	var upw := Vector3.UP if zone != 1 else (p - Space.E).normalized()
	var fw := Vector3.FORWARD.slide(upw).normalized() if absf(upw.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT.slide(upw).normalized()
	var L := Basis(fw.cross(upw), upw, -fw).orthonormalized()
	var C := global_basis.orthonormalized()
	ball.global_basis = C * Basis(Vector3.UP, PI) * C.inverse() * L
	thr_n.rotation.x = lerpf(0.5, -0.6, ship.throttle)
	# the camera under the engine, looking down along the ship
	down_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active_view else SubViewport.UPDATE_DISABLED
	var down := -B.y
	down_cam.global_transform = Transform3D(Basis.looking_at(down, B.z), p - B.y * 0.5)
	# where to go: the Moon (from the Earth or in space), the Earth (from the Moon)
	target.visible = false
	var sp = ship.space
	if sp == null: return
	var tgt := Vector3.INF
	var tname := ""
	if zone == 1:
		var dm: float = p.distance_to(sp.M)
		var de: float = p.distance_to(Space.E)
		if dm < de * 1.3 or ship.vel.dot(sp.M - p) > 0.0:
			tgt = sp.M; tname = "MÅNEN %.1f km" % ((dm - Space.RM) / 1000.0)
		else:
			tgt = Space.E; tname = "JORDEN %.1f km" % ((de - Space.RE) / 1000.0)
	elif zone == 0 and sp.moon_proxy.visible:
		tgt = sp.moon_proxy.global_position; tname = "MÅNEN"
	elif zone == 2 and sp.earth_proxy.visible:
		tgt = sp.earth_proxy.global_position; tname = "JORDEN"
	if tgt == Vector3.INF or cam == null: return
	var eye := cam.global_position
	var dir := (tgt - eye).normalized()
	var local := global_basis.inverse() * dir
	if local.z > -0.2: return
	target.visible = true
	target.text = "◇\n" + tname
	target.global_position = eye + dir * 1.2
