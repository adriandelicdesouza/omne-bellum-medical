extends SceneTree
## Many men, one after another, down and left alone for ninety seconds: who gets up, after how many tries, by which way.
##   godot --headless --fixed-fps 120 --path . -s tools/trials.gd -- <case> <men> <first seed>

const TICK: float = 1.0 / 120.0
const CASES: Dictionary = { ## [part hit, share of his blood left, thrown onto his face]
	"arm": ["forearm_r", 0.95, false], "leg": ["thigh_l", 0.92, false], "face": ["upper_arm_l", 0.92, true], "belly": ["lower_torso", 0.90, false],
	"pale": ["forearm_r", 0.74, false], "faint": ["forearm_r", 0.70, false], "blow": ["", 1.0, false],
}

func _initialize() -> void:
	_go.call_deferred()

func _go() -> void:
	var args := OS.get_cmdline_user_args()
	var spec: Array = CASES[args[0]]
	var up := 0
	var stayed := 0
	var tries := 0
	var given_up := 0
	var first_try := 0
	var fell := 0
	var after := 0.0
	var climb := 0.0
	var ways := {}
	var never := 0
	var past := 0
	var looked := 0
	var worst := 0.0
	var quick := 0.0
	var strengths := 0.0
	var by_hands := 0
	var most := 0.0
	var kicked := 0.0
	var spread: Array = [] # [feet apart sideways, thigh out to the side, way, feet apart at the end] of each who got up
	var many := int(args[1])
	for n in many:
		var man := Rifleman.new()
		man.stance = 1.0
		var c := MedCasualty.new(int(args[2]) + n)
		var v := MedVitals.new()
		var view := CasualtyView.new()
		root.add_child(view)
		view.seed_value = int(args[2]) + n
		view.setup_man(man, c, v)
		view.live(0.001)
		if spec[0] == "":
			c.add_blunt("head", 40.0)
		else:
			c.add_path([{"part": spec[0], "deposit_j": 150.0, "depth": 0.1, "bone": false, "cut": false, "organs": [], "exit": true}])
			c.blood = spec[1]
			for i in 600:
				c.body.step(0.1, 1.0, 0.0, 0.0)
			v.step(c, 10.0)
		view._fall()
		if spec[2]:
			(view.phys.body["chest"] as RigidBody3D).apply_central_impulse(man.ahead() * 80.0)
		var was_up := false
		var up_for := 0.0
		var began := 0.0
		var strongest := 0.0
		var leaned := 0.0
		var share := 0.0
		var kick := 0.0
		var side := 0.0
		var out_by := 0.0
		var widest := ""
		var gone := ""
		var stance := 0.0
		for i in int(90.0 / TICK):
			await physics_frame
			if spec[0] != "":
				c.blood = spec[1]
				c.shock = minf(c.shock, 0.6)
			c.step(TICK)
			v.step(c, TICK)
			view.live(TICK)
			if view.will.trying and began == 0.0:
				began = i * TICK
			if view.on_feet and not was_up:
				if up_for == 0.0:
					up += 1
					after += i * TICK
					climb += i * TICK - began
					gone = view.will.way
					ways[view.will.way] = int(ways.get(view.will.way, 0)) + 1
					if view.will.failures == 0 and view.will.tries == 1:
						first_try += 1
			if was_up and not view.on_feet:
				fell += 1
			was_up = view.on_feet
			up_for = up_for + TICK if was_up else minf(up_for, 0.001)
			if began > 0.0:
				strongest = maxf(strongest, view.strength())
				if i % 4 == 0:
					if up_for == 0.0 and view.phys != null:
						var on: float = view.phys.on_hands()
						leaned += 4.0 * TICK if on > 0.15 else 0.0
						share = maxf(share, on)
						var hips: Transform3D = view.phys.at("hips")
						if view.will.trying and hips.origin.y - view.phys.floor_y > 0.28: # as he rises: how far his legs go out to the sides
							var right := Vector3(hips.basis.x.x, 0.0, hips.basis.x.z).normalized()
							var apart := absf((view.phys.at("foot_l").origin - view.phys.at("foot_r").origin).dot(right))
							if apart > side:
								side = apart
								widest = "%s, hips at %.2f m, trunk up %.1f, effort %.1f" % [view.will.goal, hips.origin.y - view.phys.floor_y, view.phys.at("chest").basis.y.y, view.will.effort]
							for leg in ["thigh_l", "thigh_r"]:
								out_by = maxf(out_by, rad_to_deg(asin(clampf(absf((Basis(view.phys.turn_of(leg)) * Vector3.DOWN).x), 0.0, 1.0))))
						if view.phys.at("hips").origin.y < 0.45:
							kick = maxf(kick, maxf(view.phys.at("foot_l").origin.y, view.phys.at("foot_r").origin.y))
					var p: float = view.phys.past_limits()[0]
					looked += 1
					past += int(p > 10.0)
					worst = maxf(worst, p)
					quick = maxf(quick, view.phys.speed())
			if up_for > 10.0:
				var feet: Vector3 = view.phys.at("foot_l").origin - view.phys.at("foot_r").origin
				stance = Vector2(feet.x, feet.z).length()
				stayed += 1
				break
		strengths += strongest / many
		if up_for > 0.0:
			spread.append([side, out_by, gone, stance, widest])
			by_hands += int(leaned >= 0.5)
			most += share
			kicked += kick
		tries += view.will.tries
		given_up += view.will.failures
		never += int(view.will.tries == 0)
		view.free()
	print("%s: %d men, strength %.2f: %d got up (%d at the first try), %d stayed up ten seconds, %d falls once up; %d tries, %d given up, %d never tried; up after %.0f s, %.1f s from first stirring; ways %s; past a joint by 10 degrees %.2f%% of the time, %.0f at worst; fastest part %.1f m/s" % [
		args[0], many, strengths, up, first_try, stayed, fell, tries, given_up, never, after / maxi(1, up), climb / maxi(1, up), ways, 100.0 * past / maxi(1, looked), worst, quick])
	print("  hands %s: %d of %d who got up leaned on them for half a second or more, at most %.0f%% of his weight on average; feet up to %.2f m" % [args[0], by_hands, up, 100.0 * most / maxi(1, up), kicked / maxi(1, up)])
	for s in spread:
		print("  legs %s: feet %.2f m apart sideways at most while rising, thigh out %.0f degrees, feet %.2f m apart at the end, %s\n    widest when after %s" % [args[0], s[0], s[1], s[3], s[2], s[4]])
	quit()
