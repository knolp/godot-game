class_name Vehicle
extends RefCounted
## One sedan: where it is and how it is moving. Forward is local +Z, as in the browser version.

const HALF_LEN := 2.3
const HALF_WID := 1.0
const HEIGHT := 1.45

var index := 0
var x := 0.0
var z := 0.0
var y := 0.0
var yaw := 0.0
var v := 0.0       # forward speed, m/s
var vs := 0.0      # sideways slide speed
var w := 0.0       # yaw rate
var steer := 0.0
var roll := 0.0
var pit := 0.0
var slope_p := 0.0  # pitch and roll from the ground under the wheels
var slope_r := 0.0
var air := false
var vy := 0.0
var paint := Color.WHITE
var taxi := false
var cell := -1     # collision grid cell, kept by CityCollision
var hidden := false # true while you sit inside it (the cockpit draws its own cabin)
var top := 34.0    # top speed (m/s), pull and grip: the hypercar has more of all three
var acc := 9.0
var grip_k := 1.0
var loose_k := 0.55      # the Super Jeep: how far its tyres make up loose ground's lost grip (more aired down, diffs locked)
var drag_k := 0.00045
var electric := false # battery electric drivetrain
var hyper := false
var rally := false       # the Ulv R4: loose-surface tyres, a hydraulic handbrake, a sequential box
var slots: Array = []    # [MultiMesh, instance] pairs that draw this car
var model: Node3D = null   # a car with its own model instead of the shared sedan
var look := -1           # which of the fleet's models it is drawn with (-1: the plain boxes only)
var solo: MultiMeshInstance3D = null   # its own copy of that model, once you've driven it
var cab := {}      # dashboard state: ignition, lights, radio... (see CarInterior)
var truck := false       # a road train: a prime mover and its trailers (car_fleet.gd)
var jeep := false        # Iceland's Super Jeep: 38-inch tyres, a snorkel
var bus := false         # Reykjavík's yellow city bus
var wade := 0.45         # how deep it can go through water before the engine drinks it (m)
var drowned := false     # the water came in over the air intake this step
var half_len := HALF_LEN
var wheelbase := 2.8
var cab_lift := Vector3.ZERO   # where the cabin sits, from the car's middle (up and forward in a truck)
var caravan: Node3D
var trailers: Array = []       # Node3D per trailer
var t_pos: Array = []          # each trailer's axle centre (Vector3)
var t_yaw: Array = []

func contains(px: float, pz: float, rad: float) -> bool:
	var dx := px - x
	var dz := pz - z
	if absf(dx) > half_len + 1.2 + rad or absf(dz) > half_len + 1.2 + rad: return false
	var s := sin(yaw)
	var c := cos(yaw)
	return absf(dx * s + dz * c) < half_len + rad and absf(dx * c - dz * s) < HALF_WID * (1.3 if truck or bus else (1.12 if jeep else 1.0)) + rad

## The cabin's frame (the dashboard and the eye are built from it).
func cab_xform() -> Transform3D:
	var xf := xform()
	return Transform3D(xf.basis, xf * cab_lift)

func forward() -> Vector3: return Vector3(sin(yaw), 0, cos(yaw))
func right() -> Vector3: return Vector3(-cos(yaw), 0, sin(yaw))

func xform() -> Transform3D:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pit + slope_p) * Basis(Vector3.BACK, roll + slope_r)
	return Transform3D(b, Vector3(x, y, z))
