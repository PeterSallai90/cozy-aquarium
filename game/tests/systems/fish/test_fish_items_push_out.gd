extends GdUnitTestSuite
## #168 the last-resort box clamp and the passable rule of ADR 0016 Amendment 2 (owner: developer;
## tester checklist 3 and 8): push_out never lifts a fish and never touches its pitch (entering a
## box from above it stops at the top plus item_tight_margin_m and never above the previous height,
## entering from the side it moves sideways only), a low-enough item is passable when top + vertical
## radius <= band top (owner decision B: no band inset), and the crossing height is the smaller of
## top + r_v x (1 + item_cross_slack) and the band top. The crossing height is read with
## FishSwimItems.clearance(world, params, index), the accessor of the mask that Amendment 2 keeps
## ("cached per species as now").

const FishApi := preload("res://tests/helpers/fish_api.gd")
const Api := preload("res://tests/helpers/fish_swim_api.gd")
const Rig := preload("res://tests/helpers/fish_swim_rig.gd")
const ItemApi := preload("res://tests/helpers/fish_item_api.gd")
const ItemRig := preload("res://tests/helpers/fish_item_rig.gd")

const TOP := 0.06
const PITCH := 0.2
## Tolerance of the computed heights and positions (top + margin, face + margin, c).
const TOLERANCE := 1e-6
const OFFSETS: Array[float] = [-0.01, -0.0001, 0.0001, 0.01]


class Rigged:
	extends RefCounted
	var items: FishSwimItems = null
	var world: FishSwimWorld = null
	var member: FishSwimMember = null
	var vertical: FishSwimLimits.Vertical = FishSwimLimits.Vertical.new()
	var margin: float = 0.0


## A tetra and a box (half size 5.5 x 4 cm, top 6 cm, at the origin) in the large tank.
func _rigged() -> Rigged:
	var made: Rigged = Rigged.new()
	var setup: Rig.Setup = Rig.open(Rig.LARGE, [Rig.entry(FishApi.NEON, Rig.uids(1)[0])])
	if setup == null or not ItemApi.available():
		assert_bool(false).override_failure_message(ItemApi.missing_message()).is_true()
		return null
	var box: ItemRig.Box = ItemRig.Box.new("b4000001", Vector2.ZERO, Vector2(0.055, 0.04), 0.0, TOP)
	setup.world.set("obstacles", ItemRig.obstacle_set([box]))
	made.world = setup.world as FishSwimWorld
	made.items = FishSwimItems.new(Api.tuning() as FishSwimTuning)
	made.member = FishSwimMember.new()
	made.member.params = setup.members[0].params as FishSwimParams
	made.member.hard = Vector2(0.45, 0.17)
	made.member.travel_pitch = PITCH
	made.margin = ItemApi.tuning_number(Api.tuning(), "item_tight_margin_m")
	return made


func _clamp(made: Rigged, from: Vector3, next: Vector3) -> Vector3:
	made.member.position = from
	FishSwimLimits.vertical(made.world, made.member.params, next.x, next.z, made.vertical)
	return made.items.push_out(made.world, made.member, next, made.vertical)


func test_168_entering_a_box_from_above_stops_at_the_top_and_never_above_the_previous_height(
) -> void:
	var made: Rigged = _rigged()
	if made == null:
		return
	var entered: Vector3 = Vector3(0.012, 0.03, 0.0)
	var out: Vector3 = _clamp(made, Vector3(0.01, 0.065, 0.0), entered)
	assert_float(out.y).override_failure_message("stops at top + margin").is_equal_approx(
		TOP + made.margin, TOLERANCE
	)
	assert_float(out.y).is_less_equal(0.065 + TOLERANCE)
	# The coordinates push_out does not touch are exactly the input ones.
	assert_float(out.x).override_failure_message("x untouched").is_equal(entered.x)
	assert_float(out.z).override_failure_message("z untouched").is_equal(entered.z)
	assert_float(made.member.travel_pitch).override_failure_message("pitch untouched").is_equal(
		PITCH
	)
	# Already within the margin of the top: it stays where it was, it is never lifted.
	var low: Vector3 = _clamp(made, Vector3(0.01, TOP + 0.0004, 0.0), Vector3(0.012, 0.02, 0.0))
	assert_float(low.y).override_failure_message("never above the previous height").is_less_equal(
		TOP + 0.0004 + TOLERANCE
	)
	assert_float(low.y).is_greater_equal(TOP)
	assert_float(made.member.travel_pitch).is_equal(PITCH)


func test_168_entering_a_box_from_the_side_moves_sideways_only_and_leaves_pitch_and_height(
) -> void:
	var made: Rigged = _rigged()
	if made == null:
		return
	# Just under the top, where the old clamp lifted the fish over the box.
	for height: float in [TOP - 0.002, 0.03]:
		var from: Vector3 = Vector3(-0.1, height, 0.0)
		var entered: Vector3 = Vector3(-0.04, height, 0.0)
		var out: Vector3 = _clamp(made, from, entered)
		# The components push_out does not touch are exactly the input ones.
		assert_float(out.y).override_failure_message("height %.3f unchanged" % height).is_equal(
			entered.y
		)
		assert_float(out.z).override_failure_message("z untouched").is_equal(entered.z)
		assert_float(out.x).override_failure_message("out through the face").is_equal_approx(
			-0.055 - made.margin, TOLERANCE
		)
		assert_float(made.member.travel_pitch).override_failure_message("pitch untouched").is_equal(
			PITCH
		)


func _mask_case(id: StringName) -> void:
	var setup: Rig.Setup = Rig.open(Rig.LARGE, [Rig.entry(id, Rig.uids(1)[0])])
	if setup == null or not ItemApi.available():
		assert_bool(false).override_failure_message(ItemApi.missing_message()).is_true()
		return
	var member: Rig.Member = setup.members[0]
	var slack: float = ItemApi.tuning_number(Api.tuning(), "item_cross_slack")
	var radius: float = ItemRig.radius_v(member)
	var band_top: float = ItemRig.band_top(setup, member, 0.0, 0.0)
	var edge: float = band_top - radius
	assert_float(edge).override_failure_message("fixture: the %s band is too low" % id).is_greater(
		0.02
	)
	var boxes: Array[ItemRig.Box] = []
	var tops: Array[float] = []
	for offset: float in OFFSETS:
		tops.append(edge + offset)
	for index: int in tops.size():
		var x: float = -0.4 + 0.2 * index
		boxes.append(
			ItemRig.Box.new(
				"b50000%02d" % index, Vector2(x, 0.0), Vector2(0.03, 0.03), 0.0, tops[index]
			)
		)
	setup.world.set("obstacles", ItemRig.obstacle_set(boxes))
	var items: FishSwimItems = FishSwimItems.new(Api.tuning() as FishSwimTuning)
	var world: FishSwimWorld = setup.world as FishSwimWorld
	var params: FishSwimParams = member.params as FishSwimParams
	var mask: PackedByteArray = items.passable_mask(world, params)
	assert_int(mask.size()).is_equal(boxes.size())
	for index: int in mini(mask.size(), boxes.size()):
		var passable: bool = tops[index] + radius <= band_top
		(
			assert_int(mask[index])
			. override_failure_message(
				(
					"%s top %.5f: passable is top + r_v <= band top (%.5f)"
					% [id, tops[index], band_top]
				)
			)
			. is_equal(1 if passable else 0)
		)
		if not passable:
			continue
		var wanted: float = minf(tops[index] + radius * (1.0 + slack), band_top)
		(
			assert_float(items.clearance(world, params, index))
			. override_failure_message("%s top %.5f: crossing height" % [id, tops[index]])
			. is_equal_approx(wanted, TOLERANCE)
		)


func test_168_the_passable_rule_and_the_crossing_height_follow_the_amendment_for_every_species(
) -> void:
	for id: StringName in FishApi.IDS:
		_mask_case(id)


func test_168_a_target_over_a_low_item_is_lifted_to_the_crossing_height() -> void:
	var made: Rigged = _rigged()
	if made == null:
		return
	var member: FishSwimMember = made.member
	var params: FishSwimParams = member.params
	var slack: float = ItemApi.tuning_number(Api.tuning(), "item_cross_slack")
	member.position = Vector3(-0.12, 0.1, 0.0)
	var target: Vector3 = Vector3(0.0, TOP + 0.001, 0.0)
	assert_bool(made.items.target_ok(made.world, member, target)).is_true()
	FishSwimLimits.vertical(made.world, params, 0.0, 0.0, made.vertical)
	var wanted: float = minf(TOP + params.item_radius_v_m * (1.0 + slack), made.vertical.max_y)
	(
		assert_float(made.items.checked.y)
		. override_failure_message("the target is lifted to c, not to top + r_v")
		. is_equal_approx(wanted, TOLERANCE)
	)
