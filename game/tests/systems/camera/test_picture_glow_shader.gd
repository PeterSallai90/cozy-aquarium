extends GdUnitTestSuite
## #227 criterion D1: the selection glow is not drawn for the picture camera (ADR 0018 rule 21).
## Owner of the file group: technical-artist. Headless compiles no shader, so this reads the source;
## the renders before and after are checked by hand.

const SHADER := "res://shaders/item_selection_glow.gdshader"
## Bit 19 (render layer 20, RenderLayers.EDITING_AIDS), in any of its usual spellings.
const BIT := "(\\b1u?\\s*<<\\s*19u?\\b|\\b524288u?\\b|\\b0x0*80000u?\\b)"


func test_d1_the_glow_shader_asks_whether_the_camera_sees_layer_20() -> void:
	var code: String = (load(SHADER) as Shader).code
	var comments: RegEx = RegEx.create_from_string("//[^\\n]*|/\\*[\\s\\S]*?\\*/")
	code = comments.sub(code, "", true)
	assert_str(code).contains("CAMERA_VISIBLE_LAYERS")
	(
		assert_object(RegEx.create_from_string(BIT).search(code))
		. override_failure_message("the shader does not name layer 20 (bit 19)")
		. is_not_null()
	)


func test_d1_the_glow_shader_has_no_new_uniform() -> void:
	var names: Array[String] = []
	var uniform: RegEx = RegEx.create_from_string("(?m)^\\s*uniform\\s+\\w+\\s+(\\w+)")
	for found: RegExMatch in uniform.search_all((load(SHADER) as Shader).code):
		names.append(found.get_string(1))
	assert_array(names).is_equal(
		["glow_colour", "fresnel_strength", "fresnel_power", "glow_lift"].duplicate()
	)
