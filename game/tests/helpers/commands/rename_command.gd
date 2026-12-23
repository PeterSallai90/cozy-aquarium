extends Command
## Test-only rename of the aquarium (#214 A15, A20); the player-facing command belongs to #69.

var _model: AquariumModel = null
var _before: String = ""
var _after: String = ""


func _init(model: AquariumModel, new_name: String) -> void:
	_model = model
	_before = model.get_aquarium_name()
	_after = new_name


func do() -> bool:
	_model.apply_set_name(_after)
	return true


func undo() -> bool:
	_model.apply_set_name(_before)
	return true
