extends SceneTree

const Catalog = preload("res://rules/catalog.gd")
const Journey = preload("res://rules/run/journey.gd")
const Pilot = preload("res://tools/pilot.gd")
var defs := Catalog.new()

func _initialize() -> void:
	if not defs.load_content():
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var count := int(args[0]) if args.size() > 0 else 1
	var base := int(args[1]) if args.size() > 1 else 42
	var recovery := args[2] if args.size() > 2 else "B"
	var modes: Array = [args[3]] if args.size() > 3 else ["route","waves"]
	var path := "user://sim-%d-%d-%s-%s.jsonl" % [base,count,recovery,"-".join(modes)]
	var file := FileAccess.open(path,FileAccess.WRITE)
	if not file or count < 1 or recovery not in ["A","B"] or modes[0] not in ["route","waves","short"]:
		quit(1)
		return
	print("REPORT ", ProjectSettings.globalize_path(path))
	for mode in modes:
		for build in Pilot.ROUTES:
			var wins := 0
			for i in count:
				var run := Journey.new(defs,mode,base+i,recovery)
				var bot := Pilot.new(build)
				var budget: int = (run.duration()+5)*run.MODES[mode].rounds
				while run.phase != "end" and budget > 0:
					bot.play(run)
					budget -= 1
				if run.phase != "end":
					push_error("Simulation stuck: %s/%s/%d" % [mode,build,base+i])
					quit(1)
					return
				var row := report(run,build)
				file.store_line(JSON.stringify(row))
				file.flush()
				wins += int(run.result == "survived")
				print(mode," ",build," ",base+i," ",run.result," r",run.round_no," hp=",run.fight.hero.hp," kills=",run.fight.kills," boss=",run.boss_hp," rank=",run.fight.aperture.stage)
			print("SURVIVED ",mode," ",build," ",wins,"/",count)
	file.close()
	quit(0)

func report(run, build: String) -> Dictionary:
	var f = run.fight
	var route := []
	for node in run.records:
		route.append(node.id)
	if run.result != "survived":
		route.append(run.node().id)
	return {"build_version":run.BUILD,"rules":run.RULES_VERSION,"content":defs.revision,"policy":"pilot-v2","mode":run.mode,
		"build":build,"difficulty":"standard","seed":run.run_seed,"regen":f.regen,"result":run.result,"round":run.round_no,
		"seconds":f.clock/60.0,"hp":f.hero.hp,"kills":f.kills,"cause":f.last_hurt.get("source","") if f.hero.hp == 0 else "",
		"boss_seconds":(run.boss_kill-run.boss_tick)/60.0 if run.boss_kill >= 0 else null,
		"boss_hp":run.boss_hp if run.boss_tick >= 0 else null,"low_seconds":f.stats.low/60.0,
		"dry_seconds":f.stats.dry/60.0,"idle_seconds":f.stats.idle/60.0,"damage":f.stats,"rank_seconds":run.rank_tick/60.0 if run.rank_tick >= 0 else null,
		"rank_stage":f.aperture.stage,"strength":f.strength,"stones":f.stones,"supplies":run.supplies.snapshot(),"completed":run.records.size(),"absorbed":f.stats.absorbed,"forge":run.forge.history,"route":route}
