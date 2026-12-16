class_name CityCollision
extends RefCounted
## Axis-aligned boxes and vertical cylinders on a coarse grid, ported from the browser version's
## hits()/floorY(). Cheaper and more predictable than physics bodies for a city of a few thousand boxes,
## and it lets the player step up curbs the way the original did.

const CELL := 20.0
var gx0 := City.WORLD_X0
var gz0 := City.WORLD_Z0
var gnx := int((City.WORLD_X1 - City.WORLD_X0) / CELL) + 1
var gnz := int((City.WORLD_Z1 - City.WORLD_Z0) / CELL) + 1

var boxes := PackedFloat32Array()   # x0,z0,x1,z1,y0,y1 per box
var circles := PackedFloat32Array() # x,z,r,y0,y1 per circle
var box_grid: Array = []
var circ_grid: Array = []
var vans := []
var car_grid: Array = []            # Vehicle objects per cell; checked as oriented rectangles
## Inside a building (interiors.gd): the rooms are built high over the map, out of sight, and while
## you're in one, any question asked up there is answered by that room alone: its boxes, and for
## the cave the walkable tunnel (a path you must stay within, and round chambers).
const ROOM_Y := 8800.0
var room_on := false
var room_boxes := PackedFloat32Array()  # x0,z0,x1,z1,y0,y1, every room's
var room_i0 := 0
var room_i1 := 0
var room_floor := 0.0
var room_path := PackedVector2Array()
var room_w := 0.0
var room_circles := PackedFloat32Array()  # x,z,r

func _init() -> void:
	box_grid.resize(gnx * gnz)
	circ_grid.resize(gnx * gnz)
	car_grid.resize(gnx * gnz)
	for i in gnx * gnz:
		box_grid[i] = PackedInt32Array()
		circ_grid[i] = PackedInt32Array()
		car_grid[i] = []

## Register a car, or move it to its new cell after it has driven somewhere.
func update_car(car: Vehicle) -> void:
	var c := _cj(car.z) * gnx + _ci(car.x)
	if c == car.cell: return
	if car.cell >= 0: car_grid[car.cell].erase(car)
	car_grid[c].append(car)
	car.cell = c

func cars_near(x: float, z: float) -> Array:
	var out := []
	var ci := _ci(x)
	var cj := _cj(z)
	for j in range(maxi(0, cj - 1), mini(gnz, cj + 2)):
		for i in range(maxi(0, ci - 1), mini(gnx, ci + 2)):
			out.append_array(car_grid[j * gnx + i])
	return out

func _ci(x: float) -> int: return clampi(int((x - gx0) / CELL), 0, gnx - 1)
func _cj(z: float) -> int: return clampi(int((z - gz0) / CELL), 0, gnz - 1)

func add_box(x0: float, z0: float, x1: float, z1: float, y0: float, y1: float) -> void:
	var id := boxes.size() / 6
	boxes.append_array([x0, z0, x1, z1, y0, y1])
	for j in range(_cj(z0 - 1), _cj(z1 + 1) + 1):
		for i in range(_ci(x0 - 1), _ci(x1 + 1) + 1):
			box_grid[j * gnx + i].append(id)

func add_circle(x: float, z: float, r: float, y0 := -2.0, y1 := 7.0) -> void:
	var id := circles.size() / 5
	circles.append_array([x, z, r, y0, y1])
	circ_grid[_cj(z) * gnx + _ci(x)].append(id)

## Would a body of radius rad, standing at height y (1.8 tall), overlap anything?
func add_room_box(x0: float, z0: float, x1: float, z1: float, y0: float, y1: float) -> void:
	room_boxes.append_array(PackedFloat32Array([minf(x0, x1), minf(z0, z1), maxf(x0, x1), maxf(z0, z1), y0, y1]))

func room_count() -> int: return room_boxes.size() / 6

func set_room(r: Dictionary) -> void:
	room_on = true
	room_i0 = r.i0
	room_i1 = r.i1
	room_floor = r.floor
	room_path = r.get("path", PackedVector2Array())
	room_w = r.get("w", 0.0)
	room_circles = r.get("circles", PackedFloat32Array())

func clear_room() -> void:
	room_on = false

## Inside the walkable part of a tunnel (with rad to spare)?
func _room_open(x: float, z: float, rad: float) -> bool:
	var q := Vector2(x, z)
	for k in range(0, room_circles.size(), 3):
		if q.distance_to(Vector2(room_circles[k], room_circles[k + 1])) < room_circles[k + 2] - rad: return true
	for k in room_path.size() - 1:
		var a := room_path[k]
		var b := room_path[k + 1]
		var ab := b - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		if q.distance_to(a + ab * t) < room_w - rad: return true
	return false

func _room_hits(x: float, z: float, y: float, rad: float) -> bool:
	if room_path.size() > 1 and not _room_open(x, z, rad): return true
	for id in range(room_i0, room_i1):
		var o: int = id * 6
		if x > room_boxes[o] - rad and x < room_boxes[o + 2] + rad and z > room_boxes[o + 1] - rad and z < room_boxes[o + 3] + rad \
				and y < room_boxes[o + 5] - 0.25 and y + 1.8 > room_boxes[o + 4]:
			return true
	return false

func _room_floor(x: float, z: float, y: float) -> float:
	var g := room_floor
	for id in range(room_i0, room_i1):
		var o: int = id * 6
		var t := room_boxes[o + 5]
		if t > g and t <= y + 0.3 and x > room_boxes[o] - 0.3 and x < room_boxes[o + 2] + 0.3 and z > room_boxes[o + 1] - 0.3 and z < room_boxes[o + 3] + 0.3:
			g = t
	return g

func hits(x: float, z: float, y: float, rad := 0.45, skip_car = null) -> bool:
	if room_on and y > ROOM_Y: return _room_hits(x, z, y, rad)
	if Planet.far: return Planet.solid(x, z, y, rad)    # out round the planet the map's boxes are somewhere else entirely
	var cell := _cj(z) * gnx + _ci(x)
	for id in box_grid[cell]:
		var o: int = id * 6
		if x > boxes[o] - rad and x < boxes[o + 2] + rad and z > boxes[o + 1] - rad and z < boxes[o + 3] + rad \
				and y < boxes[o + 5] - 0.25 and y + 1.8 > boxes[o + 4]:
			return true
	var ci := _ci(x)
	var cj := _cj(z)
	for j in range(maxi(0, cj - 1), mini(gnz, cj + 2)):
		for i in range(maxi(0, ci - 1), mini(gnx, ci + 2)):
			for id in circ_grid[j * gnx + i]:
				var o: int = id * 5
				var dx := x - circles[o]
				var dz := z - circles[o + 1]
				var rr := circles[o + 2] + rad
				if y < circles[o + 4] and y + 1.8 > circles[o + 3] and dx * dx + dz * dz < rr * rr:
					return true
	for van in vans:
		if van.blocks(x,z,y,rad,skip_car): return true
	for car in cars_near(x, z):
		if car == skip_car: continue
		if y < car.y + 1.4 and y + 1.8 > car.y and car.contains(x, z, rad):
			return true
	return false

## Is the point (x, y, z) inside anything solid (a wall, a trunk, a car)? For bullets.
func solid_at(x: float, y: float, z: float) -> bool:
	if room_on and y > ROOM_Y:
		if y < room_floor or (room_path.size() > 1 and not _room_open(x, z, 0.0)): return true
		for id in range(room_i0, room_i1):
			var o: int = id * 6
			if x > room_boxes[o] and x < room_boxes[o + 2] and z > room_boxes[o + 1] and z < room_boxes[o + 3] and y > room_boxes[o + 4] and y < room_boxes[o + 5]:
				return true
		return false
	if Planet.far: return Planet.solid(x, z, y, 0.0)
	for id in box_grid[_cj(z) * gnx + _ci(x)]:
		var o: int = id * 6
		if x > boxes[o] and x < boxes[o + 2] and z > boxes[o + 1] and z < boxes[o + 3] and y > boxes[o + 4] and y < boxes[o + 5]:
			return true
	var ci := _ci(x)
	var cj := _cj(z)
	for j in range(maxi(0, cj - 1), mini(gnz, cj + 2)):
		for i in range(maxi(0, ci - 1), mini(gnx, ci + 2)):
			for id in circ_grid[j * gnx + i]:
				var o: int = id * 5
				var dx := x - circles[o]
				var dz := z - circles[o + 1]
				if y > circles[o + 3] and y < circles[o + 4] and dx * dx + dz * dz < circles[o + 2] * circles[o + 2]:
					return true
	for car in cars_near(x, z):
		if y < car.y + 1.4 and y > car.y and car.contains(x, z, 0.0):
			return true
	return false

## Highest walkable surface under (x,z) that is not above y + 0.3: ground, curb, bench or car roof.
func floor_y(x: float, z: float, y: float) -> float:
	if room_on and y > ROOM_Y: return _room_floor(x, z, y)
	var g := City.ground_y(x, z)
	if Planet.far: return g
	for id in box_grid[_cj(z) * gnx + _ci(x)]:
		var o: int = id * 6
		var t := boxes[o + 5]
		if t > g and t <= y + 0.3 and x > boxes[o] - 0.3 and x < boxes[o + 2] + 0.3 and z > boxes[o + 1] - 0.3 and z < boxes[o + 3] + 0.3:
			g = t
	for car in cars_near(x, z):
		var t: float = car.y + 1.45
		if t > g and t <= y + 0.3 and car.contains(x, z, 0.0):
			g = t
	return g
