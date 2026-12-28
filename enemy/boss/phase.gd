class_name Phase
extends Node

var boss: Boss

var phase_health: float = 1000

## set this in _init() to make the phase a spellcard, which gives it a red healthbar
## and to show the name on screen, call boss.declare_spell() when the spellcard starts.
var spell_name: String = ""

## Does the boss give item pickups after this phase?
var give_drops: bool = true

var phase_time: int = 30

signal ended

func get_phase_time() -> int:
	return phase_time

func _ready() -> void:
	pass

func end_phase() -> void:
	emit_signal("ended")
	set_script(null)
