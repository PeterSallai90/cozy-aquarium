extends GdUnitTestSuite
## #227 criterion D1, what the picture leaves out: the editing aids are only on render layer 20
## (ADR 0018 rule 21) and the game camera still sees them; PictureTaker gives no picture headless.
## Owner of the file group: developer. The selection glow is in test_picture_glow_shader.gd. That
## the rendered picture has no UI and no aids needs a renderer and is checked by hand.

const Menu := preload("res://tests/helpers/save_menu_rig.gd")
const LabelRig := preload("res://tests/helpers/fish_label_rig.gd")
const Api := preload("res://tests/helpers/fish_api.gd")
const Slots := preload("res://tests/helpers/save_slot_rig.gd")
const Factory := preload("res://tests/helpers/factory.gd")
const SaveFixtures := preload("res://tests/helpers/save_fixtures.gd")
const SourceScan := preload("res://tests/helpers/source_scan.gd")
const Ui := preload("res://tests/helpers/tank_ui_rig.gd")

const LAYERS_SCRIPT := "res://systems/render_layers.gd"
const TAKER_SCRIPT := "res://systems/camera/picture_taker.gd"
const LAYER_20 := 1 << 19

var _dir: String = ""
var _saved_locale: String = ""
var _language_state: Dictionary = {}


func before_test() -> void:
	_saved_locale = TranslationServer.get_locale()
	_language_state = Ui.begin_language_isolation("picture_aids_lang")
	_dir = SaveFixtures.make_dir("picture_aids")


func after_test() -> void:
	SaveFixtures.remove_dir(_dir)
	Ui.end_language_isolation(_language_state, _saved_locale)


func _exists(path: String) -> bool:
	var found: bool = ResourceLoader.exists(path)
	assert_bool(found).override_failure_message("%s is missing" % path).is_true()
	return found


func test_d1_editing_aids_are_render_layer_20() -> void:
	if not _exists(LAYERS_SCRIPT):
		return
	var constants: Dictionary = (load(LAYERS_SCRIPT) as GDScript).get_script_constant_map()
	assert_int(constants.get("EDITING_AIDS", 0)).is_equal(LAYER_20)


func test_d1_every_mesh_of_the_placement_ghost_is_only_on_layer_20() -> void:
	var root: Node3D = Node3D.new()
	var outer: MeshInstance3D = MeshInstance3D.new()
	outer.mesh = BoxMesh.new()
	var inner: MeshInstance3D = MeshInstance3D.new()
	inner.mesh = BoxMesh.new()
	root.add_child(outer)
	outer.add_child(inner)
	outer.owner = root
	inner.owner = root
	var scene: PackedScene = PackedScene.new()
	assert_int(scene.pack(root)).is_equal(OK)
	root.free()
	var ghost: ItemGhost = auto_free(ItemGhost.new())
	add_child(ghost)
	assert_bool(ghost.show_item(&"test_item", scene)).is_true()
	var meshes: Array[Node] = ghost.find_children("*", "GeometryInstance3D", true, false)
	assert_int(meshes.size()).is_equal(2)
	for node: Node in meshes:
		assert_int((node as GeometryInstance3D).layers).is_equal(LAYER_20)


func test_d1_every_fish_name_label_is_only_on_layer_20() -> void:
	var source: AquariumModel = Slots.model("Tank")
	source.apply_insert_fish(Factory.fish("f1000001", &"neon_tetra", 0, "Nemo"), 0)
	var path: String = LabelRig.settings_path(_dir)
	var lr: LabelRig.LabelRig = LabelRig.open(self, source, path, true)
	var labels: Array[Label3D] = LabelRig.all_labels(lr)
	assert_int(labels.size()).is_equal(1)
	for label: Label3D in labels:
		assert_int(label.layers).is_equal(LAYER_20)
	LabelRig.close(lr)


func test_d1_the_game_camera_still_sees_layer_20() -> void:
	var m: Menu = Menu.new()
	if not await m.open(self, _dir):
		return
	var camera: Camera3D = m.main.get_viewport().get_camera_3d()
	assert_int(camera.cull_mask & LAYER_20).is_equal(LAYER_20)
	m.close()


## Fixed here: the property holds the default, so that the wiring can be seen headless.
func test_d1_main_takes_its_pictures_with_a_picture_taker() -> void:
	var m: Menu = Menu.new()
	if not await m.open(self, _dir):
		return
	var taker: Node = m.main.get_node_or_null("PictureTaker")
	assert_object(taker).override_failure_message("Main has no PictureTaker").is_not_null()
	assert_bool("save_picture_source" in m.main).is_true()
	if taker != null and "save_picture_source" in m.main:
		var source: Callable = m.main.get("save_picture_source")
		assert_bool(source.is_valid()).is_true()
		assert_object(source.get_object()).is_same(taker)
		assert_str(str(source.get_method())).is_equal("take")
	m.close()


func test_d4_the_picture_taker_gives_no_picture_headless() -> void:
	if not _exists(TAKER_SCRIPT):
		return
	var taker: Node = auto_free((load(TAKER_SCRIPT) as GDScript).new())
	add_child(taker)
	assert_object(taker.call("take")).is_null()


func test_d4_the_picture_taker_accepts_no_request_headless() -> void:
	if not _exists(TAKER_SCRIPT):
		return
	var taker: Node = auto_free((load(TAKER_SCRIPT) as GDScript).new())
	add_child(taker)
	if not taker.has_method("request"):
		assert_bool(false).override_failure_message("PictureTaker.request() is missing").is_true()
		return
	var answers: Array = []
	var done: Callable = func(image: Image) -> void: answers.append(image)
	assert_bool(taker.call("request", done)).is_false()
	assert_bool(taker.call("request", done)).is_false()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_array(answers).is_empty()


func test_d1_the_picture_camera_leaves_out_the_editing_aids_layer() -> void:
	if not _exists(TAKER_SCRIPT):
		return
	var code: String = SourceScan.strip_comments(SourceScan.read(TAKER_SCRIPT))
	assert_str(code).contains("RenderLayers.EDITING_AIDS")
