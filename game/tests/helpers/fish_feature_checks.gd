extends RefCounted
## Measurements of the named checks of #179 (AC 12 geometry, AC 10 mask) on the unit model, with
## the definitions of the issue under AC 12 as refined by the architect plan, section 3 (adopted
## in the BA decision "plan refinements"). The measurements work on a Geo (plain points), so the
## synthetic edge cases of the tests use the same code as the committed models.
##
## Definitions: unit model, body axis Z, head towards +Z, body z -0.5 to +0.5, body = alpha 0
## vertices, fin = alpha 1 vertices (every fin part is its own connected component).
## R1 tail = the caudal component (the fin component with the lowest z), its vertices with z below
## -0.5; R2 anal fin = the mid-plane fin component (|centroid x| below 0.01) that is not the
## caudal and has the lowest y, vertices with z from -0.5 to +0.5, depth = the largest (lowest
## body y in the 0.05 z-slice of the vertex) minus (vertex y); R3 body depth and width = the
## largest y and x extent of the body vertices over z-slices of 0.05, eye vertices excluded; R4
## barbel group = a fin component with a vertex above z +0.5, left and right groups equal in
## number, length = highest z minus 0.5, excluded from the total length; R5 mask count line = the
## texel column x = 64 of rows 97 to 250, R above 128, a run of at least 2 set texels, touching
## runs count as one; R6 betta total height = y extent of all vertices with z at or above -0.5.
## Failure message of a check: "<species>.<check>: measured <value>, bounds <low>..<high>".

const Checks := preload("res://tests/helpers/fish_species_checks.gd")
const Proof := preload("res://tests/helpers/proof_fish_checks.gd")
const Table := preload("res://tests/helpers/fish_species_table.gd")

const SLICE := 0.05
const MID_PLANE := 0.01
const EPS := 1e-4
const COUNT_COLUMN := 64
const COUNT_ROW_FIRST := 97
const COUNT_ROW_LAST := 250
const RUN_MIN := 2
const MASK_THRESHOLD := 128
const BOUND_EPS := 1e-6


## Plain data of one model: body points with an eye flag each, and the fin components.
class Geo:
	extends RefCounted
	var body: PackedVector3Array = PackedVector3Array()
	## 1 for a body vertex of the eye (UV0 texel with a B band above 0), else 0.
	var eye: PackedByteArray = PackedByteArray()
	var fins: Array[PackedVector3Array] = []


## A Geo of a loaded model; the mask decides which body vertices are the eye (R3).
static func from_model(m: Checks.FishModel, mask: Image) -> Geo:
	var geo: Geo = Geo.new()
	var arrays: Array = m.mesh.surface_get_arrays(m.body)
	geo.body = Checks.column_v3(m, m.body)
	var uvs: PackedVector2Array = Proof.column_v2(arrays, Mesh.ARRAY_TEX_UV)
	geo.eye.resize(geo.body.size())
	for index: int in geo.body.size():
		var is_eye: bool = (
			mask != null and index < uvs.size() and Checks.band_at(mask, uvs[index]) != 0
		)
		geo.eye[index] = 1 if is_eye else 0
	geo.fins = Checks.fin_components(m)
	return geo


static func all_points(geo: Geo) -> PackedVector3Array:
	var all: PackedVector3Array = geo.body.duplicate()
	for part: PackedVector3Array in geo.fins:
		all.append_array(part)
	return all


static func _slice_of(z: float) -> int:
	return floori(z / SLICE)


# --- body ---


## The largest extent of the body without the eye along `axis` (0 x, 1 y) over the z-slices.
static func _body_extent(geo: Geo, axis: int) -> float:
	var low: Dictionary = {}
	var high: Dictionary = {}
	for index: int in geo.body.size():
		if geo.eye[index] != 0:
			continue
		var point: Vector3 = geo.body[index]
		var key: int = _slice_of(point.z)
		low[key] = minf(float(low.get(key, INF)), point[axis])
		high[key] = maxf(float(high.get(key, -INF)), point[axis])
	var best: float = 0.0
	for key: int in low:
		best = maxf(best, float(high[key]) - float(low[key]))
	return best


static func body_depth(geo: Geo) -> float:
	return _body_extent(geo, 1)


static func body_width(geo: Geo) -> float:
	return _body_extent(geo, 0)


static func body_length(geo: Geo) -> float:
	var range_z: Vector2 = Checks.extent(geo.body, 2)
	return range_z.y - range_z.x


# --- fins ---


static func _caudal_index(geo: Geo) -> int:
	var index_found: int = -1
	var lowest: float = INF
	for index: int in geo.fins.size():
		var z_low: float = Checks.extent(geo.fins[index], 2).x
		if z_low < lowest:
			lowest = z_low
			index_found = index
	return index_found


## R1: the vertices of the caudal component behind the body.
static func tail(geo: Geo) -> PackedVector3Array:
	var result: PackedVector3Array = PackedVector3Array()
	var caudal: int = _caudal_index(geo)
	if caudal < 0:
		return result
	for point: Vector3 in geo.fins[caudal]:
		if point.z < -0.5 - EPS:
			result.append(point)
	return result


static func tail_length(geo: Geo) -> float:
	var behind: PackedVector3Array = tail(geo)
	if behind.is_empty():
		return 0.0
	return -0.5 - Checks.extent(behind, 2).x


static func tail_span(geo: Geo) -> float:
	var behind: PackedVector3Array = tail(geo)
	return 0.0 if behind.is_empty() else Checks.span(behind, 1)


## R2: the vertices of the anal fin inside the body range; empty when there is no anal fin.
static func anal_vertices(geo: Geo) -> PackedVector3Array:
	var caudal: int = _caudal_index(geo)
	var chosen: int = -1
	var lowest: float = INF
	for index: int in geo.fins.size():
		if index == caudal:
			continue
		if absf(Checks.centroid(geo.fins[index]).x) >= MID_PLANE:
			continue
		var y_low: float = Checks.extent(geo.fins[index], 1).x
		if y_low < lowest:
			lowest = y_low
			chosen = index
	var result: PackedVector3Array = PackedVector3Array()
	if chosen < 0:
		return result
	for point: Vector3 in geo.fins[chosen]:
		if point.z >= -0.5 - EPS and point.z <= 0.5 + EPS:
			result.append(point)
	return result


## The lowest body y of the z-slice, or of the nearest slice that has body vertices.
static func _lowest_body_y(lowest_by_slice: Dictionary, key: int) -> float:
	if lowest_by_slice.has(key):
		return float(lowest_by_slice[key])
	var best_distance: int = 1 << 30
	var best_value: float = 0.0
	for other: int in lowest_by_slice:
		if absi(other - key) < best_distance:
			best_distance = absi(other - key)
			best_value = float(lowest_by_slice[other])
	return best_value


static func anal_fin_depth(geo: Geo) -> float:
	var lowest_by_slice: Dictionary = {}
	for point: Vector3 in geo.body:
		var key: int = _slice_of(point.z)
		lowest_by_slice[key] = minf(float(lowest_by_slice.get(key, INF)), point.y)
	if lowest_by_slice.is_empty():
		return 0.0
	var depth: float = 0.0
	for point: Vector3 in anal_vertices(geo):
		depth = maxf(depth, _lowest_body_y(lowest_by_slice, _slice_of(point.z)) - point.y)
	return depth


## R4: the barbel groups (fin components with a vertex above z +0.5).
static func barbel_groups(geo: Geo) -> Array[PackedVector3Array]:
	var result: Array[PackedVector3Array] = []
	for part: PackedVector3Array in geo.fins:
		if Checks.extent(part, 2).y > 0.5 + EPS:
			result.append(part)
	return result


## The number of pairs; -1 when the left and right groups are not equal in number.
static func barbel_pairs(geo: Geo) -> int:
	var left: int = 0
	var right: int = 0
	for part: PackedVector3Array in barbel_groups(geo):
		var x: float = Checks.centroid(part).x
		if x < 0.0:
			left += 1
		elif x > 0.0:
			right += 1
	return left if left == right else -1


static func barbel_lengths(geo: Geo) -> Array[float]:
	var result: Array[float] = []
	for part: PackedVector3Array in barbel_groups(geo):
		result.append(Checks.extent(part, 2).y - 0.5)
	return result


## Total length without the barbel groups (snout to tail tip).
static func total_length(geo: Geo) -> float:
	var points: PackedVector3Array = geo.body.duplicate()
	for part: PackedVector3Array in geo.fins:
		if Checks.extent(part, 2).y <= 0.5 + EPS:
			points.append_array(part)
	return Checks.span(points, 2)


## R6: the y extent of every vertex with z at or above -0.5.
static func height_without_tail(geo: Geo) -> float:
	var points: PackedVector3Array = PackedVector3Array()
	for point: Vector3 in all_points(geo):
		if point.z >= -0.5 - EPS:
			points.append(point)
	return Checks.span(points, 1)


static func total_height(geo: Geo) -> float:
	return Checks.span(all_points(geo), 1)


# --- mask counts (R5) and coverage ---


static func _is_lit(mask: Image, x: int, y: int) -> bool:
	return mask.get_pixel(x, y).r8 > MASK_THRESHOLD


## The number of runs of at least 2 set texels on the count line; touching texels are one run.
static func run_count(mask: Image) -> int:
	var runs: int = 0
	var length: int = 0
	for row: int in range(COUNT_ROW_FIRST, COUNT_ROW_LAST + 1):
		if _is_lit(mask, COUNT_COLUMN, row):
			length += 1
		else:
			if length >= RUN_MIN:
				runs += 1
			length = 0
	if length >= RUN_MIN:
		runs += 1
	return runs


## The share of the texels of the whole mask with R above 128.
static func red_coverage(mask: Image) -> float:
	var set_count: int = 0
	for y: int in mask.get_height():
		for x: int in mask.get_width():
			if _is_lit(mask, x, y):
				set_count += 1
	return float(set_count) / float(mask.get_width() * mask.get_height())


# --- the named checks ---


## The measured values of one named check ("<species>.<check>"); an empty list for an unknown name.
static func values(geo: Geo, mask: Image, check_name: String) -> Array[float]:
	var result: Array[float] = []
	match check_name.get_slice(".", 1):
		"tail_length":
			result.append(tail_length(geo))
		"tail_span":
			result.append(tail_span(geo))
		"tail_span_vs_body":
			result.append(tail_span(geo) / maxf(body_depth(geo), 1e-9))
		"body_depth":
			result.append(body_depth(geo))
		"body_width":
			result.append(body_width(geo))
		"total_length":
			result.append(total_length(geo))
		"anal_fin_depth":
			result.append(anal_fin_depth(geo))
		"height_vs_body":
			result.append(height_without_tail(geo) / maxf(body_depth(geo), 1e-9))
		"total_height_cap":
			result.append(total_height(geo))
		"barbel_pairs":
			result.append(float(barbel_pairs(geo)))
		"barbel_length":
			result.append_array(barbel_lengths(geo))
			if result.is_empty():
				result.append(-1.0)
		"mask_r_coverage":
			result.append(red_coverage(mask))
		"mask_r_bars", "mask_r_bands":
			result.append(float(run_count(mask)))
	return result


## "" when every measured value of the check is inside the inclusive bounds, else the message.
static func failure(check_name: String, measured: Array[float], low: float, high: float) -> String:
	if measured.is_empty():
		return (
			"%s: no measurement (unknown check or missing part), bounds %s..%s"
			% [check_name, low, high]
		)
	for value: float in measured:
		if value < low - BOUND_EPS or value > high + BOUND_EPS:
			return (
				"%s: measured %s, bounds %s..%s"
				% [check_name, ", ".join(_texts(measured)), low, high]
			)
	return ""


static func _texts(measured: Array[float]) -> PackedStringArray:
	var texts: PackedStringArray = PackedStringArray()
	for value: float in measured:
		texts.append("%.4f" % value)
	return texts


## The failures of every check of `kind` ("geometry" or "mask") of a species of the table.
static func species_failures(
	id: StringName, geo: Geo, mask: Image, kind: String
) -> PackedStringArray:
	var failures: PackedStringArray = PackedStringArray()
	for entry: Dictionary in Table.checks(id, kind):
		var message: String = failure(
			str(entry["name"]), values(geo, mask, str(entry["name"])), entry["lo"], entry["hi"]
		)
		if not message.is_empty():
			failures.append(message)
	return failures
