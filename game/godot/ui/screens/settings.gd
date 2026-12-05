extends Screen
## Graphics settings (stored in user://graphics.cfg, independent of the game save).


func setup(_p: Dictionary) -> void:
	var pg: Array = UI.page()
	add_child(pg[0])
	var v: VBoxContainer = pg[1]
	v.add_child(topbar("Graphics settings"))
	v.add_child(UI.muted(Graphics.describe(), 13, false))
	var pv: Array = UI.vpanel(8)
	v.add_child(pv[0])
	var box: VBoxContainer = pv[1]
	var row: HBoxContainer = UI.hbox(10)
	row.add_child(UI.label("Battle view", 15))
	row.add_child(UI.option([["3d", "HD-2D diorama (3D)"], ["2d", "Classic 2D"]], "3d" if Graphics.view_3d else "2d",
		func(val: Variant) -> void: Graphics.set_option("view_3d", String(val) == "3d")))
	box.add_child(row)
	var q: HBoxContainer = UI.hbox(10)
	q.add_child(UI.label("Quality", 15))
	q.add_child(UI.option([["low", "Low"], ["medium", "Medium"], ["high", "High"]], Graphics.quality,
		func(val: Variant) -> void: Graphics.set_option("quality", String(val))))
	box.add_child(q)
	for opt: Array in [["dof", "Tilt-shift depth of field"], ["bloom", "Bloom / glow"], ["shadows", "Soft shadows"], ["ssao", "Ambient occlusion (SSAO/SSIL)"],
			["fog", "Volumetric fog / light shafts"], ["grain", "Color grade, vignette and film grain"], ["orbit", "Allow camera orbit (Q/E, right-drag)"]]:
		var key: String = opt[0]
		var cb: CheckBox = UI.checkbox(opt[1], bool(Graphics.get(key)), func(on: bool) -> void: Graphics.set_option(key, on))
		box.add_child(cb)
	box.add_child(UI.muted("Low: no SSAO / volumetric fog / real DOF (screen tilt-shift instead), 1k shadows, fewer particles. Medium: SSAO + DOF, 2k shadows. High: SSIL + volumetric fog, 4k shadows. "
		+ "Effects your renderer can't do are switched off automatically.", 12))
	box.add_child(UI.muted("Battle camera: mouse wheel zoom - middle/right drag pan - right drag sideways orbits - arrow keys (or A / W) pan - Q/E orbit - V toggles 2D/3D - Tab wide view.", 12))
