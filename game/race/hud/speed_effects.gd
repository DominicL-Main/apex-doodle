class_name SpeedEffects
extends CanvasLayer
## Single full-screen pass (shaders/speed_effects.gdshader) for radial blur, edge speed
## lines, vignette tightening and chromatic aberration, driven by config/speed_feel.json.

var rect: ColorRect
var mat: ShaderMaterial
var cfg: Dictionary = {}
var level: float = 1.0
var reduce_motion: bool = false
var _blur: float = 0.0
var _lines: float = 0.0
var _vig: float = 0.0
var _chroma: float = 0.0


func _ready() -> void:
	layer = 5
	rect = ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat = ShaderMaterial.new()
	mat.shader = load("res://shaders/speed_effects.gdshader")
	rect.material = mat
	add_child(rect)
	mat.set_shader_parameter("radial_blur", 0.0)
	mat.set_shader_parameter("speed_lines", 0.0)
	mat.set_shader_parameter("vignette", 0.0)
	mat.set_shader_parameter("chroma", 0.0)


func configure(speed_feel_cfg: Dictionary, p_level: float, p_reduce_motion: bool) -> void:
	cfg = speed_feel_cfg
	level = p_level
	reduce_motion = p_reduce_motion
	if mat != null:
		var sl: Dictionary = cfg.get("speed_lines", {})
		var vg: Dictionary = cfg.get("vignette", {})
		mat.set_shader_parameter("line_count", float(sl.get("count", 42.0)))
		mat.set_shader_parameter("line_speed", float(sl.get("speed", 1.8)))
		mat.set_shader_parameter("vignette_inner", float(vg.get("inner_radius", 0.42)))
		mat.set_shader_parameter("vignette_outer", float(vg.get("outer_radius", 0.98)))


static func _ramp(speed_kmh: float, start_k: float, full_k: float) -> float:
	return clampf((speed_kmh - start_k) / maxf(full_k - start_k, 1.0), 0.0, 1.0)


func update_speed(speed_kmh: float, dt: float) -> void:
	if mat == null or cfg.is_empty():
		return
	var sl: Dictionary = cfg.get("speed_lines", {})
	var vg: Dictionary = cfg.get("vignette", {})
	var rb: Dictionary = cfg.get("radial_blur", {})
	var ca: Dictionary = cfg.get("chromatic_aberration", {})
	var lines_t: float = _ramp(speed_kmh, float(sl.get("start_kmh", 200.0)), float(sl.get("full_kmh", 300.0)))
	var vig_t: float = _ramp(speed_kmh, float(vg.get("start_kmh", 180.0)), float(vg.get("full_kmh", 330.0)))
	var blur_t: float = _ramp(speed_kmh, float(rb.get("start_kmh", 220.0)), float(rb.get("full_kmh", 320.0)))
	var ca_t: float = _ramp(speed_kmh, float(ca.get("start_kmh", 250.0)), float(ca.get("full_kmh", 330.0)))
	var lag: float = clampf(dt * 6.0, 0.0, 1.0)
	_blur = lerpf(_blur, blur_t, lag)
	_lines = lerpf(_lines, lines_t, lag)
	_vig = lerpf(_vig, vig_t, lag)
	_chroma = lerpf(_chroma, ca_t, lag)
	var strength: float = level
	mat.set_shader_parameter("radial_blur", _blur * float(rb.get("max_strength", 0.055)) * strength * 4.0 if not reduce_motion else 0.0)
	mat.set_shader_parameter("speed_lines", _lines * float(sl.get("max_strength", 0.75)) * strength)
	mat.set_shader_parameter("vignette", _vig * float(vg.get("max_strength", 0.55)) * minf(strength, 1.0) if level > 0.0 else 0.0)
	mat.set_shader_parameter("chroma", _chroma * float(ca.get("max_strength", 0.006)) * strength * 2.2 if not reduce_motion else 0.0)
	if rect != null and rect.size.y > 1.0:
		mat.set_shader_parameter("aspect", rect.size.x / rect.size.y)
