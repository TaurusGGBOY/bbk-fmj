extends RefCounted
## Replay a single resolved command at a time. Casting every spell on both
## sides is a presentation stress test, not a change to AI or learned spells.
const Timing = preload("res://view/fmj_battle_timing.gd")
const Details = preload("res://src/chapter1/chapter_item_details.gd")
var errors: Array[String] = []
var rows: Array = []
var _events: Array = []
var _stage
var _data: ChapterContent
var _driver
var _source: Dictionary
var _folder: String
var _log: Array
var _total := 0
# Optional focus mode (tools/fmj_fx_capture.gd): replay only these animation numbers
# and save eight evenly spaced PNG frames per case.
var only: Array = []
var dense := false


# Flying Sword and Ten Thousand Swords use textured blades before impact.
# The actual burst atlas is still required from the first impact frame on.
static func effect_drawn(flips: FMJFlipbookFx, index: int, phase: float) -> bool:
	if (index == 2 and phase < .34) or (index == 12 and phase < .25):
		if flips._used_swords < 1:
			return false
		var sword := flips._swords[0]
		return sword.visible and sword.mesh != null and sword.material_override.albedo_texture != null
	return flips._used > 0


func run(app, folder := "") -> void:
	_stage = app.stage
	_data = app.content
	_folder = folder
	_source = app.session.runtime().combat.duplicate(true)
	var original_log: Array = app.session.runtime().battle_log
	_log = []
	app.session.runtime().battle_log = _log
	_stage._last_log = _log
	app._clear_overlay()
	_driver = app.session._combat_driver()
	var bag := {}
	for id in _data.goods:
		bag[id] = 1
	_driver.configure(app.session._combat_catalog(),{"inventory":bag,"random_fight":true})
	_stage.visual_event.disconnect(app.sound.visual_event)
	_stage.visual_event.connect(_observe)
	for id in _data.magics:
		for side in ["party","enemies"]:
			await _case(side,"magic",_data.magics[id])
	for id in _data.goods:
		var g: Dictionary = _data.goods[id]
		if int(g.type) in [7,8,9,10,11,12]:
			await _case("party","throw" if int(g.type)<9 else "item",g)
	for id in _data.actors:
		var actor: Dictionary = _data.actors[id]
		if int(actor.type) in [1,3]:
			await _case("party" if int(actor.type)==1 else "enemies","attack",actor)
	for slot in 3:
		var hero: Dictionary = _data.actors["3:1:%d"%(slot+1)]
		await _case("party","defend",hero)
		await _case("party","flee",hero,true)
		await _case("party","flee",hero,false)
	app.session.runtime().combat = _source
	app.session.runtime().battle_log = original_log
	_stage.visual_event.disconnect(_observe)
	_stage.visual_event.connect(app.sound.visual_event)
	if not _folder.is_empty():
		var out := FileAccess.open(_folder.path_join("audit.json"),FileAccess.WRITE)
		out.store_string(JSON.stringify({"rows":rows,"errors":errors}))
		out.close()
	print("ANIM_AUDIT cases=",rows.size()," samples=",_total," errors=",errors.size())
	_stage = null


func _observe(event: Dictionary) -> void:
	_events.append(event)


func _expect(ok: bool, label: String) -> void:
	# Dense capture awaits real frames, which advances the stage clock; it is visual only.
	if not ok and not dense:
		errors.append(label)


func _case(side: String, cmd: String, definition: Dictionary, escaped := false) -> void:
	if not only.is_empty():
		var wanted_case: bool = side == "party" and (
			(cmd == "magic" and int(definition.get("animation_index", -1)) in only)
			or (cmd == "attack" and 0 in only and int(definition.get("type", 0)) == 1)
			or (cmd == "defend" and -1 in only))
		if not wanted_case:
			return
	var id: String = definition.id
	var label := side+"-"+id.replace(":","-")+"-"+cmd
	if cmd=="flee":
		label += "-success" if escaped else "-failed"
	var start_errors := errors.size()
	var kind := int(definition.type)
	var magic := cmd=="magic"
	var buff := kind in [2,3,4] if magic else cmd in ["item","defend"]
	var revive := kind==4 if magic else cmd=="item" and kind==10
	var other := "enemies" if side=="party" else "party"
	var team := side if buff else other
	var source: Dictionary = _source.duplicate(true)
	if cmd in ["attack","defend","flee"]:
		if side=="party":
			var slot := int(definition.index)-1
			source.party[slot] = source.party[0]
		source[side][0] = definition.duplicate(true)
	for group in ["party","enemies"]:
		for unit in source[group]:
			unit.max_mp = 999
			unit.mp = 500
			unit.max_hp = 9999
			unit.hp = 4000
			unit.luck = 35
			unit.status = {}
			unit.modifiers = {}
	source[side][0].speed = 99
	if cmd=="flee":
		for stat in ["speed","luck"]:
			source.party[0][stat] = 99 if escaped else 0
			source.enemies[0][stat] = 0 if escaped else 99
	if revive:
		source[team][1].hp = 0
	if magic and kind==3:
		# A full-health member produces no restore event but is still in range.
		source[team][2].hp = source[team][2].max_hp
	var all_slots := Details._for_all(definition)
	var expected_index := int(definition.animation_index) if magic else 0
	if cmd=="attack":
		all_slots = int(definition.get("attack_mask_raw",0))>15
	elif cmd=="defend":
		all_slots = false
	elif cmd in ["item","throw"]:
		var raw: PackedByteArray = str(definition.raw_hex).hex_decode()
		expected_index = 1 if cmd=="item" else 3
		if kind in [8,9] and raw[26]>0 and raw[27]==2:
			expected_index = raw[26]
	var wanted := []
	for which in 3:
		if cmd!="flee" and (all_slots or which==(0 if cmd=="defend" else 1)) and (not revive or which==1):
			wanted.append("%s:%d"%[team,which])
	var started: Dictionary = _driver.begin(source.party,source.enemies,1024300000)
	_expect(started.ok,label+" begin")
	if not started.ok:
		return
	_driver._events.clear()
	var input := {"type":cmd,"target":-1 if cmd in ["defend","flee"] else 1}
	if cmd in ["magic","item","throw"]:
		input["magic_id" if magic else "goods_id"] = id
	_driver._execute(_driver._state[side][0],input)
	_expect(_driver._error.is_empty(),label+" "+_driver._error)
	# Consumption is logged and checked separately. It is not emitted to
	# sound/floaters, while the remaining events must keep their order.
	if cmd in ["item","throw"]:
		_expect(_driver._state.inventory[id]==0,label+" consumption")
		_expect(_driver._events.filter(func(e):return e.type=="item_consumed" and e.goods_id==id).size()==1,label+" item log")
	var visible: Array = _driver._events.filter(func(e):return e.type not in ["item_consumed","battle_finished"])
	if cmd=="flee":
		_expect((_driver._state.outcome=="fled")==escaped,label+" result")
	var action: Dictionary = _driver._events[0]
	var index := Timing.index(action,_data)
	var spell := Timing.spell_key(action)
	_expect(index==expected_index,label+" index %d expected %d"%[index,expected_index])
	# The HUD reads the session independently of the actor drawing pass.
	# A substituted attacker must also own the caption and target label.
	_stage.session.runtime().combat = started.snapshot
	_log.assign(_driver._events)
	_stage._battle_cursor = 0
	_stage._battle_queue.clear()
	_stage._battle_floaters.clear()
	_stage._active_action.clear()
	_stage._down.clear()
	_stage._hurt.clear()
	_stage._escape = 0.
	_stage.celebration = 0.
	_stage.drain.tracks.clear()
	for group in ["party","enemies"]:
		for unit in started.snapshot[group]:
			var key := "%s:%d"%[group,unit.slot]
			_stage.fighters[key].resource = unit.id
			_stage._battle_hp[key] = unit.hp
			_stage._mp[key] = unit.mp
			_stage._statuses[key] = {}
			if not unit.hp:
				_stage._down[key] = 1.
	_events.clear()
	var use_hd := (index > 0 and FMJFlipbookFx.has(index)) or (index == 0 and cmd == "attack")
	var impact := Timing.hd_impact(index,spell) if use_hd else Timing.impact(index,spell)
	var frames := [0.,.05,.11,.16,.21,.249,.26,.47]
	if index:
		var release := Timing.hd_cast_time(index,spell) if use_hd else Timing.cast_time(index,spell)
		frames = [0.,release*.18,release*.42,release*.78,release-.001]
		# Visit the middle of every clock tick, including intentional blanks.
		var fx_span := impact - release
		for tick in Timing.TIMING[index][1]:
			frames.append(release + fx_span * ((tick+.5)/float(Timing.TIMING[index][1])))
		frames.append_array([impact-.0001,impact+.0001,impact+.19])
	if cmd=="flee":
		frames = [0.,.08,.18,.249,.25,.33,.44,.63]
	elif cmd=="attack":
		frames = [0.,.08,.18,.28,.38,impact-.001,impact+.001,.90]
	var last := 0.
	var shots: Image
	var positions := []
	var caster: String = side+":0"
	var poses: Array[String] = []
	var sample_indices := [1,3,4,6]
	if index:
		var ticks: int = Timing.TIMING[index][1]
		var late := .93 if index in [37,42] else .75
		sample_indices = [3,5+floori(ticks*.25),5+floori(ticks*late),frames.size()-2]
	if cmd=="flee":
		sample_indices = [1,4,5,6]
	var dense_indices := []
	if dense and index:
		var first := 5
		var span := frames.size() - 3 - first
		for q in 8:
			dense_indices.append(first + floori(span * q / 7.))
	elif dense:
		dense_indices.assign(range(frames.size()))
	var rel_check := (Timing.hd_cast_time(index,spell) if use_hd else Timing.cast_time(index,spell)) if index else 0.
	for k in frames.size():
		var t: float = frames[k]
		_stage._update_battle(started.snapshot,t-last)
		last = t
		_total += 1
		var active: Dictionary = _stage._active_action
		if active.is_empty():
			_expect(false,label+" missing action")
			break
		_expect(bool(active.applied)==(t>=impact),label+" impact "+str(t))
		var cue_count := int(not index or t>=rel_check)
		_expect(_events.size()==(cue_count if t<impact else visible.size()),label+" events "+str(t))
		if k==0:
			var aims: Array = _stage._aim(action)
			for key in _stage._spots:
				if _stage._spots[key] in aims:
					positions.append(key)
			_expect(positions==wanted,label+" aim "+str(positions)+" expected "+str(wanted))
		if index and t>=rel_check and t<impact:
			var phase := Timing.hd_phase(index,t,spell) if use_hd else Timing.phase(index,t,spell)
			var beat := Timing.sample(index,phase)
			if FMJFlipbookFx.has(index):
				_expect(beat.y == 0 or effect_drawn(_stage.fx.flips, index, phase), label+" effect "+str(t))
			else:
				_expect(_stage.fx.action_layers == beat.y,label+" layers "+str(t))
				var visible_mesh: bool = _stage.fx.strokes.get_surface_count()>0
				_expect(visible_mesh==(beat.y>0),label+" active "+str(t))
				if visible_mesh:
					_expect(_stage.fx.get_aabb().is_finite(),label+" mesh "+str(t))
		var puppet = _stage.fighters[caster]
		for key in _stage.fighters:
			var actor = _stage.fighters[key]
			_expect(actor.figure.relief.is_visible_in_tree() and actor.figure.relief.mesh!=null,label+" visible "+str(t)+" "+key)
		if magic and side == "party" and t < impact:
			var prep: float = t / rel_check
			var short_cast := index > 200
			var ready := prep < (22./73. if short_cast else 22./156.)
			_expect(puppet.frame_key == ("hero_battle_idle" if ready else "hero_battle_magic"),label+" casting hand "+str(t))
			var seal: Vector2 = puppet.figure.ink.get_shader_parameter("sword_seal")
			if ready or prep >= 154./156. and not short_cast:
				_expect(seal.is_zero_approx(),label+" rest or point "+str(t))
			elif short_cast or prep < 73./156.:
				_expect(seal.x > .99 and seal.y < .01,label+" chant")
			else:
				_expect(seal.y > .99,label+" lift")
		if poses.is_empty() or poses.back()!=puppet.frame_key:
			poses.append(puppet.frame_key)
		_expect(puppet.transform.is_finite() and puppet.body.pixel_size>0.,label+" scale")
		if cmd=="attack" and k==4:
			_expect(puppet.position.distance_to(_stage._spots[caster])>1.,label+" advance")
		if cmd=="attack" and t>=impact and t<=_stage.RELEASE:
			_expect(puppet.position.distance_to(_stage._spots[caster])>1.,label+" hit before retreat")
		if cmd=="attack" and t>=_stage.HOME:
			_expect(puppet.position.is_equal_approx(_stage._spots[caster]),label+" return")
		if revive and team=="party" and t<impact:
			var patient = _stage.fighters["party:1"]
			_expect(patient.frame_key.ends_with("_battle_down"),label+" down pose")
			_expect(patient.figure.ink.get_shader_parameter("opacity") > .47,label+" visible patient")
		if cmd=="defend":
			_expect(puppet.frame_key.ends_with("_defend"),label+" guard")
		if cmd=="flee" and t>.25:
			for slot in 3:
				var key := "party:%d"%slot
				var member = _stage.fighters[key]
				_expect(member.body.flip_h==escaped,label+" face "+key)
				_expect(is_equal_approx(member.figure.position.y,.014),label+" feet "+key)
				_expect((member.position.x<_stage._spots[key].x)==escaped,label+" retreat "+key)
		if dense and k in dense_indices:
			_stage.queue_redraw()
			await RenderingServer.frame_post_draw
			var pic: Image = _stage.get_viewport().get_texture().get_image()
			pic.save_png(_folder.path_join("%s_%d.png" % [label, dense_indices.find(k)]))
		if _folder.is_empty() or k not in sample_indices:
			continue
		_stage.queue_redraw()
		await RenderingServer.frame_post_draw
		var screen: Image = _stage.get_viewport().get_texture().get_image()
		var sz := screen.get_size()/2
		if not shots:
			shots = Image.create(sz.x*2,sz.y*2,false,screen.get_format())
		var q := sample_indices.find(k)
		screen.resize(sz.x,sz.y,Image.INTERPOLATE_LANCZOS)
		shots.blit_rect(screen,Rect2i(Vector2i.ZERO,sz),Vector2i(sz.x*(q%2),sz.y*(q>>1)))
	if shots:
		_expect(shots.save_jpg(_folder.path_join(label+".jpg"),.92)==OK,label+" capture")
	_expect(_events.size()>0 and _events[0].has("sound_style"),label+" sound trigger")
	if _events.size()>0:
		_expect(_events.slice(1)==visible.slice(1),label+" event order")
	for group in ["party","enemies"]:
		for unit in _driver._state[group]:
			var key := "%s:%d"%[group,unit.slot]
			_expect(_stage._battle_hp[key]==unit.hp and _stage._mp[key]==unit.mp,label+" hp/mp "+key)
	rows.append({"key":label,"id":id,"side":side,"cmd":cmd,"name":definition.name,"animation":index,
		"targets":positions,"impact_ms":roundi(1000.*impact),"samples":frames.size(),"poses":poses,
		"sound":_events[0].get("sound_style","") if _events else "", "errors":errors.size()-start_errors})
