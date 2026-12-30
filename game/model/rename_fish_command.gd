class_name RenameFishCommand
extends Command
## Sets the nickname of one fish in one undoable step (#69). It stores what it is given (the UI
## cleans first) and changes nothing else. An unknown uid or an unchanged nickname is refused with
## the model untouched and no signal.

var _model: AquariumModel = null
var _uid: String = ""
var _new_nickname: String = ""
var _old_nickname: String = ""


func _init(model: AquariumModel, uid: String, nickname: String) -> void:
	_model = model
	_uid = uid
	_new_nickname = nickname


func do() -> bool:
	if _model == null:
		return false
	var fish: FishInstance = _model.get_fish(_uid)
	if fish == null or fish.nickname == _new_nickname:
		return false
	_old_nickname = fish.nickname
	return _replace(fish, _new_nickname)


func undo() -> bool:
	var fish: FishInstance = _model.get_fish(_uid)
	if fish == null:
		return false
	return _replace(fish, _old_nickname)


func _replace(fish: FishInstance, nickname: String) -> bool:
	var renamed: FishInstance = fish.copy()
	renamed.nickname = nickname
	return _model.apply_replace_fish(renamed)
