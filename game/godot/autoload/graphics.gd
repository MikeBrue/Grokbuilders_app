extends Node
## Graphics settings (user://graphics.cfg, separate from the game save) + renderer capability checks.
## Read by the 3D battle view (scenes/battle) and the settings screen.

signal changed

const PATH := "user://graphics.cfg"
const QUALITIES: Array[String] = ["low", "medium", "high"]

var view_3d: bool = true      # 3D HD-2D battlefield (false = classic 2D view)
var quality: String = "high"
var dof: bool = true          # tilt-shift depth of field
var bloom: bool = true
var shadows: bool = true
var ssao: bool = true
var fog: bool = true          # volumetric fog / light shafts (Forward+ only)
var grain: bool = true        # film grain + vignette + grade post pass
var orbit: bool = true        # allow slight camera orbit (Q/E, right-drag)


func _ready() -> void:
	load_cfg()


func load_cfg() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) != OK:
		return
	view_3d = bool(c.get_value("graphics", "view_3d", view_3d))
	var q: String = String(c.get_value("graphics", "quality", quality))
	quality = q if QUALITIES.has(q) else "high"
	for k: String in ["dof", "bloom", "shadows", "ssao", "fog", "grain", "orbit"]:
		set(k, bool(c.get_value("graphics", k, get(k))))


func save_cfg() -> void:
	var c := ConfigFile.new()
	for k: String in ["view_3d", "quality", "dof", "bloom", "shadows", "ssao", "fog", "grain", "orbit"]:
		c.set_value("graphics", k, get(k))
	c.save(PATH)


func set_option(key: String, value: Variant) -> void:
	set(key, value)
	save_cfg()
	changed.emit()


## "forward_plus" | "mobile" | "gl_compatibility" (or "dummy" when headless)
func renderer() -> String:
	if DisplayServer.get_name() == "headless":
		return "dummy"
	return RenderingServer.get_current_rendering_method()


func is_compat() -> bool:
	return renderer() == "gl_compatibility"


## Which effects the running renderer can actually do. Unsupported ones are disabled, never broken.
func supports(feature: String) -> bool:
	var r: String = renderer()
	match feature:
		"ssao", "volumetric_fog", "ssr", "sdfgi":
			return r == "forward_plus"
		"dof":
			return r == "forward_plus" or r == "mobile"
		"decals":
			return r == "forward_plus" or r == "mobile"
		"glow", "shadows", "particles":
			return true
	return true


func effective(feature: String) -> bool:
	var q: int = QUALITIES.find(quality)
	match feature:
		"dof":
			return dof and supports("dof") and q >= 1
		"dof_fallback":  # cheap screen-space tilt-shift in the post shader when real DOF is unavailable/off-quality
			return dof and not effective("dof")
		"bloom":
			return bloom
		"shadows":
			return shadows
		"ssao":
			return ssao and supports("ssao") and q >= 1
		"fog":
			return fog and supports("volumetric_fog") and q >= 2
		"grain":
			return grain
	return true


func describe() -> String:
	var r: String = renderer()
	var label: String = {"forward_plus": "Forward+ (Vulkan/D3D12/Metal)", "mobile": "Mobile", "gl_compatibility": "Compatibility (OpenGL 3)", "dummy": "headless (no rendering)"}.get(r, r)
	var off: PackedStringArray = []
	for f: String in ["ssao", "volumetric_fog", "dof", "decals"]:
		if not supports(f):
			off.append(f)
	return "Renderer: %s%s" % [label, ("  -  unavailable here: " + ", ".join(off)) if not off.is_empty() else ""]
