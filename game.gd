extends Node2D
## A sector is the atomic unit of movement, detection and engagement.
const COLS := 5
const ROWS := 4
const BASE := 5
const RELAYS := [7, 12]
const LIMIT := 52.0
const HOLD := 6.0
const INK := Color("#10191e")
const PAPER := Color("#e8efe1")
const BLUE := Color("#85d6d0")
const RED := Color("#f29980")
const GOLD := Color("#f6d37b")
const PAUSE_BUTTON := Rect2(40, 662, 245, 38)
const RESET_BUTTON := Rect2(300, 662, 225, 38)
const SEED_BUTTON := Rect2(540, 662, 225, 38)
var polygons: Array[PackedVector2Array] = []
var centers: Array[Vector2] = []
var terrain: Array[String] = []
var explored: Array[bool] = []
var squads: Array[Dictionary] = []
var selected: Array[int] = []
var inspected := -1
var map_seed := 742
var elapsed := 0.0
var held := 0.0
var base_held := 0.0
var combat_timer := 0.0
var paused := true
var result := ""
var notice := "Select a west sector, then order a relay. Plan while paused."
var attack_phase := 0
var font := ThemeDB.fallback_font

func _ready():
	reset(map_seed)

func reset(value: int):
	map_seed = value
	var rng := RandomNumberGenerator.new()
	rng.seed = value
	var points: Array[Vector2] = []
	polygons.clear()
	centers.clear()
	terrain.clear()
	explored.clear()
	for y in ROWS+1:
		for x in COLS+1:
			var p := Vector2(45+x*202, 141+y*106)
			if x>0 and x<COLS and y>0 and y<ROWS:
				p += Vector2(rng.randf_range(-25,25),rng.randf_range(-17,17))
			points.append(p)
	for y in ROWS:
		for x in COLS:
			var i := y*(COLS+1)+x
			var poly := PackedVector2Array([points[i],points[i+1],points[i+COLS+2],points[i+COLS+1]])
			polygons.append(poly)
			centers.append((poly[0]+poly[1]+poly[2]+poly[3])/4.0)
			terrain.append(["PLAIN","SCRUB","RIDGE"][rng.randi_range(0,2)])
			explored.append(false)
	squads = [unit("Aster",0,BASE,7),unit("Birch",0,BASE,6),unit("Cairn",0,10,7),unit("Rook",1,9,5),unit("Vesper",1,14,5)]
	selected.clear()
	inspected = -1
	elapsed = 0
	held = 0
	base_held = 0
	combat_timer = 0
	attack_phase = 0
	paused = true
	result = ""
	notice = "Select a west sector, then order a relay. Plan while paused."
	update_explored()
	queue_redraw()

func unit(label: String, side: int, sector: int, hp: int) -> Dictionary:
	return {"name":label,"side":side,"sector":sector,"from":sector,"to":-1,"progress":0.0,"hp":hp,"max_hp":hp,"route":[]}

func neighbors(id: int) -> Array[int]:
	var out: Array[int] = []
	# Edge adjacency; shared corners are never adjacent.
	if id%COLS < COLS-1: out.append(id+1)
	if id%COLS > 0: out.append(id-1)
	if id>=COLS: out.append(id-COLS)
	if id<COLS*(ROWS-1): out.append(id+COLS)
	return out

func path(start: int, goal: int) -> Array[int]:
	var prev := {start:-1}
	var frontier: Array[int] = [start]
	while not frontier.is_empty():
		var here: int = frontier.pop_front()
		if here == goal: break
		for n in neighbors(here):
			if not prev.has(n):
				prev[n] = here
				frontier.append(n)
	var route: Array[int] = []
	if not prev.has(goal): return route
	var current := goal
	while current != start:
		route.push_front(current)
		current = prev[current]
	return route

func sector_at(point: Vector2) -> int:
	# Stable tie-break at a shared edge; never select two sectors.
	for i in polygons.size():
		if Geometry2D.is_point_in_polygon(point,polygons[i]): return i
	return -1

func occupants(id: int, side: int) -> Array[int]:
	var ids: Array[int] = []
	for i in squads.size():
		var s: Dictionary = squads[i]
		if s.hp>0 and s.side==side and s.sector==id: ids.append(i)
	return ids

func visible(id: int) -> bool:
	return not occupants(id,0).is_empty()

func update_explored():
	for id in polygons.size():
		if visible(id): explored[id] = true

func secured(id: int, side: int) -> bool:
	return not occupants(id,side).is_empty() and occupants(id,1-side).is_empty()

func label_sector(id: int) -> String:
	return "%s%d" % [char(65+id%COLS),id/COLS+1]

func inspect_sector(id: int):
	inspected = id
	selected = occupants(id,0)
	notice = "%s: no stationed friendly squads." % label_sector(id) if selected.is_empty() else "%s: %d selected. Right-click a sector to order." % [label_sector(id),selected.size()]

func assign(i: int, goal: int):
	var s: Dictionary = squads[i]
	var origin: int = s.to if s.to>=0 else s.sector
	s.route = path(origin,goal)

func order_sector(id: int):
	if selected.is_empty():
		notice = "No squads selected. Left-click a sector with friendly occupants."
		return
	for i in selected:
		if squads[i].hp>0: assign(i,id)
	notice = "Order to %s. Routes cross shared edges; contacts halt movement." % label_sector(id)

func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				if result.is_empty(): paused = not paused
			KEY_R: reset(map_seed)
			KEY_N: reset(map_seed+1)
	elif event is InputEventMouseButton and event.pressed:
		var point: Vector2 = event.position
		if event.button_index == MOUSE_BUTTON_LEFT:
			if PAUSE_BUTTON.has_point(point) and result.is_empty():
				paused = not paused
			elif RESET_BUTTON.has_point(point): reset(map_seed)
			elif SEED_BUTTON.has_point(point): reset(map_seed+1)
			elif result.is_empty():
				var id := sector_at(point)
				if id>=0: inspect_sector(id)
		elif event.button_index == MOUSE_BUTTON_RIGHT and result.is_empty():
			var id := sector_at(point)
			if id>=0: order_sector(id)
	queue_redraw()

func _process(delta):
	if not paused and result.is_empty():
		advance(minf(delta,0.1))
	queue_redraw()

func advance(dt: float):
	if paused or not result.is_empty(): return
	elapsed += dt
	if attack_phase==0 and elapsed>=3.5:
		assign(3,RELAYS[0])
		assign(4,RELAYS[1])
		attack_phase = 1
	if attack_phase==1 and elapsed>=16:
		for i in [3,4]:
			if squads[i].hp>0: assign(i,BASE)
		attack_phase = 2
	for s in squads:
		if s.hp<=0: continue
		if s.to>=0:
			var duration := 1.7 if terrain[s.to]=="RIDGE" else 1.3
			s.progress += dt/duration
			if s.progress>=1:
				s.sector = s.to
				s.to = -1
				s.progress = 0.0
		elif not s.route.is_empty() and occupants(s.sector,1-s.side).is_empty():
			s.from = s.sector
			s.to = s.route.pop_front()
			s.sector = -1
			s.progress = 0.0
	update_explored()
	combat_timer += dt
	if combat_timer>=0.8:
		combat_timer -= 0.8
		for id in polygons.size():
			var a := occupants(id,0)
			var b := occupants(id,1)
			if not a.is_empty() and not b.is_empty():
				# Simultaneous pressure; keep names and health of survivors.
				squads[a[0]].hp = maxi(0,squads[a[0]].hp-b.size())
				squads[b[0]].hp = maxi(0,squads[b[0]].hp-a.size())
		selected = selected.filter(func(i): return squads[i].hp>0)
	held = held+dt if secured(RELAYS[0],0) and secured(RELAYS[1],0) else 0.0
	base_held = base_held+dt if secured(BASE,1) else 0.0
	if held>=HOLD:
		result = "LINE SECURED"
	elif base_held>=3.0 or not squads.any(func(s): return s.side==0 and s.hp>0):
		result = "COMMAND LOST"
	elif elapsed>=LIMIT:
		result = "DEADLINE MISSED"
	if not result.is_empty(): paused = true

func txt(at: Vector2, words: String, size: int, color := PAPER):
	draw_string(font,at,words,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func button(rect: Rect2, title: String):
	draw_rect(rect,Color("#23353b"))
	draw_rect(rect,Color("#55717a"),false,1.0)
	txt(rect.position+Vector2(10,26),title,17)

func marker(id: int, title: String, color: Color):
	var c := centers[id]
	draw_rect(Rect2(c+Vector2(-56,-43),Vector2(135,23)),Color("#162227"))
	txt(c+Vector2(-51,-26),title,15,color)

func draw_unit(i: int, pos: Vector2):
	var s: Dictionary = squads[i]
	var color := BLUE if s.side==0 else RED
	var box := Rect2(pos-Vector2(23,11),Vector2(46,22))
	draw_rect(box,Color("#122329"))
	draw_rect(box,color,false,2.5 if selected.has(i) else 1.0)
	txt(pos+Vector2(-18,5),s.name.substr(0,2).to_upper()+" "+str(s.hp),13,color)
	draw_rect(Rect2(pos+Vector2(-22,13),Vector2(44,3)),Color("#3c4747"))
	draw_rect(Rect2(pos+Vector2(-22,13),Vector2(44.0*s.hp/s.max_hp,3)),color)

func _draw():
	if polygons.is_empty(): return
	draw_rect(Rect2(0,0,1100,720),INK)
	txt(Vector2(40,40),"MERIDIAN LINE",31,BLUE)
	txt(Vector2(40,69),"SECTOR COMMAND  //  LINK BOTH RELAYS FOR 6 SECONDS",18,GOLD)
	txt(Vector2(40,98),"Left: select stationed squads   •   Right: route to sector   •   Space: pause   •   R: retry",17)
	txt(Vector2(800,38),"SEED %d  |  %02d s" % [map_seed,int(ceil(maxf(0,LIMIT-elapsed)))],21)
	txt(Vector2(800,67),"HOLD %d / 6 s" % int(minf(held,HOLD)),20,GOLD)
	draw_rect(Rect2(800,80,245,10),Color("#323e3e"))
	draw_rect(Rect2(800,80,245*minf(held/HOLD,1),10),GOLD)
	for id in polygons.size():
		var live := visible(id)
		var fight := live and not occupants(id,1).is_empty()
		var fill := Color("#24383f") if not explored[id] else Color("#31464a")
		if live: fill=Color("#356063")
		if fight: fill=Color("#703e39")
		draw_colored_polygon(polygons[id],fill)
		var outline := polygons[id].duplicate()
		outline.append(outline[0])
		draw_polyline(outline,GOLD if inspected==id else Color("#6a8790"),3 if inspected==id else 1.5,true)
		var c := centers[id]
		txt(c+Vector2(-86,-26),label_sector(id),15)
		txt(c+Vector2(-86,42),terrain[id]+" // "+("CONTACT" if fight else ("LIVE" if live else ("STALE" if explored[id] else "UNKNOWN"))),13,RED if fight else (BLUE if live else Color("#b0bdb8")))
		if id in RELAYS: marker(id,"RELAY "+("I" if id==RELAYS[0] else "II"),GOLD)
		elif id==BASE: marker(id,"WEST COMMAND",BLUE)
	# Route and current travel arrows only for friendly squads.
	for i in squads.size():
		var s: Dictionary = squads[i]
		if s.hp<=0 or s.side!=0: continue
		var origin: Vector2 = centers[s.sector] if s.sector>=0 else centers[s.from].lerp(centers[s.to],s.progress)
		var line := PackedVector2Array([origin])
		if s.to>=0: line.append(centers[s.to])
		for step in s.route: line.append(centers[step])
		if line.size()>1: draw_polyline(line,GOLD if selected.has(i) else BLUE,2.8 if selected.has(i) else 1.3,true)
	for id in polygons.size():
		var a := occupants(id,0)
		var ids := a+occupants(id,1) if visible(id) else a
		for j in ids.size():
			draw_unit(ids[j],centers[id]+Vector2((j%3-1)*50, 1+(j/3)*25))
	for i in squads.size():
		var s: Dictionary = squads[i]
		if s.hp>0 and s.side==0 and s.to>=0:
			draw_unit(i,centers[s.from].lerp(centers[s.to],s.progress)+Vector2((i%2)*8,-9-i*4))
	var roster := PackedStringArray()
	for i in selected:
		var s: Dictionary = squads[i]
		roster.append("%s %d HP%s" % [s.name,s.hp," → "+label_sector(s.to) if s.to>=0 else ""])
	txt(Vector2(45,598),"SELECTED: "+(" / ".join(roster) if not roster.is_empty() else "none"),19,BLUE)
	txt(Vector2(45,631),notice,16)
	button(PAUSE_BUTTON,"SPACE  /  "+("RUN" if paused else "PAUSE"))
	button(RESET_BUTTON,"R  /  RETRY SEED")
	button(SEED_BUTTON,"N  /  NEW SEED")
	txt(Vector2(800,687),"PLANNING" if paused else "LIVE ORDERS",19,GOLD)
	if not result.is_empty():
		draw_rect(Rect2(280,260,540,155),Color("#111d23"))
		draw_rect(Rect2(280,260,540,155),GOLD,false,2)
		txt(Vector2(306,311),result,32,GOLD)
		txt(Vector2(306,350),"Both relays held." if result=="LINE SECURED" else "Regroup and try a different route.",20)
		txt(Vector2(306,384),"R: retry this map   |   N: new seed",18)
