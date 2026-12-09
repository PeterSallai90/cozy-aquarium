extends GdUnitTestSuite
## #181 AC 4 (auto half; owner: developer for the .tres files, tester for the snapshot): the
## catalog files of the 11 earlier species keep every Mode 1, colour and Mode 2 field of develop
## 2cfba5f, with the four appended incompatible_with lists of this issue as the only differences
## (angelfish +otocinclus, neon_tetra +goldfish, guppy +goldfish, zebra_danio +honey_gourami, each
## at the end, each making a new pair mutual). The snapshot is
## game/tests/data/fish_earlier_species_pinned.json, generated from `git show
## origin/develop:game/catalog/fish/<id>.tres` by a throw-away script (never typed by hand): the
## code-reviewer regenerates it and diffs it (the review half of AC 4). Floats are compared within
## 1e-9, colour channels within 1e-6 (a Color holds 32-bit floats). A failure reads
## "game/catalog/fish/<id>.tres: <field> ...".

const Api := preload("res://tests/helpers/fish_api.gd")
const Table := preload("res://tests/helpers/fish_species_table.gd")

const PINNED_PATH := "res://tests/data/fish_earlier_species_pinned.json"
const FLOAT_TOLERANCE := 1e-9
const COLOUR_TOLERANCE := 1e-6


func _pinned() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PINNED_PATH))
	return parsed if parsed is Dictionary else {}


## The exported FishSpecies properties in script order.
func _property_names() -> Array[String]:
	var names: Array[String] = []
	var species: Resource = Api.new_species()
	if species == null:
		return names
	for entry: Dictionary in species.get_property_list():
		var usage: int = int(entry["usage"])
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_STORAGE:
			names.append(str(entry["name"]))
	return names


func _where(id: String) -> String:
	return "game/catalog/fish/%s.tres" % id


## "" when the colours equal the pinned [r, g, b, a] lists, else a description of the difference.
func _colour_difference(colours: Array, pinned: Array) -> String:
	if colours.size() != pinned.size():
		return "has %d colours, not %d" % [colours.size(), pinned.size()]
	for index: int in pinned.size():
		var colour: Color = colours[index]
		var channels: Array = pinned[index]
		var same: bool = (
			absf(colour.r - float(channels[0])) <= COLOUR_TOLERANCE
			and absf(colour.g - float(channels[1])) <= COLOUR_TOLERANCE
			and absf(colour.b - float(channels[2])) <= COLOUR_TOLERANCE
			and absf(colour.a - float(channels[3])) <= COLOUR_TOLERANCE
		)
		if not same:
			return "variant %d is %s, not %s" % [index, colour, channels]
	return ""


## "" when both lists hold the same strings in the same order, else a description.
func _list_difference(actual: Array, wanted: Array) -> String:
	var listed: Array[String] = []
	for entry: Variant in actual:
		listed.append(str(entry))
	var expected: Array[String] = []
	for entry: Variant in wanted:
		expected.append(str(entry))
	return "" if listed == expected else "is %s, not %s" % [listed, expected]


## "" when a number, bool, string or enum equals the pinned value.
func _scalar_difference(wanted: Variant, actual: Variant) -> String:
	var same: bool = false
	if wanted is String:
		same = str(actual) == str(wanted)
	elif wanted is bool:
		same = bool(actual) == bool(wanted)
	else:
		same = absf(float(actual) - float(wanted)) <= FLOAT_TOLERANCE
	return "" if same else "is %s, not %s" % [actual, wanted]


## "" when `actual` equals the pinned value of the field, else a short description of the
## difference.
func _difference(field: String, wanted: Variant, actual: Variant) -> String:
	var message: String = ""
	if field == "scene":
		var path: String = (actual as Resource).resource_path if actual != null else "null"
		message = "" if path == str(wanted) else "is %s, not %s" % [path, wanted]
	elif field == "colour_variants":
		message = _colour_difference(actual, wanted)
	elif field == "diet" or field == "incompatible_with":
		message = _list_difference(actual, wanted)
	else:
		message = _scalar_difference(wanted, actual)
	return message


## The failures of the rule of AC 4 over the definitions of a catalog (empty when it holds).
func _failures(catalog: RefCounted) -> PackedStringArray:
	var failures: PackedStringArray = PackedStringArray()
	var pinned: Dictionary = _pinned()
	var species: Dictionary = pinned.get("species", {})
	var appends: Dictionary = pinned.get("appends", {})
	var fields: Array = pinned.get("fields", [])
	for id: String in species:
		var definition: Resource = catalog.call("get_definition", StringName(id))
		if definition == null:
			failures.append("%s: the species is missing from the catalog" % _where(id))
			continue
		for field: String in fields:
			var wanted: Variant = (species[id] as Dictionary)[field]
			if field == "incompatible_with":
				var combined: Array = (wanted as Array).duplicate()
				combined.append_array(appends.get(id, []))
				wanted = combined
			var message: String = _difference(field, wanted, definition.get(field))
			if not message.is_empty():
				failures.append("%s: %s %s" % [_where(id), field, message])
	for id: String in appends:
		var definition: Resource = catalog.call("get_definition", StringName(id))
		if definition == null:
			continue
		var listed: Array = definition.get("incompatible_with")
		var seen: Dictionary = {}
		for entry: Variant in listed:
			var other: String = str(entry)
			if seen.has(other):
				failures.append("%s: incompatible_with names %s twice" % [_where(id), other])
			seen[other] = true
		for entry: Variant in appends[id]:
			var other: String = str(entry)
			if other == id:
				failures.append("%s: incompatible_with names the species itself" % _where(id))
				continue
			var partner: Resource = catalog.call("get_definition", StringName(other))
			if partner == null:
				failures.append(
					"%s: incompatible_with names %s, which is no species" % [_where(id), other]
				)
			elif not (partner.get("incompatible_with") as Array).has(StringName(id)):
				failures.append(
					(
						"%s: incompatible_with names %s but the pair is not mutual"
						% [_where(id), other]
					)
				)
	return failures


## Copies of the shipped definitions of `ids` (the 11 earlier species by default); an empty list
## when one of them is missing.
func _shipped_copy(ids: Array[StringName] = []) -> Array:
	var wanted: Array[StringName] = ids
	if wanted.is_empty():
		wanted = Table.EARLIER + Table.BATCH1 + Table.BATCH2
	var list: Array = []
	for id: StringName in wanted:
		var source: Resource = Api.species(id)
		if source == null:
			return []
		list.append(source.duplicate() as Resource)
	return list


# --- the shipped catalog against the snapshot ---


func test_181_ac04_the_snapshot_is_the_generated_develop_file() -> void:
	var pinned: Dictionary = _pinned()
	(
		assert_bool(pinned.is_empty())
		. override_failure_message("%s is missing or not a JSON object" % PINNED_PATH)
		. is_false()
	)
	assert_str(str(pinned.get("source", ""))).is_equal("origin/develop 2cfba5f")
	(
		assert_dict(pinned.get("appends", {}))
		. is_equal(
			{
				"angelfish": ["otocinclus"],
				"neon_tetra": ["goldfish"],
				"guppy": ["goldfish"],
				"zebra_danio": ["honey_gourami"],
			}
		)
	)


func test_181_ac04_the_fields_of_the_snapshot_are_every_exported_field_of_fish_species() -> void:
	var names: Array[String] = _property_names()
	assert_array(names).override_failure_message("FishSpecies is missing").is_not_empty()
	var fields: Array[String] = []
	for field: Variant in _pinned().get("fields", []) as Array:
		fields.append(str(field))
	(
		assert_array(fields)
		. override_failure_message(
			"fields of the snapshot against FishSpecies: a field was added, dropped or renamed"
		)
		. is_equal(names)
	)
	assert_int(fields.size()).is_equal(31)


func test_181_ac04_the_snapshot_holds_exactly_the_11_earlier_species() -> void:
	var ids: Array[String] = []
	for id: Variant in _pinned().get("species", {}) as Dictionary:
		ids.append(str(id))
	ids.sort()
	var wanted: Array[String] = []
	for id: StringName in Table.EARLIER + Table.BATCH1 + Table.BATCH2:
		wanted.append(String(id))
	wanted.sort()
	assert_array(ids).is_equal(wanted)
	assert_int(ids.size()).is_equal(11)


func test_181_ac04_every_field_of_every_earlier_species_is_as_on_develop_except_the_appends(
) -> void:
	var catalog: RefCounted = Api.shipped()
	assert_object(catalog).override_failure_message("FishCatalog is missing").is_not_null()
	if catalog == null:
		return
	var failures: PackedStringArray = _failures(catalog)
	assert_str("\n".join(failures)).override_failure_message("\n".join(failures)).is_empty()


func test_181_ac04_the_appends_exist_are_not_the_species_have_no_duplicates_and_are_mutual(
) -> void:
	var catalog: RefCounted = Api.shipped()
	assert_object(catalog).override_failure_message("FishCatalog is missing").is_not_null()
	if catalog == null:
		return
	var appends: Dictionary = _pinned().get("appends", {})
	for id: String in appends:
		for entry: Variant in appends[id]:
			var other: String = str(entry)
			assert_bool(other != id).override_failure_message("%s names itself" % id).is_true()
			var partner: Resource = catalog.call("get_definition", StringName(other))
			(
				assert_object(partner)
				. override_failure_message(
					"%s: the appended %s is no species" % [_where(id), other]
				)
				. is_not_null()
			)
			if partner != null:
				(
					assert_array(Array(partner.get("incompatible_with")))
					. override_failure_message(
						"%s: the pair with %s is not mutual" % [_where(id), other]
					)
					. contains([StringName(id)])
				)
		var listed: Array = Api.field(StringName(id), "incompatible_with", [])
		var strings: Array[String] = []
		for entry: Variant in listed:
			strings.append(str(entry))
		var unique: Dictionary = {}
		for text: String in strings:
			unique[text] = true
		(
			assert_int(unique.size())
			. override_failure_message("%s has a duplicate" % _where(id))
			. is_equal(strings.size())
		)


# --- edge cases: the failure names the file and the field ---


func test_181_ac04_edge_an_edit_to_another_field_of_an_earlier_species_fails_and_names_it() -> void:
	var list: Array = _shipped_copy()
	if list.is_empty():
		assert_bool(false).override_failure_message("a shipped species is missing").is_true()
		return
	for definition: Resource in list:
		if str(definition.get("id")) == "angelfish":
			definition.set("scientific_name", "Pterophyllum altum")
		if str(definition.get("id")) == "discus":
			definition.set("bioload", 4.1)
		if str(definition.get("id")) == "guppy":
			var colours: Array[Color] = (
				(definition.get("colour_variants") as Array[Color]).duplicate()
			)
			colours.reverse()
			definition.set("colour_variants", colours)
	var catalog: RefCounted = Api.catalog_from(list)
	assert_object(catalog).is_not_null()
	if catalog == null:
		return
	var text: String = "\n".join(_failures(catalog))
	assert_str(text).contains("game/catalog/fish/angelfish.tres: scientific_name")
	assert_str(text).contains("game/catalog/fish/discus.tres: bioload")
	assert_str(text).contains("game/catalog/fish/guppy.tres: colour_variants")


func test_181_ac04_edge_a_changed_removed_or_reordered_incompatible_entry_fails() -> void:
	var list: Array = _shipped_copy()
	if list.is_empty():
		assert_bool(false).override_failure_message("a shipped species is missing").is_true()
		return
	for definition: Resource in list:
		var id: String = str(definition.get("id"))
		var typed: Array[StringName] = []
		if id == "angelfish":
			typed = [&"guppy", &"neon_tetra", &"zebra_danio", &"otocinclus"]
			definition.set("incompatible_with", typed)
		elif id == "betta":
			definition.set("incompatible_with", typed)
	var catalog: RefCounted = Api.catalog_from(list)
	assert_object(catalog).is_not_null()
	if catalog == null:
		return
	var text: String = "\n".join(_failures(catalog))
	assert_str(text).contains("game/catalog/fish/angelfish.tres: incompatible_with")
	assert_str(text).contains("game/catalog/fish/betta.tres: incompatible_with")


func test_181_ac04_edge_an_append_that_is_not_mutual_fails_and_names_the_file_and_field() -> void:
	var list: Array = _shipped_copy(Api.IDS)
	if list.is_empty():
		assert_bool(false).override_failure_message("a shipped species is missing").is_true()
		return
	for definition: Resource in list:
		if str(definition.get("id")) == "otocinclus":
			var typed: Array[StringName] = [&"goldfish"]
			definition.set("incompatible_with", typed)
	var catalog: RefCounted = Api.catalog_from(list)
	assert_object(catalog).is_not_null()
	if catalog == null:
		return
	var text: String = "\n".join(_failures(catalog))
	(
		assert_str(text)
		. contains(
			"game/catalog/fish/angelfish.tres: incompatible_with names otocinclus but the pair is not mutual"
		)
	)


func test_181_ac04_edge_a_missing_append_a_self_name_and_a_duplicate_fail() -> void:
	var list: Array = _shipped_copy()
	if list.is_empty():
		assert_bool(false).override_failure_message("a shipped species is missing").is_true()
		return
	for definition: Resource in list:
		var id: String = str(definition.get("id"))
		var typed: Array[StringName] = []
		if id == "neon_tetra":
			typed = [&"angelfish"]
			definition.set("incompatible_with", typed)
		elif id == "guppy":
			typed = [&"angelfish", &"betta", &"goldfish", &"goldfish"]
			definition.set("incompatible_with", typed)
		elif id == "zebra_danio":
			typed = [&"angelfish", &"betta", &"honey_gourami", &"zebra_danio"]
			definition.set("incompatible_with", typed)
	var catalog: RefCounted = Api.catalog_from(list)
	assert_object(catalog).is_not_null()
	if catalog == null:
		return
	var text: String = "\n".join(_failures(catalog))
	assert_str(text).contains("game/catalog/fish/neon_tetra.tres: incompatible_with")
	assert_str(text).contains(
		"game/catalog/fish/guppy.tres: incompatible_with names goldfish twice"
	)
	assert_str(text).contains("game/catalog/fish/zebra_danio.tres: incompatible_with")


func test_181_ac04_edge_a_dropped_earlier_species_fails_and_names_the_file() -> void:
	var list: Array = _shipped_copy()
	if list.is_empty():
		assert_bool(false).override_failure_message("a shipped species is missing").is_true()
		return
	list = list.filter(
		func(definition: Resource) -> bool: return str(definition.get("id")) != "kuhli_loach"
	)
	var catalog: RefCounted = Api.catalog_from(list)
	assert_object(catalog).is_not_null()
	if catalog == null:
		return
	assert_str("\n".join(_failures(catalog))).contains("game/catalog/fish/kuhli_loach.tres")
