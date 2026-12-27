class_name Dialogue
extends Control

## The most recent tween that moves or fades actors.
var actor_tween: Tween

## Whether you can advance to the next line of dialogue.
var can_advance: bool = false

## Allows the player to fast-forward through dialogue at a fast pace.
var skip: bool = false
## How much the tween speed scales with skipping.
var skip_speed_scale: int = 5

var step_time: float = 0.4

## An Actor moves closer to the screen's center when they're speaking.
var speaking_offset: float = 20

enum ActorSide{
	LEFT,
	RIGHT
}
var side: ActorSide

## A set of sprites for each character.
## Add portraits and expressions for your characters here.
const ACTOR_SPRITES: Dictionary = {
	"Reimu" : [
		preload("uid://c1s26xl83e00n"), ##Default
		],
	"Marisa": [
		preload("uid://bbp2oncf8p3ct"), ##Default
		],
}

signal advanced

signal started
signal finished

func _ready() -> void:
	hide()

func start_dialogue():
	show()
	if Stage.player != null:
		Stage.player.can_shoot = false
		Stage.player.can_bomb = false
	
	%StageBorder.hide()
	
	%DialoguePanel.position.y += 48
	%DialoguePanel.modulate.a = 0
	var movement_tween = Tool.quick_tween(%DialoguePanel, "position:y", %DialoguePanel.position.y - 48, step_time, Tween.EASE_OUT)
	movement_tween.set_parallel(true)
	movement_tween.tween_property(%DialoguePanel, "modulate:a", 1, step_time)
	

var current_actors: Array[Actor] = []

## A character in dialogue, represented by a Sprite2D.
class Actor extends Sprite2D:
	var side: ActorSide = ActorSide.LEFT
	var speaking: bool = true:
		set(value):
			speaking = value
			modulate = Color(Color.WHITE if speaking else Color.DIM_GRAY, modulate.a)
	
	func _init(actor_sprite, actor_side, is_speaking, flipped: bool = false):
		texture = actor_sprite
		side = actor_side
		speaking = is_speaking
		modulate.a = 0
		flip_h = flipped

## Creates and returns a new Actor.
func add_actor(sprite: Texture2D, actor_side: ActorSide, speaking: bool) -> Actor:
	var actor = Actor.new(sprite, actor_side, speaking)
	%Actors.add_child(actor)
	current_actors.append(actor)
	
	var offset: float = speaking_offset * [1, -1][actor.side]
	
	actor.global_position = %ActorLeftAnchor.global_position if actor_side == ActorSide.LEFT else %ActorRightAnchor.global_position
	actor.position.x -= offset
	actor.z_index -= 1
	
	var tween = dialogue_tween()
	
	tween.tween_property(actor, "global_position:x", actor.global_position.x + offset, step_time)
	tween.tween_property(actor, "modulate:a", 1, step_time)
	
	return actor
	
func remove_actor(actor: Actor):
	current_actors.erase(actor)
	
	var tween = dialogue_tween()
	var offset: float = speaking_offset * [1, -1][actor.side]
	tween.tween_property(actor, "global_position:x", actor.global_position.x - offset, step_time)
	tween.tween_property(actor, "modulate:a", 0, step_time)
	await tween.finished
	actor.queue_free()

func dialogue_tween() -> Tween:
	actor_tween = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CIRC).set_parallel(true)
	actor_tween.set_speed_scale(1.0 + (skip_speed_scale * int(skip)))
	return actor_tween

func step(dialogue: String, speaking: Array[Actor]):
	can_advance = false
	
	%DialogueText.text = dialogue
	
	var changed = current_actors.filter(func(actor): return actor.speaking != (actor in speaking))
	
	if not changed.is_empty():
		var tween = dialogue_tween()
		for actor in changed:
			actor.speaking = not actor.speaking
			var offset: float = speaking_offset * [1, -1][actor.side]
			if not actor.speaking: offset *= -1
			tween.tween_property(actor, "global_position:x", actor.global_position.x + offset, step_time)
	
	if actor_tween != null and actor_tween.is_running():
		await actor_tween.finished
	
	can_advance = true
	await advanced


func end_dialogue():
	for i in current_actors.duplicate():
		remove_actor(i)
	
	var movement_tween = Tool.quick_tween(%DialoguePanel, "position:y", %DialoguePanel.position.y + 48, step_time, Tween.EASE_OUT)
	movement_tween.set_parallel(true)
	movement_tween.tween_property(%DialoguePanel, "modulate:a", 0, step_time)
	
	await movement_tween.finished
	
	finished.emit()
	if Stage.player != null:
		Stage.player.can_shoot = true
		Stage.player.can_bomb = true
	

func _process(delta: float) -> void:
	if Input.is_action_pressed("bomb"): 
		skip = true
		if can_advance: advanced.emit()
	else: 
		skip = false
	
	if Input.is_action_just_pressed("shoot") and can_advance:
		advanced.emit()

func test_dialogue():
	await step("...", [])
	var reimu = add_actor(ACTOR_SPRITES["Reimu"][0], ActorSide.LEFT, false)
	await step("Test1", [reimu])
	
	var marisa = add_actor(ACTOR_SPRITES["Marisa"][0], ActorSide.RIGHT, false)
	await step("Test2", [marisa])
	
	await step("Test3", [reimu])
	await step("Test4", [reimu])
	await step("Test5", [reimu, marisa])
	end_dialogue()
