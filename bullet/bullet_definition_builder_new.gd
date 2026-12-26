##Tool that easily allows building of the bullet definition.
##This includes the BulletType enum, and an editor to prepare bullet types visually.
##
##Compatible with the BulletManager setup: "Print Bullet Info" prints a ready-to-paste entry for Danmaku.bullet_info.
##
##How to use it:
##- Assign the Bottom / Top sprite textures.
##- Move / scale / rotate the "Sprites" node to set the Sprite Transform. (Leave it alone for the usual centered sprites.)
##- Pick the Hitbox Shape, then move / scale / rotate "BulletHitbox" to fit the bullet. The shape is the same default
##  shape the game uses (circle of radius 10, or a 20x20 rectangle), so what you see is exactly what the game uses.
##  The bullet faces right (0 degrees) in here, like it does in-game at angle 0.
##- Set Frames / Anim Fps / Passive Rotation to preview animation and spin, then press the Print buttons.
##
##The "Spin" node only exists to preview Passive Rotation (and the "Area2D" is just there to hold the hitbox): don't transform them.
##Press Reset Rotation before saving the scene if the preview was spinning.

@tool
extends Node2D

## Keep in sync with Danmaku.HitboxShape. (Only the names matter: they are what gets printed.)
enum Shape {
	CIRCLE,
	RECTANGLE,
	NONE, ## The bullet can't hit anything.
}

## The same base shapes BulletManager builds every hitbox from.
const BASE_CIRCLE_RADIUS: float = 10.0
const BASE_RECTANGLE_SIZE: Vector2 = Vector2(20, 20)
const TICKS_PER_SECOND: float = 60.0

## The names of every bullet type, in order: used by "Print Bullet Definition List".
@export var bullet_types: PackedStringArray

var anim_time: float = 0.0

func _process(delta: float) -> void:
	if not is_node_ready():
		return
	anim_time += delta
	# Passive rotation is in degrees per tick in-game, so scale it to the editor's frame rate.
	%Spin.rotation_degrees += passive_rotation * delta * TICKS_PER_SECOND
	for sprite: Sprite2D in [%TopSprite, %BottomSprite]:
		sprite.frame = int(anim_time * anim_fps) % sprite.hframes


@export_tool_button("Print Bullet Definition List", "Script") var export_bullet_definition_string = export_bullet_definition
func export_bullet_definition() -> void:
	var enum_string: String = "enum BulletType {\n"
	for i in bullet_types:
		enum_string += "\t" + i + ",\n"
	enum_string += "}"
	print(enum_string)


@export_tool_button("Print Bullet Info", "Script") var export_bullet_info_string = export_bullet_info
func export_bullet_info() -> void:
	var key: String = bullet_name if bullet_name != "" else "NAMEHERE"
	
	var hitbox_transform: Transform2D = %BulletHitbox.transform
	if hitbox_shape == Shape.NONE:
		hitbox_transform = Transform2D.IDENTITY
	
	var bullet_info_string: String = "BulletType." + key + ": [\n" + \
	"\t" + _texture_string(%BottomSprite.texture) + ", ## Bottom sprite\n" + \
	"\t" + _texture_string(%TopSprite.texture) + ", ## Top sprite\n" + \
	"\t" + _transform_string(%Sprites.transform) + ", ## Sprite transform\n" + \
	"\tHitboxShape." + Shape.keys()[hitbox_shape] + ", ## Hitbox shape\n" + \
	"\t" + _transform_string(hitbox_transform) + ", ## Hitbox transform\n" + \
	"\t" + _float_string(passive_rotation) + ", ## Default spin (degrees per tick)\n" + \
	"\t" + str(frames) + ", ## Animation frames\n" + \
	"\t" + str(anim_fps) + ", ## Animation FPS\n" + \
	"],"
	
	print(bullet_info_string)


func _texture_string(texture: Texture2D) -> String:
	if texture == null or texture.resource_path == "":
		return "null"
	var uid: int = ResourceLoader.get_resource_uid(texture.resource_path)
	if uid == ResourceUID.INVALID_ID:
		return "preload(\"" + texture.resource_path + "\")"
	return "preload(\"" + ResourceUID.id_to_text(uid) + "\")"

func _transform_string(transform: Transform2D) -> String:
	if transform.is_equal_approx(Transform2D.IDENTITY):
		return "Transform2D.IDENTITY"
	return "Transform2D(" + _vector_string(transform.x) + ", " + _vector_string(transform.y) + ", " + _vector_string(transform.origin) + ")"

func _vector_string(vector: Vector2) -> String:
	return "Vector2(" + _float_string(vector.x) + ", " + _float_string(vector.y) + ")"

## Rounds away float noise (1.1750000476) and always prints a decimal point (0.0, not 0).
func _float_string(value: float) -> String:
	var text: String = str(snappedf(value, 0.0001))
	if not "." in text and not "e" in text:
		text += ".0"
	return text


@export_category("Bullet Properties")
## The name this bullet type gets in the BulletType enum (used by "Print Bullet Info").
@export var bullet_name: String = ""
## How many frames the sprites hold, laid out left to right in the texture. 1 = not animated.
@export var frames: int = 1:
	set(value):
		frames = max(value, 1)
		_apply_frames()
## Animation speed in frames per second.
@export var anim_fps: int = 8:
	set(value):
		anim_fps = max(value, 1)
## The hitbox's shape. Move / scale the BulletHitbox node to size it.
@export var hitbox_shape: Shape = Shape.CIRCLE:
	set(value):
		hitbox_shape = value
		_apply_hitbox_shape()
## Passive rotation of the sprites, in degrees per tick (the bullet's default spin).
@export var passive_rotation: float = 0
@export_tool_button("Reset Rotation", "Undo") var reset_rotation = func():
	passive_rotation = 0
	%Spin.rotation_degrees = 0


func _ready() -> void:
	_apply_frames()
	_apply_hitbox_shape()

func _apply_frames() -> void:
	if not is_node_ready():
		return
	%TopSprite.hframes = frames
	%BottomSprite.hframes = frames

func _apply_hitbox_shape() -> void:
	if not is_node_ready():
		return
	var hitbox: CollisionShape2D = %BulletHitbox
	match hitbox_shape:
		Shape.CIRCLE:
			if not hitbox.shape is CircleShape2D:
				var circle := CircleShape2D.new()
				circle.radius = BASE_CIRCLE_RADIUS
				hitbox.shape = circle
		Shape.RECTANGLE:
			if not hitbox.shape is RectangleShape2D:
				var rectangle := RectangleShape2D.new()
				rectangle.size = BASE_RECTANGLE_SIZE
				hitbox.shape = rectangle
	hitbox.visible = hitbox_shape != Shape.NONE
