extends Area2D

var player: Player

var expanding: bool = true

func _physics_process(delta: float) -> void:
	global_position = player.global_position
	
	if Input.is_action_pressed("ui_left"):
		global_rotation_degrees = clamp(global_rotation_degrees - 0.1, -105, -75)
	if Input.is_action_pressed("ui_right"):
		global_rotation_degrees = clamp(global_rotation_degrees + 0.1, -105, -75)
	
	for i in get_overlapping_areas():
		var parent = i.get_parent()
		if parent is Enemy:
			parent.take_damage(2)
	
	for bullet in Gametray.bullets.get_bullets_in_rectangle($CollisionShape2D):
		if not bullet.player_bullet and bullet.cancellable:
			bullet.start_free()

func _ready() -> void:
	player._set_invincibility(4)
	player.speed = 100
	
	scale.y = 0
	var twn = Tool.quick_tween(self, "scale:y", 1, 1, Tween.EASE_OUT)
	twn.tween_interval(2.5)
	twn.tween_property(self, "modulate:a", 0, 0.5)
	
	await twn.finished
	player.bombing = false
	if player.focused:
		player.speed = player.default_speed / 2
	else:
		player.speed = player.default_speed
	queue_free()
