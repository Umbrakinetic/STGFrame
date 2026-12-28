class_name Enemy
extends CharacterBody2D

enum SpriteType {
	COMMON_FAIRY,
	SUNFLOWER_FAIRY,
}

## Add an entry here for every SpriteType that has a texture.
var sprite_dict: Dictionary[SpriteType, Texture2D] = {
	SpriteType.COMMON_FAIRY : preload("uid://dqf8esnt16soc"),
}

## Which sprite the enemy uses; Danmaku.spawn_enemy() sets this.
var sprite: SpriteType:
	set(value):
		sprite = value
		if sprite_dict.has(sprite):
			$Sprite2D.texture = sprite_dict[sprite]
		else:
			push_warning("Enemy.sprite_dict has no texture for %s yet." % SpriteType.find_key(sprite))

@export var health: float = 10

@export var drops: Dictionary [Item.ItemType, int]

@onready var player = Stage.player

@onready var hitbox: Hitbox = $Hitbox

## Determines whether the enemy can go past the off-screen borders that clear bullets
## and enemies by default.
var allowed_out_of_bounds: bool = false

## Used in the event that an enemy that can drop items shouldn't.
## (currently, only when full-clearing a screen of bullets and enemies.)
var drops_items: bool = true

var invincible: bool = false

signal died

func _ready() -> void:
	pass

func _physics_process(delta: float) -> void:
	move_and_slide()

var dying: bool = false

## Called by the BulletManager when a player bullet touches this enemy.
func hit_by_bullet(bullet: Bullet) -> void:
	if bullet.cancellable: bullet.start_free()
	_damaged()
	if invincible: return
	take_damage(bullet.damage)


func take_damage(damage_value: float) -> void:
	if invincible: return
	health -= damage_value
	if health <= 0 and not dying:
		dying = true 
		_die()

func _damaged():
	pass

func _die() -> void:
	var die_fx: = preload("uid://7qebyenh7k7e").instantiate()
	Gametray.add_child(die_fx)
	die_fx.global_position = global_position
	die_fx.get_child(0).play("radial_burst")
	
	died.emit()
	Tool.oneshot_sound(preload("uid://dhm262tj0gt2e"), 1, 0.65)
	if drops_items: give_drops()
	queue_free()

func give_drops() -> void:
	for type in drops:
		for count in drops[type]:
			pass
			var item: Item = preload("uid://bcdxc2w8v28fs").instantiate()
			Gametray.call_deferred("add_child", item)
			item.sprite = type
			item.type = type
			item.global_position = global_position + Tool.rand_vector2(128, 128)
			item.global_position.x = clamp(item.global_position.x, -384, 384)
			##add item spawning

func wait(time_sec) -> void:
	if not is_inside_tree(): await tree_entered
	await get_tree().create_timer(time_sec, false, true).timeout

## Waits for an exact number of physics frames (60 per second). Like wait(), it stops while the game is paused.
func wait_frames(frames: int) -> void:
	# Half a frame short, so that rounding can't add an extra frame.
	await wait((frames - 0.5) / Engine.physics_ticks_per_second)

func set_behavior(behavior:Callable, args: Array) -> void:
	behavior.call(args)
