class_name DebugPanel
extends PanelContainer
## Live physiology & cardiac debug inspector with quick scenario triggers for testing.

signal action_taken(message: String)

var casualty: MedCasualty
var vitals: MedVitals
var view: CasualtyView
var step_fn: Callable

var _readout := Label.new()
var _fx_buttons: Dictionary = {}

func _ready() -> void:
	custom_minimum_size = Vector2(330, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.05, 0.05, 0.90)
	style.border_color = Color(0.35, 0.37, 0.30)
	style.set_border_width_all(2)
	style.set_content_margin_all(8)
	add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)

	var title := Label.new()
	title.text = "DEBUG INSPECTOR (F3)"
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", Color(0.95, 0.85, 0.35))
	box.add_child(title)

	_readout.add_theme_font_size_override("font_size", 11)
	_readout.add_theme_color_override("font_color", Color(0.88, 0.92, 0.90))
	box.add_child(_readout)

	var fx_row := HBoxContainer.new()
	fx_row.add_theme_constant_override("separation", 4)
	box.add_child(fx_row)
	var fx_defs := [
		["breath_fx", "Breath FX", true],
		["debug_wheezing", "Wheezing", false],
		["debug_choking", "Choking", false],
	]
	for item in fx_defs:
		var key: String = item[0]
		var label_txt: String = item[1]
		var initial: bool = item[2]
		var tb := Button.new()
		tb.text = label_txt
		tb.toggle_mode = true
		tb.button_pressed = initial
		tb.focus_mode = Control.FOCUS_NONE
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.add_theme_font_size_override("font_size", 11)
		tb.toggled.connect(func(on: bool) -> void:
			if view != null:
				view.set(key, on)
				action_taken.emit("Debug: %s %s." % [label_txt, "ON" if on else "OFF"])
			refresh())
		_fx_buttons[key] = tb
		fx_row.add_child(tb)
	var eu_btn := Button.new()
	eu_btn.text = "Euphoria"
	eu_btn.toggle_mode = true
	eu_btn.button_pressed = true
	eu_btn.focus_mode = Control.FOCUS_NONE
	eu_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	eu_btn.add_theme_font_size_override("font_size", 11)
	eu_btn.toggled.connect(func(on: bool) -> void:
		if view != null and view.euphoria != null:
			view.euphoria.enabled = on
			action_taken.emit("Debug: Euphoria %s." % ("ON" if on else "OFF"))
		refresh())
	fx_row.add_child(eu_btn)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	box.add_child(grid)

	var buttons := [
		["Bleed -0.5L", func() -> void:
			casualty.body.bleed(0.5, "artery")
			action_taken.emit("Debug: bled 0.5 L arterial.")],
		["Infuse +0.5L", func() -> void:
			casualty.body.infuse(0.5)
			action_taken.emit("Debug: infused 0.5 L plasma.")],
		["+Tamponade", func() -> void:
			casualty.body.tamponade = minf(1.0, casualty.body.tamponade + 0.35)
			action_taken.emit("Debug: tamponade %.0f%%." % (casualty.body.tamponade * 100.0))],
		["+Tension", func() -> void:
			casualty.body.tension = minf(1.0, casualty.body.tension + 0.35)
			action_taken.emit("Debug: tension %.0f%%." % (casualty.body.tension * 100.0))],
		["+Heart dmg", func() -> void:
			casualty.body.heart_damage = minf(1.0, casualty.body.heart_damage + 0.35)
			action_taken.emit("Debug: heart damage %.0f%%." % (casualty.body.heart_damage * 100.0))],
		["Hypoxia 55%", func() -> void:
			casualty.body.saturation = 0.55
			casualty.breath = minf(casualty.breath, 0.45)
			action_taken.emit("Debug: set SpO2 55% (hypoxia).")],
		["Arrest (VF)", func() -> void:
			if not casualty.dead:
				casualty.body.arrested = true
				casualty.body.rhythm = MedPhysiology.Rhythm.VF
				casualty.body.heart = 0.0
				casualty.body.output = 0.0
				action_taken.emit("Debug: triggered VF arrest.")],
		["Spine (para)", func() -> void:
			casualty.plegia = "para"
			action_taken.emit("Debug: triggered paraplegia.")],
		["Whole Blood", func() -> void:
			casualty.body.infuse_whole_blood(0.5)
			action_taken.emit("Debug: infused 0.5 L whole blood.")],
		["Defib Shock", func() -> void:
			action_taken.emit("Debug: " + casualty.body.defib())],
		["NPA Airway", func() -> void:
			casualty.npa = not casualty.npa
			action_taken.emit("Debug: NPA airway %s." % ("placed" if casualty.npa else "removed"))],
		["O2 100%", func() -> void:
			casualty.body.fio2 = 1.0 if casualty.body.fio2 < 0.5 else 0.21
			action_taken.emit("Debug: FiO2 %.0f%%." % (casualty.body.fio2 * 100.0))],
		["+TBI / ICP", func() -> void:
			casualty.icp_bleed = 0.012
			casualty.body.icp = minf(1.0, casualty.body.icp + 0.55)
			action_taken.emit("Debug: ICP %.0f%% (Cushing)." % (casualty.body.icp * 100.0))],
		["Sternal Rub", func() -> void:
			action_taken.emit(casualty.check_avpu(vitals))],
		["Epinephrine", func() -> void:
			action_taken.emit("Debug: " + casualty.give_drug("epinephrine"))],
		["TXA", func() -> void:
			action_taken.emit("Debug: " + casualty.give_drug("txa"))],
		["Ketamine", func() -> void:
			action_taken.emit("Debug: " + casualty.give_drug("ketamine"))],
		["Fentanyl", func() -> void:
			action_taken.emit("Debug: " + casualty.give_drug("fentanyl"))],
		["Naloxone", func() -> void:
			action_taken.emit("Debug: " + casualty.give_drug("naloxone"))],
		["Amiodarone", func() -> void:
			action_taken.emit("Debug: " + casualty.give_drug("amiodarone"))],
		["Atropine", func() -> void:
			action_taken.emit("Debug: " + casualty.give_drug("atropine"))],
		["Clear pain", func() -> void:
			casualty.shock = 0.0
			casualty.pain = 0.0
			action_taken.emit("Debug: cleared shock and pain.")],
		["Suppress", func() -> void:
			casualty.suppress(1.0)
			action_taken.emit("Debug: suppressed (adrenaline %.0f%%)." % (casualty.adrenaline * 100.0))],
		["Step +10s", func() -> void:
			if step_fn.is_valid():
				step_fn.call(10.0)
			else:
				for i in range(100):
					casualty.step(0.1)
					if vitals != null:
						vitals.step(casualty, 0.1)
			action_taken.emit("Debug: stepped +10 s.")],
		["Reset state", func() -> void:
			casualty.clear()
			if vitals != null:
				vitals.reset()
			if view != null:
				view.debug_choking = false
				view.debug_wheezing = false
			action_taken.emit("Debug: reset casualty.")],
	]
	for item in buttons:
		var b := Button.new()
		b.text = item[0]
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 11)
		b.pressed.connect(func() -> void:
			if casualty != null:
				item[1].call()
				refresh())
		grid.add_child(b)

func refresh() -> void:
	if casualty == null:
		return
	var b := casualty.body
	var r_name: String = PatientMonitor.RHYTHM_NAMES[clampi(b.rhythm, 0, PatientMonitor.RHYTHM_NAMES.size() - 1)]
	var cond_names := ["FIT", "HURT", "DOWN", "DEAD"]
	var cond: String = cond_names[clampi(casualty.condition(), 0, 3)]
	var mind_names := ["ALERT", "CONFUSED", "PAIN", "UNRESP", "DEAD"]
	var mind_s: String = mind_names[clampi(MedVitals.mind_of(casualty), 0, 4)]
	var arrest_str := "YES (CPR %.1fs)" % b.cpr_time if b.arrested else "No"
	var eff_lung := clampf(0.5 * (b.lung_l * (1.0 - b.tension_l * 0.75) + b.lung_r * (1.0 - b.tension_r * 0.75)) * casualty.breath, 0.0, 1.0)
	var load_sup := MedVitals.load_support(casualty)
	var plegia_s := casualty.plegia if casualty.plegia != "" else "none"
	if view != null:
		for key in _fx_buttons:
			(_fx_buttons[key] as Button).set_pressed_no_signal(bool(view.get(key)))
	var fx_s := "B:%s W:%s C:%s" % [
		"ON" if (view == null or view.breath_fx) else "off",
		"ON" if (view != null and view.is_wheezing()) else "off",
		"ON" if (view != null and view.is_choking()) else "off",
	]
	_readout.text = "\n".join([
		"Cond: %s  Mind: %s  Arrest: %s" % [cond, mind_s, arrest_str],
		"LoadSup: %.0f%%  Plegia: %s  FX: %s" % [load_sup * 100.0, plegia_s, fx_s],
		"Art: %.2fL  Ven: %.2fL  Mic: %.2fL" % [b.arterial, b.venous, b.micro],
		"Vol: %.2f/%.2fL  Red: %.2fL  Hb: %.1f" % [b.volume, b.full, b.red, b.haemoglobin()],
		"Rhythm: %s  HR: %d  SV: %.0fmL  CO: %.2fL/m" % [r_name, roundi(b.heart), b.stroke, b.output],
		"MAP: %.0f (%d/%d)  Drive: %.0f%%  ICP: %.0f%%" % [b.mean, roundi(b.systolic), roundi(b.diastolic), b.drive * 100.0, b.icp * 100.0],
		"HeartDmg: %.0f%%  Tamp: %.0f%%  Tens(L/R): %.0f/%.0f%%" % [b.heart_damage * 100.0, b.tamponade * 100.0, b.tension_l * 100.0, b.tension_r * 100.0],
		"RR: %.0f  SpO2: %.0f%%  FiO2: %.0f%%  EffLung: %.0f%%" % [b.breaths, b.saturation * 100.0, b.fio2 * 100.0, eff_lung * 100.0],
		"pH: %.2f  PaCO2: %.0f  Lac: %.1f  Temp: %.1fC" % [b.ph, b.paco2, b.lactate, b.temp_c],
		"Brain: %.2f  Injury: %.0f%%  Coag: %.2fx  NPA: %s" % [b.brain, b.injury * 100.0, casualty.coag_factor(), "YES" if casualty.npa else "no"],
		"Adren: %.0f%%  PercPain: %.2f  Supp: %.0f%%" % [casualty.adrenaline * 100.0, casualty.perceived_pain(), casualty.suppressed * 100.0],
		"Drugs: %s" % casualty.drugs.summary(),
		"Shock: %.2f  Pain: %.2f  Morph: %.2f  Breath: %.2f" % [casualty.shock, casualty.pain, casualty.morphine, casualty.breath],
	])
