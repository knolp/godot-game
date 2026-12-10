class_name RadioProp
## How a radio signal gets from a transmitter to your receiver: the physics behind rävjakt.
##
## Every path is a link budget in dBm:
##   received = transmitter power − free-space loss − diffraction − forest − buildings (− reflection)
## Free-space loss is the real formula, 20·log10(4πd/λ). The map is a miniature of Scandinavia
## (Midtown to Kiruna is two kilometres), so distance is scaled by K before it goes into it and the
## radio ranges come out right for the world's size; everything else uses the true geometry.
## Diffraction: the terrain between the two ends is sampled and the worst obstruction is treated
## as a knife edge: its Fresnel parameter v = h·√(2(d1+d2)/(λ·d1·d2)) gives the loss by the ITU's
## approximation J(v) = 6.9 + 20·log10(√((v−0.1)²+1) + v − 0.1). So a ridge between you costs far
## more on 432 MHz than on 145, and almost nothing on the 80-metre band, whose 84 m waves bend
## round hills. Forest soaks up VHF and UHF near the ground (a few hundredths of a dB per metre,
## more the higher the frequency), and Midtown's buildings take a bite out of each wall a path
## goes through.
## Reflections: on VHF and up, cliffs and tall buildings reflect. receiver.gd finds the faces you
## can see, and each one that the transmitter can light up becomes a second path, arriving from the
## cliff's direction: behind a mountain the strongest signal may come off a rock face that has
## nothing to do with where the transmitter is.
## The 80-metre band (3.5 MHz): there are no useful reflections, but the ground wave fades fast
## with distance over land, and at night the ionosphere reflects the signal back down from the sky,
## so you hear it everywhere, fading in and out and arriving from a direction that wanders.

const K := 12.0                   # the world's distance scale for radio
static var col: CityCollision     # the world's collision, for Midtown's walls
const C := 299.792458             # the speed of light, in metres per microsecond: λ = C / f(MHz)

static func lam(f_mhz: float) -> float: return C / f_mhz

## Free-space path loss in dB for d metres (of the world) at f MHz.
static func fspl(d: float, f_mhz: float) -> float:
	var ds := maxf(d, 1.0) * K
	return 20.0 * log(4.0 * PI * ds / lam(f_mhz)) / log(10.0)

## The ITU knife-edge diffraction loss for Fresnel parameter v.
static func knife(v: float) -> float:
	if v <= -0.78: return 0.0
	return 6.9 + 20.0 * log(sqrt((v - 0.1) * (v - 0.1) + 1.0) + v - 0.1) / log(10.0)

static func ground(x: float, z: float) -> float:
	var g := City.ground_y(x, z)
	if City.moon and City.moon.contains(x, z): return g
	return maxf(g, 0.0)        # the sea's surface

## The losses along a straight path a→b besides free space: [diffraction, forest, buildings] (dB).
## n samples along it.
static func path_losses(a: Vector3, b: Vector3, f_mhz: float, n := 28) -> Array:
	var d := Vector2(b.x - a.x, b.z - a.z).length()
	if d < 2.0: return [0.0, 0.0, 0.0]
	var l := lam(f_mhz)
	var vmax := -9.0
	var forest := 0.0
	var walls := 0
	var seg := d / n
	var on_moon: bool = City.moon != null and City.moon.contains(a.x, a.z)
	var fk := pow(f_mhz / 145.0, 0.35)
	for i in range(1, n):
		var t := float(i) / n
		var x := lerpf(a.x, b.x, t)
		var z := lerpf(a.z, b.z, t)
		var line := lerpf(a.y, b.y, t)
		var g: float = ground(x, z)
		var d1 := d * t
		var d2 := d - d1
		var h := g - line          # how far the ground pokes up through the line (negative: clear)
		var v := h * sqrt(2.0 * (d1 + d2) / (l * d1 * d2))
		vmax = maxf(vmax, v)
		if on_moon or f_mhz < 30.0: continue
		# forest, where the path runs through the canopy
		if line - g < 16.0:
			var fo := World.forest(x, z)
			if fo > 0.15: forest += fo * seg * 0.035 * fk
		# Midtown's walls
		if x > City.XMIN and x < City.XMAX and z > City.ZMIN and z < City.ZMAX and col and col.solid_at(x, line, z):
			walls += 1
	return [knife(vmax), minf(forest, 32.0), minf(walls * 7.0, 42.0)]

## The direct path's received power (dBm) for a transmitter tx (with "p", "dbm", "f").
static func direct(tx: Dictionary, rx: Vector3) -> float:
	var p: Vector3 = tx.p
	var f: float = tx.f
	var d := p.distance_to(rx)
	var L := path_losses(p, rx, f)
	var pr: float = tx.dbm - fspl(d, f) - L[0] - L[1] - L[2]
	if f < 30.0:
		# the ground wave dies away over land
		pr -= d * 0.013
	return pr

## A reflection off a face at r: power arriving at rx by way of r (dBm), or -INF if the face can't
## see the transmitter well enough to matter. rx_loss: the losses already found on the r→rx leg.
static func reflected(tx: Dictionary, r: Vector3, rx: Vector3, rx_loss: float, refl_db: float) -> float:
	var p: Vector3 = tx.p
	var f: float = tx.f
	var L := path_losses(p, r, f, 20)
	if L[0] > 30.0: return -INF
	return tx.dbm - fspl(p.distance_to(r) + r.distance_to(rx), f) - L[0] - L[1] - L[2] - rx_loss - refl_db

## The noise floor (dBm) on frequency f: atmospheric noise on 80 m (worse at night), the receiver's
## own above that.
static func noise(f_mhz: float, night: float) -> float:
	if f_mhz < 30.0: return -112.0 + 8.0 * night
	return -128.0

## The antenna's gain toward an arrival angle θ (radians off its boresight), as a fraction, by band:
## on 80 m a ferrite loop with a sense aerial (a cardioid: broad peak, sharp null behind); on 2 m
## and 70 cm a three-element Yagi (about 75° wide at −3 dB, 15 dB down at the back); on 13 cm a
## helix, narrow.
static func pattern(f_mhz: float, th: float) -> float:
	var c := cos(th)
	if f_mhz < 30.0:
		var k := 0.5 + 0.5 * c
		return k * k + 0.0002
	if f_mhz < 1000.0:
		return pow(0.5 + 0.5 * c, 6.0) + 0.03 * pow(0.5 - 0.5 * c, 4.0) + 0.004
	return pow(0.5 + 0.5 * c, 22.0) + 0.002

## The antenna's gain at its peak (dBi), by band.
static func peak_gain(f_mhz: float) -> float:
	if f_mhz < 30.0: return -20.0       # a ferrite rod is a poor aerial; the band's signals are big
	if f_mhz < 1000.0: return 7.0
	return 13.0

static func db(p_mw: float) -> float: return 10.0 * log(maxf(p_mw, 1e-30)) / log(10.0)
static func mw(dbm: float) -> float: return pow(10.0, dbm / 10.0)

## S-units from dBm: S9 is −93 dBm, six dB a unit, so S1 is −141.
static func s_units(dbm: float) -> float: return (dbm + 147.0) / 6.0
