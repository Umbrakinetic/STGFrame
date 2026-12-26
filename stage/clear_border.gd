extends Area2D

## Bullets are cleared by the BulletManager once they leave the area this polygon covers.
func _ready() -> void:
	var area: Rect2 = Rect2($CollisionPolygon2D.global_transform * $CollisionPolygon2D.polygon[0], Vector2.ZERO)
	for point in $CollisionPolygon2D.polygon:
		area = area.expand($CollisionPolygon2D.global_transform * point)
	Gametray.bullets.clear_area = area

func _on_area_entered(area: Area2D) -> void:
	var e = area.get_parent()
	if e is Enemy and not e.allowed_out_of_bounds:
		e.queue_free()
