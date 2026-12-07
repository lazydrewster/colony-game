extends Node3D
## God's-eye camera: pan (WASD / arrows / middle drag), zoom (wheel), rotate (Q / E or right drag).
## Zooming in tilts the view down toward a settler's eye level, like leaning over a diorama.

var cam: Camera3D
var distance := 60.0
var target_distance := 60.0
var yaw := -PI / 2
var tilt := 0.0           # added to the automatic pitch: tilt the view yourself (Page Up/Down, right-drag)
var follow: Node3D = null
var bounds := Rect2(0, 0, 192, 192)
var terrain
var dragging_mid := false
var dragging_rot := false
var rot_drag_moved := 0.0


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 45.0
	cam.far = 900.0
	add_child(cam)
	_apply()


func pitch_for(d: float) -> float:
	return clampf(deg_to_rad(lerpf(-28.0, -62.0, clampf((d - 8.0) / 80.0, 0.0, 1.0))) + tilt, deg_to_rad(-88.0), deg_to_rad(-6.0))


func _apply() -> void:
	var p := pitch_for(distance)
	var off := Vector3(0, 0, distance).rotated(Vector3.RIGHT, p).rotated(Vector3.UP, yaw)
	cam.position = off
	cam.look_at(global_position + Vector3(0, 1.0, 0), Vector3.UP)


func _process(delta: float) -> void:
	var move := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move.y += 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move.x += 1
	if Input.is_key_pressed(KEY_Q):
		yaw += delta * 1.6
	if Input.is_key_pressed(KEY_E):
		yaw -= delta * 1.6
	if Input.is_key_pressed(KEY_PAGEUP):
		tilt = clampf(tilt + delta * 0.8, -0.9, 0.7)
	if Input.is_key_pressed(KEY_PAGEDOWN):
		tilt = clampf(tilt - delta * 0.8, -0.9, 0.7)
	if move != Vector2.ZERO:
		follow = null
		var speed := 18.0 + distance * 0.9
		var v := Vector3(move.x, 0, move.y).rotated(Vector3.UP, yaw) * speed * delta
		position += v
	if follow and is_instance_valid(follow):
		position = position.lerp(follow.global_position, clampf(delta * 5.0, 0.0, 1.0))
	position.x = clampf(position.x, bounds.position.x - 30, bounds.end.x)
	position.z = clampf(position.z, bounds.position.y, bounds.end.y)
	if terrain:
		position.y = lerpf(position.y, maxf(terrain.height_at(position.x, position.z), 0.0), clampf(delta * 4.0, 0, 1))
	distance = lerpf(distance, target_distance, clampf(delta * 8.0, 0.0, 1.0))
	_apply()


func handle_input(event: InputEvent) -> bool:
	## Returns true if the camera consumed the event.
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			target_distance = maxf(7.0, target_distance * 0.88)
			return true
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			target_distance = minf(150.0, target_distance * 1.14)
			return true
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			dragging_mid = event.pressed
			return true
		if event.button_index == MOUSE_BUTTON_RIGHT:
			# right-drag orbits and tilts; a right-click without dragging still gives orders
			if event.pressed:
				dragging_rot = true
				rot_drag_moved = 0.0
				return true
			dragging_rot = false
			return rot_drag_moved > 6.0
	if event is InputEventMouseMotion and dragging_rot:
		rot_drag_moved += event.relative.length()
		if rot_drag_moved > 6.0:
			yaw -= event.relative.x * 0.008
			tilt = clampf(tilt - event.relative.y * 0.005, -0.9, 0.7)
		return true
	if event is InputEventMouseMotion and dragging_mid:
		if event.shift_pressed:
			yaw -= event.relative.x * 0.008
			tilt = clampf(tilt - event.relative.y * 0.005, -0.9, 0.7)
		else:
			follow = null
			var k := distance * 0.0022
			position += Vector3(-event.relative.x * k, 0, -event.relative.y * k).rotated(Vector3.UP, yaw)
		return true
	return false
