## A single bullet.
##
## This is a plain Object rather than a Node, which is what keeps it cheap. It has no children,
## no physics body and no _process() of its own: BulletManager moves, collides and draws every bullet.
## Create bullets with Danmaku.spawn_bullet(), never with Bullet.new().
##
## Bullets are freed for real by the BulletManager. If you hold on to one across an "await",
## check is_instance_valid(bullet) before using it, the same as you would for a node.
class_name Bullet extends Object

signal finished_spawning

signal acceleration_finished

signal started_freeing(bullet: Bullet)

## How long the clearing animation lasts, in seconds.
const DELETE_TIME: float = 0.2

## The radius of a hitbox before the bullet type's hitbox transform is applied (see Danmaku.type_dict).
const HITBOX_RADIUS: float = 10.0

#region Movement

var position: Vector2

## Bullets have no parent, so this is always the same as position.
var global_position: Vector2:
	get: return position
	set(value): position = value

## In pixels per second.
var velocity: Vector2

## In radians. While the bullet is alive, this follows its velocity.
var rotation: float = 0

var rotation_degrees: float:
	get: return rad_to_deg(rotation)
	set(value): rotation = deg_to_rad(value)

## How fast the bullet is moving, in pixels per frame.
var speed: float = 1
func get_speed() -> float:
	return velocity.length() / 60
func set_speed(value: float) -> void:
	speed = value
	update_velocity(speed, angle)

## In degrees, which direction the bullet is facing.
var angle: float = 0
func get_angle() -> float:
	if velocity.is_zero_approx():
		return angle
	else:
		return rad_to_deg(velocity.angle())
func set_angle(value: float) -> void:
	angle = value
	rotation = _to_rotation(value)
	update_velocity(speed, angle)

## in degrees, how much a bullet's angle changes per frame.
var curve: float = 0

## In radians, how much the bullet spins per frame on top of facing its direction.
var spin: float = 0
var init_spin: float = 0

var accelerating: bool = false
var accel_tween: Tween

#endregion

#region Appearance

## Changing this also replaces passive_rotation with the new type's own value,
## and restarts the sprite's rotation and animation.
var bullet_type: Danmaku.Bullet_Type = Danmaku.TYPE_CIRCLE:
	set(value):
		bullet_type = value
		var definition: Array = Danmaku.type_dict[value]
		passive_rotation = definition[3] if definition.size() > 3 else 0.0
		animation_frames = maxi(definition[4], 1) if definition.size() > 4 else 1
		animation_fps = definition[5] if definition.size() > 5 else 8.0
		sprite_rotation = 0
		animation_time = 0
		var shape: PackedVector2Array = definition[2]
		hitbox = Transform2D(shape[0], shape[1], shape[2])
		harmless = hitbox == Transform2D(Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
		_update_bound()

var color: Color = Color.RED

var inverted_color: bool = false

## Changes the bullet's blending mode from MIX to ADD.
## Purely aesthetic, just makes some nice contrast.
var add_blending: bool = true

## Tints the whole bullet. Its alpha is the bullet's transparency.
var modulate: Color = Color.WHITE

## The bullet's transparency.
var alpha: float:
	get: return modulate.a
	set(value): modulate.a = clampf(value, 0, 1)
func set_alpha(value: float) -> void:
	alpha = value
func get_alpha() -> float:
	return modulate.a

## The bullet's size. This scales the hitbox too.
var size: Vector2 = Vector2.ONE:
	set(value):
		size = value
		_update_bound()
func set_size(value: Vector2) -> void:
	size = value

## The same as size.
var scale: Vector2:
	get: return size
	set(value): size = value

## Bullets with a higher z_index are drawn on top.
var z_index: int = 0

## In degrees, how much the sprite turns per physics frame. Does not affect the hitbox or direction.
## Each bullet type has its own default (see Danmaku.type_dict), so set this after bullet_type.
var passive_rotation: float = 0
var sprite_rotation: float = 0

## How many frames the bullet type's animation has. Set by bullet_type.
var animation_frames: int = 1

## In frames per second, how fast the animation plays.
var animation_fps: float = 8

## In seconds, how long the animation has been playing.
var animation_time: float = 0

#endregion

#region State

## In seconds, how long the bullet delays before firing.
## The bullet cannot be cancelled and it cannot hit the player during this time.
var delay: float = 0.2

## In frames, how long the bullet persists in-game before disappearing. Set to -1 to let it persist indefinitely (do so with caution).
var lifetime_frames: int = 720

## if a bullet is able to be deleted by most usual bullet clearing methods, such as special attacks or hitting an obstacle, it is considered cancellable. 
## A bullet should not be cancellable if it has significant importance to a pattern such that a pattern would break in an irrecoverable way without it.
## This can also be used if you just want to be mean to the player and don't want them to cancel bullets for whatever reason.
var cancellable: bool = true

## Player bullets hit enemies instead of the player. Set with Danmaku.set_player_bullet().
var player_bullet: bool = false

## How much health a player bullet takes from an enemy.
var damage: float = 10

## Has the player already grazed this bullet?
var grazed: bool = false

var spawning: bool = true

## is the current bullet in the start_free() process?
var freeing: bool = false

## The bullet is finished, and BulletManager will free it on its next pass.
var dead: bool = false

## The bullet type's hitbox: a circle of HITBOX_RADIUS, stretched and moved by this transform.
var hitbox: Transform2D

## True for bullet types without a hitbox (TYPE_SLAVE). They never hit anything.
var harmless: bool = false

var hitbox_disabled: bool = true

## No part of the hitbox is further than this from the bullet's position.
var bound: float = 0

## The enemies a player bullet is currently touching, so that each one is only hit on contact.
var touching: Array[Enemy] = []

## Whether the bullet has been inside the stage's ClearBorder yet.
var entered_field: bool = false

# Used by the spawning and clearing animations. These only change how the bullet is drawn.
var _anim_time: float = 0
var _predelay: float = 0
var _delete_type: int = Danmaku.DELETE_FADEGROW
var _anim_scale: float = 1
var _anim_alpha: float = 1

var _tweens: Array[Tween] = []

#endregion

## Called by BulletManager once the code that spawned the bullet is done setting it up.
func begin() -> void:
	if dead or freeing: return
	rotation = _to_rotation(get_angle())
	if delay > 0:
		_anim_scale = 2
		_anim_alpha = 0
	else:
		_finish_spawning()

func _finish_spawning() -> void:
	_anim_scale = 1
	_anim_alpha = 1
	spawning = false
	enable_hitbox()
	finished_spawning.emit()

## Advances the bullet by one physics frame, and clears it if it leaves clear_area. Called by BulletManager.
## Returns whether the bullet can hit something afterwards.
func tick(delta: float, clear_area: Rect2) -> bool:
	if dead: return false
	
	# Automatically handles the rotation.
	if spin: init_spin += spin
	rotation = velocity.angle() + init_spin
	if passive_rotation: sprite_rotation += deg_to_rad(passive_rotation)
	if animation_frames > 1: animation_time += delta
	
	# Curves the bullet's trajectory.
	if curve != 0:
		set_angle(get_angle() + curve)
	
	if freeing:
		_tick_freeing(delta)
	else:
		# Ticks down the bullet's lifetime, freeing the bullet at 0.
		if lifetime_frames > 0:
			lifetime_frames -= 1
			if lifetime_frames == 0: start_free()
		if spawning and not freeing:
			_anim_time += delta
			if _anim_time >= delay:
				_finish_spawning()
			else:
				_anim_alpha = _anim_time / delay
				_anim_scale = 2 - _anim_alpha
	
	if not spawning:
		position += velocity * (Engine.time_scale / 60.0)
	
	if hitbox_disabled: return false
	if clear_area.has_point(position):
		entered_field = true
	elif entered_field and not clear_area.grow(bound).has_point(position):
		start_free()
		return false
	return not harmless

func _tick_freeing(delta: float) -> void:
	if _predelay > 0:
		_predelay -= delta
		return
	_anim_time += delta
	if _anim_time >= DELETE_TIME:
		dead = true
		return
	# The same curve as a Tween with EASE_OUT and TRANS_CIRC.
	var t: float = _anim_time / DELETE_TIME - 1
	var progress: float = sqrt(1 - t * t)
	_anim_alpha = 1 - progress
	if _delete_type != Danmaku.DELETE_FADE:
		_anim_scale = 1 + progress

## Clears the bullet. From this moment on it can no longer hit anything.
## predelay is how many seconds to wait before the clearing animation starts.
func start_free(delete_type: int = Danmaku.DELETE_FADEGROW, predelay: float = 0.0) -> void:
	if dead: return
	if not freeing:
		freeing = true
		started_freeing.emit(self)
		kill_acceleration()
		set_speed(get_speed() / 10)
		disable_hitbox()
		_delete_type = delete_type
		_predelay = predelay
		_anim_time = 0
	if delete_type == Danmaku.DELETE_INSTANT and predelay <= 0:
		dead = true

## Removes the bullet without any animation or signal.
func queue_free() -> void:
	dead = true

## Updates the linear velocity to match the current speed & angle.
func update_velocity(current_speed: float, current_angle: float) -> void:
	# Not Vector2.from_angle(), which is too imprecise for huge angles such as those from randi().
	var radian: float = deg_to_rad(current_angle)
	velocity = Vector2(cos(radian), sin(radian)) * (current_speed * 60.0)

# Wraps an angle in degrees to a single turn, in radians. Transforms are too imprecise for huge angles.
func _to_rotation(degrees: float) -> float:
	return deg_to_rad(fposmod(degrees, 360))

## Simple function that waits for a certain amount of frames.
func frame_timer(frames: int) -> void:
	for i in frames:
		await Gametray.get_tree().physics_frame

## Accelerates a bullet to a given speed over time.
## If accelerate is called again while already accelerating, the current acceleration is overridden.
func accelerate(final_speed: float, time_sec: float) -> void:
	if accel_tween != null: accel_tween.kill()
	accelerating = true
	accel_tween = create_tween()
	accel_tween.tween_method(set_speed, get_speed(), final_speed, time_sec)
	await accel_tween.finished
	accelerating = false
	acceleration_finished.emit()

func kill_acceleration() -> void:
	if accel_tween != null: accel_tween.kill()
	accelerating = false

func change_angle(new_angle: float, time_sec: float, tween_ease: Tween.EaseType = Tween.EASE_OUT, trans_type: Tween.TransitionType = Tween.TRANS_CIRC) -> void:
	var tween = create_tween().set_ease(tween_ease).set_trans(trans_type)
	tween.tween_method(set_angle, get_angle(), new_angle, time_sec)

## Creates a Tween that stops when the bullet is freed, the same as Node.create_tween().
func create_tween() -> Tween:
	var tween: Tween = Gametray.bullets.create_tween()
	_tweens.append(tween)
	return tween

func kill_tweens() -> void:
	for tween in _tweens:
		tween.kill()
	_tweens.clear()

func disable_hitbox() -> void:
	hitbox_disabled = true

func enable_hitbox() -> void:
	hitbox_disabled = false

func is_hitbox_disabled() -> bool:
	return hitbox_disabled

func wait(time_sec: float) -> void:
	await Tool.quick_timer(time_sec).timeout

func set_behavior(behavior: Callable, args: Array) -> void:
	behavior.call(args)

func set_bullet_type(value: Danmaku.Bullet_Type) -> void:
	bullet_type = value
func get_bullet_type() -> Danmaku.Bullet_Type:
	return bullet_type
func set_color(value: Color = Color.RED, inverted: bool = false) -> void:
	color = value
	inverted_color = inverted
func get_color() -> Color:
	return color
func is_inverted() -> bool:
	return inverted_color
func set_passive_rotation(passive_rotation_degrees: float) -> void:
	passive_rotation = passive_rotation_degrees

## Writes how the bullet looks to a MultiMesh buffer. Called by BulletManager.
## first_cell is where the bullet type's first animation frame is in the shader's list of cells.
## See bullet.gdshader for what the color and custom data mean.
func write_instance(buffer: PackedFloat32Array, at: int, first_cell: int) -> void:
	var cell: int = first_cell
	if animation_frames > 1: cell += posmod(int(animation_time * animation_fps), animation_frames)
	var direction: Vector2 = Vector2.from_angle(rotation)
	var x_axis: Vector2 = direction * (size.x * _anim_scale)
	var y_axis: Vector2 = direction.orthogonal() * (-size.y * _anim_scale)
	if sprite_rotation:
		# The sprite turns inside of the bullet, so stretched bullets keep being stretched the same way.
		var turn: Vector2 = Vector2.from_angle(sprite_rotation)
		var turned_x: Vector2 = x_axis * turn.x + y_axis * turn.y
		y_axis = y_axis * turn.x - x_axis * turn.y
		x_axis = turned_x
	buffer[at] = x_axis.x
	buffer[at + 1] = y_axis.x
	buffer[at + 3] = position.x
	buffer[at + 4] = x_axis.y
	buffer[at + 5] = y_axis.y
	buffer[at + 7] = position.y
	buffer[at + 8] = color.r
	buffer[at + 9] = color.g
	buffer[at + 10] = color.b
	buffer[at + 11] = color.a * modulate.a * _anim_alpha
	buffer[at + 12] = cell * 4 + int(inverted_color) * 2 + int(add_blending)
	buffer[at + 13] = modulate.r
	buffer[at + 14] = modulate.g
	buffer[at + 15] = modulate.b

## The size the bullet is drawn at, including the spawning and clearing animations.
func get_visual_size() -> Vector2:
	return size * _anim_scale

#region Hitbox

func _update_bound() -> void:
	bound = (hitbox.origin.length() + HITBOX_RADIUS * maxf(hitbox.x.length(), hitbox.y.length())) \
	* maxf(absf(size.x), absf(size.y))

## Whether the bullet's hitbox can currently hit something.
func can_hit() -> bool:
	return not (hitbox_disabled or harmless or dead)

## Whether the bullet's hitbox overlaps the given circle.
## Hitboxes can be ellipses. As in Godot's own circle collision, the ellipse is measured
## along the line between the two centers.
func touches_circle(center: Vector2, radius: float) -> bool:
	var reach: float = bound + radius
	if position.distance_squared_to(center) > reach * reach: return false
	var shape: Transform2D = Transform2D(rotation, size, 0, position) * hitbox
	var offset: Vector2 = center - shape.origin
	var distance: float = offset.length()
	if is_zero_approx(distance): return true
	var direction: Vector2 = offset / distance
	var extent: float = HITBOX_RADIUS * Vector2(shape.x.dot(direction), shape.y.dot(direction)).length()
	return distance < radius + extent

#endregion
