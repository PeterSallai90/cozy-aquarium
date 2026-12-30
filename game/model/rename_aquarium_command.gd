class_name RenameAquariumCommand
extends Command
## Sets the aquarium name in one undoable step (#69). It stores what it is given (the UI cleans
## first). An unchanged name is refused with the model untouched and no signal.

var _model: AquariumModel = null
var _new_name: String = ""
var _old_name: String = ""


func _init(model: AquariumModel, aquarium_name: String) -> void:
	_model = model
	_new_name = aquarium_name


func do() -> bool:
	if _model == null or _model.get_aquarium_name() == _new_name:
		return false
	_old_name = _model.get_aquarium_name()
	_model.apply_set_name(_new_name)
	return true


func undo() -> bool:
	_model.apply_set_name(_old_name)
	return true
