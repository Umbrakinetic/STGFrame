@tool
class_name Hitbox
extends Area2D

@export var radius: float = 16:
	set(value):
		radius = value
		$CollisionShape2D.shape.radius = value

## The radius of the hitbox on screen.
func get_radius() -> float:
	return $CollisionShape2D.shape.radius * absf(global_scale.x)
