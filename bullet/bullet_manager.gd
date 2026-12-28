## Moves, collides and draws every bullet.
##
## Gametray creates one of these for itself, found at Gametray.bullets.
## All bullets that share a z_index are drawn with a single draw call, from one texture that
## every sprite in Danmaku.type_dict is copied onto when the game starts.
class_name BulletManager extends Node2D

## How far above their own z_index bullets are drawn, so that they appear on top of nearly everything.
const Z_OFFSET: int = 10

## The most bullet types the shader supports. If you raise this, raise it in bullet.gdshader too.
const MAX_TYPES: int = 64

## Numbers per bullet in a MultiMesh buffer: 8 for the transform, 4 for color, 4 for custom data.
const STRIDE: int = 16

## Every bullet in the game, oldest first.
var list: Array[Bullet] = []

## Bullets that leave this area are cleared. Set by the stage's ClearBorder.
var clear_area: Rect2 = Rect2(-512, -368, 1024, 1152)

## Bullets that were spawned but have not begun yet.
var _pending: Array[Bullet] = []

## Everything needed to draw the bullets of one z_index.
class Layer:
	var multimesh: MultiMesh
	var buffer: PackedFloat32Array
	var count: int = 0

var _layers: Dictionary[int, Layer] = {}
var _material: ShaderMaterial
var _mesh: ArrayMesh
var _needs_draw: bool = false
var _ticking: bool = false

func _init() -> void:
	name = "BulletManager"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	# Runs after the player and enemies have moved.
	process_physics_priority = 100

func _ready() -> void:
	_build_mesh()
	_build_material()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for bullet in list:
			bullet.free()
		list.clear()

## Registers a bullet. Used by Danmaku.spawn_bullet().
func add(bullet: Bullet) -> void:
	list.append(bullet)
	if _pending.is_empty(): _begin_pending.call_deferred()
	_pending.append(bullet)

# Deferred, so that patterns can change a bullet right after spawning it.
func _begin_pending() -> void:
	var begun: Array[Bullet] = _pending
	_pending = []
	_enforce_limit()
	for bullet in begun:
		if is_instance_valid(bullet): bullet.begin()

# Removes the oldest bullets past Gametray.max_bullet_count, which applies to enemy and player bullets separately.
func _enforce_limit() -> void:
	if list.size() <= Gametray.max_bullet_count: return
	
	var enemy_excess: int = -Gametray.max_bullet_count
	var player_excess: int = -Gametray.max_bullet_count
	for bullet in list:
		if bullet.dead: continue
		if bullet.player_bullet: player_excess += 1
		else: enemy_excess += 1
	
	for i in list.size():
		if enemy_excess <= 0 and player_excess <= 0: return
		var bullet: Bullet = list[i]
		if bullet.dead or not (bullet.cancellable or bullet.freeing): continue
		if bullet.player_bullet:
			if player_excess <= 0: continue
			player_excess -= 1
		else:
			if enemy_excess <= 0: continue
			enemy_excess -= 1
		bullet.start_free(Danmaku.DELETE_INSTANT)

## Removes every bullet immediately, without any animation.
func clear() -> void:
	for bullet in list:
		bullet.dead = true
	# If a bullet is what caused this, tick() removes them once it is done.
	if not _ticking:
		_remove_dead()
		_draw_bullets()

func _physics_process(delta: float) -> void:
	_ticking = true
	var player: Player = Stage.player if is_instance_valid(Stage.player) else null
	var player_position: Vector2
	var hit_radius: float
	var graze_radius: float
	if player != null:
		player_position = player.global_position
		hit_radius = player.get_hitbox_radius()
		graze_radius = player.get_graze_radius()
	
	var enemies: Array[Enemy] = _get_enemies()
	
	var any_dead: bool = false
	# Bullets spawned during this loop wait until the next frame.
	for i in list.size():
		var bullet: Bullet = list[i]
		if bullet.tick(delta, clear_area):
			if bullet.player_bullet:
				_check_enemies(bullet, enemies)
			elif player != null and not player.invincible:
				var reach: float = bullet.bound + graze_radius
				if bullet.position.distance_squared_to(player_position) < reach * reach:
					_check_player(bullet, player, player_position, hit_radius, graze_radius)
		elif bullet.dead:
			any_dead = true
	
	_ticking = false
	if any_dead: _remove_dead()
	_needs_draw = true

func _process(_delta: float) -> void:
	# Bullets only move on physics frames, so there is nothing new to draw in between.
	if _needs_draw:
		_needs_draw = false
		_draw_bullets()

func _remove_dead() -> void:
	var alive: Array[Bullet] = []
	for bullet in list:
		if bullet.dead:
			bullet.kill_tweens()
			bullet.free()
		else:
			alive.append(bullet)
	list = alive

#region Collision

func _get_enemies() -> Array[Enemy]:
	var enemies: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group("enemy"):
		if node is Enemy and node.hitbox != null and not node.is_queued_for_deletion():
			enemies.append(node)
	return enemies

func _check_player(bullet: Bullet, player: Player, center: Vector2, hit_radius: float, graze_radius: float) -> void:
	if not bullet.can_hit(): return
	if not bullet.grazed and bullet.touches_circle(center, graze_radius):
		bullet.grazed = true
		player.grazed.emit()
	if bullet.touches_circle(center, hit_radius):
		player.hit(bullet)

func _check_enemies(bullet: Bullet, enemies: Array[Enemy]) -> void:
	for enemy in enemies:
		if not bullet.can_hit(): return
		if bullet.touches_circle(enemy.hitbox.global_position, enemy.hitbox.get_radius()):
			if not enemy in bullet.touching:
				bullet.touching.append(enemy)
				enemy.hit_by_bullet(bullet)
		elif bullet.touching:
			bullet.touching.erase(enemy)

## Gets all bullets whose hitbox overlaps a circle.[br]
## Bullets that can't hit anything are skipped, unless include_harmless is true. That adds bullets that are still
## spawning, have their hitbox disabled, or have no hitbox at all (TYPE_SLAVE). Bullets being cleared are always skipped.
func get_bullets_in_circle(center: Vector2, radius: float, include_harmless: bool = false) -> Array[Bullet]:
	var found: Array[Bullet] = []
	for bullet in list:
		if bullet.dead or bullet.freeing: continue
		if (include_harmless or bullet.can_hit()) and bullet.touches_circle(center, radius):
			found.append(bullet)
	return found

## Gets all bullets whose hitbox overlaps a RectangleShape2D, such as that of a bomb.
func get_bullets_in_rectangle(node: CollisionShape2D) -> Array[Bullet]:
	var found: Array[Bullet] = []
	var node_to_global: Transform2D = node.global_transform
	if is_zero_approx(node_to_global.determinant()): return found
	var node_to_local: Transform2D = node_to_global.affine_inverse()
	var half: Vector2 = (node.shape as RectangleShape2D).size / 2
	for bullet in list:
		if not bullet.can_hit(): continue
		# The point of the rectangle closest to the bullet.
		var point: Vector2 = node_to_global * (node_to_local * bullet.position).clamp(-half, half)
		if bullet.touches_circle(point, 0):
			found.append(bullet)
	return found

## Gets all enemies whose hitbox overlaps a circle.
func get_enemies_in_circle(center: Vector2, radius: float) -> Array[Enemy]:
	var found: Array[Enemy] = []
	for enemy in _get_enemies():
		var reach: float = radius + enemy.hitbox.get_radius()
		if enemy.hitbox.global_position.distance_squared_to(center) < reach * reach:
			found.append(enemy)
	return found

#endregion

#region Drawing

func _draw_bullets() -> void:
	for layer: Layer in _layers.values():
		layer.count = 0
	
	var layer: Layer = null
	var layer_z: int = 0
	# This is the layer's own buffer and not a copy, because packed arrays are passed by reference.
	var buffer: PackedFloat32Array
	for bullet in list:
		if layer == null or bullet.z_index != layer_z:
			layer_z = bullet.z_index
			layer = _get_layer(layer_z)
			buffer = layer.buffer
		
		var at: int = layer.count * STRIDE
		layer.count += 1
		if at >= buffer.size():
			_grow_layer(layer)
			buffer = layer.buffer
		
		var bullet_size: Vector2 = bullet.size * bullet._anim_scale
		bullet.write_instance(buffer, at)
	
	for used: Layer in _layers.values():
		if used.count > 0: used.multimesh.buffer = used.buffer
		used.multimesh.visible_instance_count = used.count

func _get_layer(z: int) -> Layer:
	if _layers.has(z): return _layers[z]
	var layer: = Layer.new()
	layer.multimesh = MultiMesh.new()
	layer.multimesh.transform_format = MultiMesh.TRANSFORM_2D
	layer.multimesh.use_colors = true
	layer.multimesh.use_custom_data = true
	layer.multimesh.mesh = _mesh
	# Bullets can be anywhere, so never skip drawing them. This also saves Godot from measuring them.
	layer.multimesh.custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	_layers[z] = layer
	
	var node: = MultiMeshInstance2D.new()
	node.multimesh = layer.multimesh
	node.material = _material
	node.z_index = z + Z_OFFSET
	add_child(node)
	return layer

func _grow_layer(layer: Layer) -> void:
	var capacity: int = maxi(256, layer.multimesh.instance_count * 2)
	layer.multimesh.instance_count = capacity
	layer.buffer.resize(capacity * STRIDE)

## A 1x1 square. The shader scales it to the size of the bullet type's sprite.
func _build_mesh() -> void:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

## Copies every bullet sprite onto one texture, with the top sprites to the right of the bottom ones.
## Call this again if you change Danmaku.type_dict while the game is running.
func _build_material() -> void:
	const PADDING: int = 1
	var cells: Array[Vector4] = []
	cells.resize(MAX_TYPES)
	var atlas_size: Vector2i = Vector2i(1, 1)
	for type: int in Danmaku.type_dict:
		if type >= MAX_TYPES:
			push_error("Bullet type %d is past the limit of %d types." % [type, MAX_TYPES])
			continue
		var cell_size: Vector2i = Vector2i.ZERO
		for texture: Texture2D in Danmaku.type_dict[type].slice(0, 2):
			if texture != null: cell_size = cell_size.max(Vector2i(texture.get_size()))
		cells[type] = Vector4(0, atlas_size.y, cell_size.x, cell_size.y)
		atlas_size.x = maxi(atlas_size.x, cell_size.x * 2 + PADDING)
		atlas_size.y += cell_size.y + PADDING
	
	var atlas: Image = Image.create_empty(atlas_size.x, atlas_size.y, false, Image.FORMAT_RGBA8)
	for type: int in Danmaku.type_dict:
		if type >= MAX_TYPES: continue
		var cell: Vector4 = cells[type]
		for layer in 2:
			var texture: Texture2D = Danmaku.type_dict[type][layer]
			if texture == null: continue
			var image: Image = texture.get_image()
			if image == null: continue
			if image.is_compressed(): image.decompress()
			image.convert(Image.FORMAT_RGBA8)
			var corner: Vector2i = Vector2i(int(cell.x) + layer * (int(cell.z) + PADDING), int(cell.y))
			var centered: Vector2i = (Vector2i(int(cell.z), int(cell.w)) - image.get_size()) / 2.0
			atlas.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), corner + centered)
	
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://bullet/bullet.gdshader")
	_material.set_shader_parameter("atlas", ImageTexture.create_from_image(atlas))
	_material.set_shader_parameter("cells", cells)

#endregion
