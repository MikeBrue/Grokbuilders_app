class_name EnvironmentPreset
extends Resource
## One biome's look for the 3D battlefield: terrain palette, props, sky/fog, sun and color grade.
## Presets live in res://art/environments/*.tres and are picked per map template.

@export var biome_name: String = "Verdant Highlands"
@export_group("Terrain")
@export var ground_top: Color = Color("#5d8a3a")
@export var ground_top_alt: Color = Color("#6f9d45")
@export var ground_side: Color = Color("#6b5240")
@export var ground_side_dark: Color = Color("#3e2f26")
@export var trench_floor: Color = Color("#4a3a2c")
@export var path_flow: Color = Color("#ffb74d")
@export var path_flow_strength: float = 0.35
@export var creep_color: Color = Color("#7b3fa0")
@export var height_variation: float = 1.0
@export_group("Props")
## any of: rock, bush, tree, pine, crystal, pipe, tank, vent, ice, bones, mushroom
@export var props: PackedStringArray = PackedStringArray(["rock", "bush", "tree"])
@export var prop_density: float = 1.0
@export var prop_color_a: Color = Color("#7f8a8f")
@export var prop_color_b: Color = Color("#3f7a35")
@export var prop_emission: Color = Color(0, 0, 0)
@export_group("Sky / light")
@export var sky_top: Color = Color("#6fa8dc")
@export var sky_horizon: Color = Color("#d9e8f0")
@export var ambient_color: Color = Color("#9fb4c8")
@export var ambient_energy: float = 0.55
@export var sun_color: Color = Color("#fff1d6")
@export var sun_energy: float = 1.25
@export var sun_pitch_deg: float = -48.0
@export var sun_yaw_deg: float = -35.0
@export var fog_color: Color = Color("#c9d8e6")
@export var fog_density: float = 0.012
@export var volumetric_density: float = 0.012
@export_group("Grade")
@export var grade_lift: Color = Color(0.02, 0.02, 0.05)
@export var grade_gain: Color = Color(1.05, 1.0, 0.94)
@export var saturation: float = 1.12
@export var contrast: float = 1.06
@export var vignette: float = 0.42
@export var glow_intensity: float = 0.9
@export var glow_bloom: float = 0.08

const BY_TEMPLATE: Array[String] = ["res://art/environments/verdant.tres", "res://art/environments/crystal.tres",
	"res://art/environments/foundry.tres", "res://art/environments/tundra.tres"]


static func for_template(template: int) -> EnvironmentPreset:
	var p: String = BY_TEMPLATE[posmod(template, BY_TEMPLATE.size())]
	var r: Resource = load(p)
	return r as EnvironmentPreset if r is EnvironmentPreset else EnvironmentPreset.new()
