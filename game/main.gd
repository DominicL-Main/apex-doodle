extends Node
## Entry scene: owns the menu backdrop, the screen switcher and the race world.

const SCREENS: Dictionary = {
	"main_menu": "res://game/menus/main_menu.gd",
	"driver_create": "res://game/menus/driver_create.gd",
	"quick_setup": "res://game/menus/quick_setup.gd",
	"settings": "res://game/menus/settings.gd",
	"career_hub": "res://game/menus/career_hub.gd",
	"race_weekend": "res://game/menus/race_weekend.gd",
	"standings": "res://game/menus/standings.gd",
	"season_review": "res://game/menus/season_review.gd",
	"results": "res://game/menus/results.gd",
	"garage": "res://game/menus/garage.gd",
	"records": "res://game/menus/records.gd",
}
const RACE_SCENE: String = "res://game/race/race_scene.tscn"

var ui_layer: CanvasLayer
var screen_root: Control
var backdrop: MenuBackdrop
var world_root: Node3D
var current_screen: Control = null
var current_name: String = ""
var race_node: Node = null
var _fade: ColorRect
var _fade_tween: Tween = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	App.register_main(self)
	_build_layers()
	if App.audio == null:
		var audio_script: Script = load("res://game/audio/audio_manager.gd")
		var audio := Node.new()
		audio.set_script(audio_script)
		audio.name = "Audio"
		audio.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(audio)
		App.audio = audio
	App.audio.call("apply_settings", App.settings)
	show_screen("main_menu")


func _build_layers() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 20
	add_child(ui_layer)
	backdrop = MenuBackdrop.new()
	ui_layer.add_child(backdrop)
	screen_root = Control.new()
	screen_root.name = "ScreenRoot"
	screen_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(screen_root)
	world_root = Node3D.new()
	world_root.name = "World"
	add_child(world_root)
	# Screen fade overlay
	var fade_layer := CanvasLayer.new()
	fade_layer.layer = 60
	add_child(fade_layer)
	_fade = ColorRect.new()
	_fade.color = Color(0.03, 0.04, 0.12, 0.0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_layer.add_child(_fade)


func _fade_in() -> void:
	if _fade == null:
		return
	_fade.color.a = 0.85
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade, "color:a", 0.0, 0.22)


func _clear_current() -> void:
	if current_screen != null and is_instance_valid(current_screen):
		current_screen.queue_free()
	current_screen = null
	if race_node != null and is_instance_valid(race_node):
		race_node.queue_free()
	race_node = null


func show_screen(screen_name: String, params: Dictionary = {}) -> void:
	_clear_current()
	current_name = screen_name
	if screen_name == "race":
		ui_layer.visible = false
		if App.audio != null:
			App.audio.call("set_menu_mode", false)
		var race_scene: PackedScene = load(RACE_SCENE)
		race_node = race_scene.instantiate()
		world_root.add_child(race_node)
		race_node.call("configure", App.pending_race)
		_fade_in()
		return
	ui_layer.visible = true
	if App.audio != null:
		App.audio.call("set_menu_mode", true)
	if not SCREENS.has(screen_name):
		push_error("Main: unknown screen %s" % screen_name)
		return
	var script: Script = load(SCREENS[screen_name])
	var scr: Control = script.new()
	if scr.has_method("set_params"):
		scr.call("set_params", params)
	scr.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_root.add_child(scr)
	current_screen = scr
	_fade_in()
