extends SceneTree

var game
var failures := 0
func _initialize():
	call_deferred("run")
func check(ok: bool, detail: String):
	if not ok:
		failures += 1
		push_error(detail)
func mouse(p: Vector2, button: int):
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = p
		event.global_position = p
		event.button_index = button
		event.pressed = pressed
		root.push_input(event,true)
func key(code: int):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event,true)
func step(seconds: float):
	for i in int(round(seconds/0.05)):
		game.advance(0.05)
func plan():
	mouse(game.centers[5],MOUSE_BUTTON_LEFT)
	check(game.selected == [0,1],"Base sector selects both stationed squads")
	mouse(game.centers[7],MOUSE_BUTTON_RIGHT)
	check(game.squads[0].route==[6,7] and game.squads[1].route==[6,7],"Route visits shared edge neighbors")
	mouse(game.centers[10],MOUSE_BUTTON_LEFT)
	check(game.selected==[2],"Second starting sector selects only Cairn")
	mouse(game.centers[12],MOUSE_BUTTON_RIGHT)
	check(game.squads[2].route==[11,12] and game.squads[0].route==[6,7],"Independent orders preserved")
func run():
	root.size=Vector2i(1100,720)
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	await process_frame
	var original: Array = game.polygons.duplicate(true)
	check(game.paused and not game.visible(9) and not game.explored[9],"Enemy sector starts unseen")
	for seed_value in [742,743]:
		game.reset(seed_value)
		check(game.polygons.size()==20,"All sectors generated")
		for i in 20:
			check(game.sector_at(game.centers[i])==i,"Stable sector pick")
			for j in 20:
				var route: Array = game.path(i,j)
				var current: int = i
				for n in route:
					check(game.neighbors(current).has(n),"Route uses edge adjacency")
					current = n
				check(current==j,"Every sector reachable")
		if seed_value==743: check(game.polygons!=original,"New seed changes geometry")
		plan()
		step(1)
		check(game.elapsed==0,"Planning freezes time")
		key(KEY_SPACE)
		step(0.1)
		check(game.squads[0].sector==-1 and game.squads[0].to==6,"Travel leaves origin")
		mouse(game.centers[5],MOUSE_BUTTON_LEFT)
		check(game.selected.is_empty(),"Transit squads not reselected at origin")
		check(not game.visible(5) and game.explored[5],"Empty explored sector no longer has live detection")
		step(8.5)
		check(game.squads.any(func(s): return s.side==1 and s.hp<5),"Local engagement changes enemy HP")
		step(25)
		check(game.result=="LINE SECURED","Seed %s can hold both relays. Got %s" % [seed_value,game.result])
		key(KEY_R)
		check(game.map_seed==seed_value and game.paused and game.selected.is_empty() and game.result.is_empty() and game.elapsed==0,"Retry resets full state")
	key(KEY_SPACE)
	step(60)
	check(game.result in ["DEADLINE MISSED","COMMAND LOST"],"Idle run fails")
	key(KEY_N)
	check(game.map_seed==744 and game.paused and game.result.is_empty(),"New seed restarts")
	print("MERIDIAN TEST "+("PASSED" if failures==0 else "FAILED"))
	quit(1 if failures else 0)
