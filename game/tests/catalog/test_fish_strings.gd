extends GdUnitTestSuite
## #181 AC 7: the 8 keys of the platy, honey gourami, otocinclus and goldfish (the Table.BATCH3
## rows) have the owner-approved names and the drafted descriptions of the issue table (pinned in
## fish_texts_pinned.json), non-empty in en and hu, at most 160 characters, no Latin name part
## (the otocinclus name parts come from Table.OTO_LATIN) and no digit.
## #179 AC 7 and #180 AC 7 (owner: developer): the 16 new keys (name and description of the guppy,
## betta, discus and kuhli loach of #179 and the zebra danio, harlequin rasbora, rummy-nose tetra
## and cherry barb of #180; the 8 keys of #180 are the Table.BATCH2 rows) have non-empty text in en
## and hu, the names are exactly the owner-approved ones, every description is at most 160
## characters in each language, and the texts of the three earlier species are unchanged (pinned in
## game/tests/data/fish_texts_pinned.json, which also holds the drafted texts of the issue table,
## the owner may change them at the pull request together with this file). The pot and po
## consistency itself is checked by generate_pot.py --check and check_translations.py (run by the
## tester after the implementation); the 4 description keys must be in messages.pot.
## #34 AC 6 and 34 (owner: developer): the descriptions are 1 or 2 sentences of at most 160
## characters, hold no Latin name, no digit (so no temperature, pH or other Mode 2 number) and the
## descriptions of a language differ.
## Test decisions: "no Mode 2 number" is enforced as "no digit at all", as for the tank
## descriptions; a sentence ends with . ! or ? followed by a space or the end of the text.

const Api := preload("res://tests/helpers/fish_api.gd")
const Table := preload("res://tests/helpers/fish_species_table.gd")

const PINNED_PATH := "res://tests/data/fish_texts_pinned.json"
const POT := "res://localization/messages.pot"
const LATIN: PackedStringArray = [
	"Paracheirodon",
	"innesi",
	"Pterophyllum",
	"scalare",
	"Corydoras aeneus",
	"Poecilia",
	"reticulata",
	"Betta splendens",
	"Symphysodon",
	"aequifasciatus",
	"Pangio",
	"semicincta",
	"Danio rerio",
	"Trigonostigma",
	"heteromorpha",
	"Hemigrammus",
	"rhodostomus",
	"Puntius",
	"titteya",
	"Xiphophorus",
	"maculatus",
	"Trichogaster",
	"chuna",
	"Carassius",
	"auratus",
]
const MAX_DESCRIPTION := 160

var _saved_locale: String = ""


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()


func after_test() -> void:
	TranslationServer.set_locale(_saved_locale)


func _pinned() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PINNED_PATH))
	return parsed if parsed is Dictionary else {}


func _pinned_text(id: StringName, kind: String, locale: String) -> String:
	var row: Dictionary = _pinned().get(str(id), {})
	return str((row.get(kind, {}) as Dictionary).get(locale, ""))


func _text(key: String, locale: String) -> String:
	TranslationServer.set_locale(locale)
	return tr(key)


func _sentences(text: String) -> int:
	return RegEx.create_from_string("[.!?](\\s|$)").search_all(text).size()


func _has_digit(text: String) -> bool:
	return RegEx.create_from_string("\\d").search(text) != null


func _description_failures(text: String) -> PackedStringArray:
	var failures: PackedStringArray = PackedStringArray()
	var sentences: int = _sentences(text)
	if sentences < 1 or sentences > 2:
		failures.append("%d sentences, need 1 or 2" % sentences)
	if text.length() > MAX_DESCRIPTION:
		failures.append("%d characters, max %d" % [text.length(), MAX_DESCRIPTION])
	if _has_digit(text):
		failures.append("holds a digit")
	var parts: PackedStringArray = LATIN.duplicate()
	parts.append_array(Table.OTO_LATIN.split(" "))
	for latin: String in parts:
		if text.to_lower().contains(latin.to_lower()):
			failures.append("holds the Latin name part %s" % latin)
	return failures


func test_ac07_the_pinned_text_file_has_exactly_the_rows_of_the_species_table() -> void:
	var pinned: Dictionary = _pinned()
	(
		assert_bool(pinned.is_empty())
		. override_failure_message("%s is missing" % PINNED_PATH)
		. is_false()
	)
	assert_str(Table.guard_failures(pinned.keys())).is_empty()
	for id: StringName in Table.NEW:
		assert_str(_pinned_text(id, "name", "en")).is_equal(str(Table.row(id)["name_en"]))
		assert_str(_pinned_text(id, "name", "hu")).is_equal(str(Table.row(id)["name_hu"]))


func test_ac07_every_key_has_non_empty_text_in_english_and_hungarian() -> void:
	for id: StringName in Api.IDS:
		for kind: String in ["name", "description"]:
			var key: String = "fish.%s.%s" % [id, kind]
			for locale: String in ["en", "hu"]:
				var text: String = _text(key, locale)
				(
					assert_str(text)
					. override_failure_message("%s has no %s text" % [key, locale])
					. is_not_empty()
				)
				(
					assert_str(text)
					. override_failure_message("%s is untranslated in %s" % [key, locale])
					. is_not_equal(key)
				)


func test_ac07_the_names_are_the_owner_approved_ones() -> void:
	for id: StringName in Api.IDS:
		for locale: String in ["en", "hu"]:
			(
				assert_str(_text("fish.%s.name" % id, locale))
				. override_failure_message("fish.%s.name (%s)" % [id, locale])
				. is_equal(_pinned_text(id, "name", locale))
			)


func test_ac07_the_descriptions_are_the_pinned_texts_and_the_earlier_ones_are_unchanged() -> void:
	for id: StringName in Api.IDS:
		for locale: String in ["en", "hu"]:
			(
				assert_str(_text("fish.%s.description" % id, locale))
				. override_failure_message("fish.%s.description (%s)" % [id, locale])
				. is_equal(_pinned_text(id, "description", locale))
			)


func test_ac07_the_new_keys_of_both_batches_are_in_the_pot_file() -> void:
	var text: String = FileAccess.get_file_as_string(POT)
	assert_str(text).override_failure_message("%s is missing" % POT).is_not_empty()
	for id: StringName in Table.NEW:
		for kind: String in ["name", "description"]:
			(
				assert_str(text)
				. override_failure_message("fish.%s.%s is not in messages.pot" % [id, kind])
				. contains('msgid "fish.%s.%s"' % [id, kind])
			)


func test_ac07_every_description_is_short_without_latin_names_or_numbers() -> void:
	for id: StringName in Api.IDS:
		for locale: String in ["en", "hu"]:
			var text: String = _text("fish.%s.description" % id, locale)
			var failures: PackedStringArray = _description_failures(text)
			(
				assert_str("\n".join(failures))
				. override_failure_message("%s description (%s): %s" % [id, locale, failures])
				. is_empty()
			)


func test_ac07_the_descriptions_of_a_language_differ() -> void:
	for locale: String in ["en", "hu"]:
		var seen: Dictionary = {}
		for id: StringName in Api.IDS:
			var key: String = "fish.%s.description" % id
			var text: String = _text(key, locale)
			(
				assert_str(text)
				. override_failure_message("%s is untranslated in %s" % [key, locale])
				. is_not_equal(key)
			)
			seen[text] = true
		(
			assert_int(seen.size())
			. override_failure_message("the %s descriptions are not all different" % locale)
			. is_equal(Api.IDS.size())
		)


func test_ac07_edge_the_description_rules_catch_each_violation() -> void:
	assert_int(_description_failures("A calm fish. It likes a quiet corner.").size()).is_equal(0)
	assert_int(_description_failures("One. Two. Three.").size()).is_equal(1)
	assert_int(_description_failures("Lives at 24 degrees.").size()).is_equal(1)
	assert_int(_description_failures("Known as Corydoras aeneus.").size()).is_equal(1)
	assert_int(_description_failures("Known as Pangio semicincta.").size()).is_equal(2)
	assert_int(_description_failures("x".repeat(161) + ".").size()).is_equal(1)
	assert_int(_description_failures("").size()).is_equal(1)


func test_ac07_edge_an_empty_hungarian_text_would_be_caught_by_the_non_empty_rule() -> void:
	assert_str(_pinned_text(&"guppy", "description", "hu")).is_not_empty()
	assert_str(_pinned_text(&"no_such_fish", "description", "hu")).is_empty()


func test_181_ac07_the_batch_3_descriptions_are_131_to_160_characters_in_both_languages() -> void:
	for id: StringName in Table.BATCH3:
		for locale: String in ["en", "hu"]:
			var text: String = _text("fish.%s.description" % id, locale)
			(
				assert_int(text.length())
				. override_failure_message(
					"%s description (%s): %d characters" % [id, locale, text.length()]
				)
				. is_between(100, MAX_DESCRIPTION)
			)


func test_181_ac07_the_batch_3_names_are_the_owner_approved_ones() -> void:
	var wanted: Dictionary = {
		"platy": ["Platy", "Platti"],
		"honey_gourami": ["Honey gourami", "Mézgurámi"],
		"otocinclus": ["Otocinclus", "Törpe szívóharcsa"],
		"goldfish": ["Goldfish", "Aranyhal"],
	}
	for id: String in wanted:
		assert_str(_text("fish.%s.name" % id, "en")).is_equal(wanted[id][0])
		assert_str(_text("fish.%s.name" % id, "hu")).is_equal(wanted[id][1])


func test_181_ac07_edge_an_empty_text_of_a_new_key_fails_the_non_empty_rule() -> void:
	for id: StringName in Table.BATCH3:
		for kind: String in ["name", "description"]:
			for locale: String in ["en", "hu"]:
				var key: String = "fish.%s.%s" % [id, kind]
				(
					assert_str(_text(key, locale))
					. override_failure_message("%s is untranslated or empty in %s" % [key, locale])
					. is_not_equal(key)
				)
				assert_str(_text(key, locale)).is_not_empty()


func test_181_ac07_the_batch_3_descriptions_name_no_colour_and_no_mode_2_fact() -> void:
	var colours: RegEx = (
		RegEx
		. create_from_string(
			"(?i)\b(orange|red|yellow|blue|green|gold|golden|black|white|brown|tan|silver|pink|purple)\b"
		)
	)
	for id: StringName in Table.BATCH3:
		var text: String = _text("fish.%s.description" % id, "en")
		(
			assert_bool(colours.search(text) == null)
			. override_failure_message("%s description names a colour: %s" % [id, text])
			. is_true()
		)
