extends SceneTree
## Prints geometry stats for every track in res://tracks/.
## Run: godot --headless --path . -s tools/inspect_tracks.gd

func _init() -> void:
	var dir := DirAccess.open("res://tracks")
	if dir == null:
		print("No tracks folder")
		quit(1)
		return
	var files: Array[String] = []
	for f in dir.get_files():
		if f.ends_with(".json"):
			files.append(f)
	files.sort()
	for f in files:
		var path := "res://tracks/" + f
		var txt := FileAccess.get_file_as_string(path)
		var data: Dictionary = JSON.parse_string(txt)
		var tm := TrackModel.new(data)
		print("=== %s (%s) ===" % [tm.name, tm.id])
		print("  length=%.1f m  count=%d  ds=%.3f  min_radius=%.1f m  max_curv=%.4f" % [tm.length, tm.count, tm.ds, tm.min_corner_radius, tm.max_abs_curvature])
		# Check self proximity between samples far apart along the lap.
		var min_gap := 1e9
		var min_pair := ""
		for i in range(0, tm.count, 2):
			for j in range(i + 1, tm.count, 2):
				var di := absi(i - j)
				var lap_gap := mini(di, tm.count - di) * tm.ds
				if lap_gap < 70.0:
					continue
				var d: float = Vector2(tm.pos[i].x - tm.pos[j].x, tm.pos[i].z - tm.pos[j].z).length()
				if d < min_gap:
					min_gap = d
					min_pair = "s=%.0f & s=%.0f" % [i * tm.ds, j * tm.ds]
		print("  closest non-adjacent sections: %.1f m (%s)" % [min_gap, min_pair])
		# Curvature extremes (radius < 120m).
		var low_r: Array = []
		var in_low := false
		var start_s := 0.0
		var worst := 1e9
		for i in tm.count:
			var k := absf(tm.curvature[i])
			var r := 1.0 / k if k > 1e-6 else 1e9
			if r < 120.0:
				if not in_low:
					in_low = true
					start_s = i * tm.ds
					worst = r
				worst = minf(worst, r)
			elif in_low:
				in_low = false
				low_r.append([start_s / tm.length, i * tm.ds / tm.length, worst])
		if in_low:
			low_r.append([start_s / tm.length, 1.0, worst])
		for seg in low_r:
			print("  corner t=%.3f..%.3f (s=%.0f..%.0f) min_radius=%.1f m" % [seg[0], seg[1], seg[0] * tm.length, seg[1] * tm.length, seg[2]])
		print("  pit: entry_s=%.1f (t=%.3f) box_s=%.1f (t=%.3f) exit_s=%.1f (t=%.3f) span=%.1f ramp=%.1f limit=%.1f m/s" % [tm.pit.entry_s, tm.pit.entry_s / tm.length, tm.pit.box_s, tm.pit.box_s / tm.length, tm.pit.exit_s, tm.pit.exit_s / tm.length, tm.pit.span_len, tm.pit.ramp_m, tm.pit.limit_mps])
		# Sample key positions near pit and DRS.
		for q in [0.0, 0.25, 0.5, 0.75, 0.93, 0.98, 0.02, 0.1]:
			var p := tm.pos_at(q * tm.length)
			print("    t=%.2f pos=(%.0f, %.1f, %.0f) hw=%.1f bank=%.1f deg" % [q, p.x, p.y, p.z, tm.half_width_at(q * tm.length), rad_to_deg(tm.bank_at(q * tm.length))])
	quit(0)
