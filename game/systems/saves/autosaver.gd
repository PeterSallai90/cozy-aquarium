class_name Autosaver
extends Node
## The timer of the autosave (#215, ADR 0019 rule 6): counts frame time, asks the AquariumSession
## to start a tick and picks up its result. It reports what the player has to be told.

## Every autosave that failed.
signal failed
## A file of a newer game version pauses the autosave; sent at most once per run.
signal blocked

## The only place of the interval.
const INTERVAL_S: float = 300.0

var _session: AquariumSession = null
var _elapsed_s: float = 0.0
var _told_blocked: bool = false


## Before the node enters the tree.
func setup(session: AquariumSession) -> void:
	_session = session
	_session.autosave_finished.connect(_on_autosave_finished)
	EventBus.aquarium_opened.connect(_on_aquarium_opened)


func _process(delta: float) -> void:
	step(delta)


## A due tick that cannot start (a command, a load, an unanswered leftover) stays due.
func step(delta_s: float) -> void:
	_session.poll_autosave()
	_elapsed_s += delta_s
	if _elapsed_s >= INTERVAL_S and _session.start_autosave():
		_elapsed_s = 0.0


## The five minutes start again, but a tick that is already due stays due.
func _on_aquarium_opened() -> void:
	if _elapsed_s < INTERVAL_S:
		_elapsed_s = 0.0


func _on_autosave_finished(outcome: AutosaveJob.Outcome) -> void:
	if outcome == AutosaveJob.Outcome.FAILED:
		failed.emit()
	elif outcome == AutosaveJob.Outcome.BLOCKED and not _told_blocked:
		_told_blocked = true
		blocked.emit()
