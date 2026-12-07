extends Node
## Top-level flow: parchment landing map, then the 3D colony.

const MapScreen := preload("res://scripts/map_screen.gd")
const World := preload("res://scripts/world.gd")

var current: Node


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var seed_value := -1
	for a in args:
		if a.begins_with("--seed="):
			seed_value = int(a.substr(7))
	Game.new_world(seed_value)
	if "--autoplay" in args or "--quickstart" in args:
		# skip the map: pick the first site and a balanced crew
		Game.site = Game.sites[0]
		for a in args:
			if a.begins_with("--site="):
				Game.site = Game.sites[int(a.substr(7))]
		Game.chosen = []
		for i in Game.auto_crew():
			Game.chosen.append(Game.roster[i])
		start_world()
	else:
		show_map()
	for a in args:
		if a.begins_with("--mapshot="):
			for i in 20:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(a.substr(10))
			get_tree().quit()


func show_map() -> void:
	_swap(MapScreen.new())
	current.landed.connect(start_world)


func start_world() -> void:
	_swap(World.new())


func _swap(n: Node) -> void:
	if current:
		current.queue_free()
	current = n
	add_child(n)
