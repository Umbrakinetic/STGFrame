extends Node2D

signal player_defined

var chosen_player_type: PackedScene

## The order of stages in a full run.
var stage_order: Array = [
	preload("uid://d1vogmed8b64b"),
	preload("uid://ce4gciehm5e0h"),
	preload("uid://bygnqv77oy373"),
	
]

## Is the player attempting a playthrough of all stages? (as opposed to one stage)
var full_run: bool = false

## Did the player game over and choose "Continue" during this playthrough?
var continued_run: bool = false

## Moves, collides and draws every bullet.
var bullets: BulletManager = BulletManager.new()

func _init() -> void:
	add_child(bullets)

func clear():
	bullets.clear()
	for i in get_children():
		if i != bullets: i.queue_free()

## The max amount of enemy bullets allowed to exist at any one point.[br]
## Player bullets are counted separately, and have their own limit of the same size.[br]
## Past the limit, the oldest bullets are removed to make room. Bullets that aren't cancellable are never removed,
## so they can go over it.
var max_bullet_count: int = 3000

## A copy of the list of all bullets, oldest first.
var bullet_list: Array[Bullet]:
	get():
		return bullets.list.duplicate()

var laser_list: Array = []:
	get():
		return get_tree().get_nodes_in_group("laser")
