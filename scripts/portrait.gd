extends RefCounted
## Head-and-shoulders portraits of settlers, rendered from their real 3D model in a small
## off-screen viewport. The viewport must stay in the tree for its texture to stay valid.

const Settler := preload("res://scripts/settler.gd")


static func make(parent: Node, data: Dictionary, px := 128) -> ViewportTexture:
	var vp := SubViewport.new()
	vp.size = Vector2i(px, px)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	parent.add_child(vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.95, 0.9, 0.85)
	e.ambient_light_energy = 0.4
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.6, 0.5, 0)
	sun.light_energy = 0.85
	vp.add_child(sun)
	var s := Settler.new()
	s.setup(null, data)
	s.set_process(false)
	vp.add_child(s)
	s.rotation.y = 0.35
	var h: float = data["height"]
	var cam := Camera3D.new()
	cam.fov = 28.0
	cam.position = Vector3(0.15, 1.6 * h, 1.75)
	vp.add_child(cam)
	cam.look_at(Vector3(0, 1.47 * h, 0))
	cam.current = true
	return vp.get_texture()
