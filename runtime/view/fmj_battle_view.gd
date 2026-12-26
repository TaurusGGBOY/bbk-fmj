extends ChapterWorld
## Read the authoritative session log. While it plays, the VM may already
## have reached the next round, event or settlement. Never simulate an attack.
const Arena = preload("res://view/fmj_arena.gd")
const Timing = preload("res://view/fmj_battle_timing.gd")
const FX = preload("res://view/fmj_combat_fx.gd")
const Puppet = preload("res://view/fmj_puppet.gd")
const Cast = preload("res://view/fmj_cast.gd")
const Field = preload("res://view/fmj_field_3d.gd")
const INK := Color("102226de")
const GOLD := Color("ffdc95")
var field: Field
var cast: Cast
var arena: Arena
var fx: FX
var fighters := {}
var target := 0
var attack_all := false
const SelectionPanel = preload("res://view/fmj_battle_selection.gd")
var selecting := -1
var battle_overlay: Control
var _entrance := 0.
var _statuses := {}
var _down := {}
var _hurt := {}
var _escape := 0.
var celebration := 0.
const Dust = preload("res://view/fmj_dust.gd")
var dust: Dust
const Balance = preload("res://src/chapter1/chapter_balance.gd")
const VISUAL_BOSSES := ["3:3:11", "3:3:63"]
const CUTIN_PATHS := {
	"3:1:1": "res://assets/hd2d/cutins/cutin_hero.png",
	"3:1:2": "res://assets/hd2d/cutins/cutin_xiaomei.png",
	"3:1:3": "res://assets/hd2d/cutins/cutin_yuan.png",
}

var _spots := {}
var _art := {}
var _units := {}
var _target_heights := {}
var _last_log: Array = []
var _live_frame := false
var _mp := {}
const Binding = preload("res://view/fmj_ink.gd")
var drain := Binding.Drain.new()
# Pure-presentation cinematic battle camera & cut-in state (never alters VM timing/RNG).
var _cam_focus := Vector3(0.0, 0.12, 0.15)
var _cam_yaw := 0.0
var _cam_tilt := 32.0
var _cam_zoom := 19.5
var _shake_amp := 0.0
var _last_shake_key := ""
var _cutin_layer: CanvasLayer
var _cutin_root: Control
var _cutin_art: TextureRect
var _cutin_title: Label
var _cutin_sub: Label
var _cutin_timer := 0.0
var _cutin_duration := 0.68
var _cutin_last_action_id := ""
var _cutin_textures := {}
var _cutin_shade_tex: GradientTexture2D


func presentation_busy() -> bool:
	return (
		super()
		or (arena != null and _entrance > 0. and not session.runtime().get("combat", {}).is_empty())
	)


func _leave() -> void:
	if _cutin_layer:
		_cutin_layer.free()
		_cutin_layer = null
		_cutin_root = null
		_cutin_art = null
		_cutin_title = null
		_cutin_sub = null
	_cutin_timer = 0.0
	_cutin_last_action_id = ""
	if not arena:
		return
	fighters.clear()
	arena.free()
	arena = null
	field.show()
	field.camera.make_current()
	for layer in field.get_children():
		if layer is CanvasLayer:
			layer.show()


func _ensure_cutin_ui() -> void:
	if _cutin_layer:
		return
	_cutin_layer = CanvasLayer.new()
	_cutin_layer.layer = 18
	add_child(_cutin_layer)
	_cutin_root = Control.new()
	_cutin_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cutin_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cutin_root.visible = false
	_cutin_layer.add_child(_cutin_root)

	var strip := ColorRect.new()
	strip.name = "Strip"
	strip.color = Color(0.03, 0.05, 0.08, 0.92)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.position = Vector2(-40, 150)
	strip.size = Vector2(1360, 276)
	strip.clip_contents = true
	_cutin_root.add_child(strip)

	var top_trim := ColorRect.new()
	top_trim.color = Color("e8b960")
	top_trim.size = Vector2(1360, 4)
	strip.add_child(top_trim)

	var bot_trim := ColorRect.new()
	bot_trim.color = Color("e8b960")
	bot_trim.position = Vector2(0, 272)
	bot_trim.size = Vector2(1360, 4)
	strip.add_child(bot_trim)

	_cutin_art = TextureRect.new()
	_cutin_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cutin_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_cutin_art.position = Vector2(0, -10)
	_cutin_art.size = Vector2(1360, 310)
	_cutin_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(_cutin_art)

	var shade := TextureRect.new()
	if not _cutin_shade_tex:
		var grad := Gradient.new()
		grad.colors = PackedColorArray([Color(0.025, 0.04, 0.07, 0.72), Color(0.025, 0.04, 0.07, 0.0)])
		_cutin_shade_tex = GradientTexture2D.new()
		_cutin_shade_tex.gradient = grad
		_cutin_shade_tex.fill_from = Vector2(0.0, 0.5)
		_cutin_shade_tex.fill_to = Vector2(1.0, 0.5)
		_cutin_shade_tex.width = 128
		_cutin_shade_tex.height = 8
	shade.texture = _cutin_shade_tex
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.size = Vector2(540, 276)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(shade)

	var full_cjk := preload("res://assets/fonts/NotoSerifCJKsc-Regular.otf")
	_cutin_sub = Label.new()
	_cutin_sub.position = Vector2(72, 68)
	_cutin_sub.add_theme_font_override("font", full_cjk)
	_cutin_sub.add_theme_font_size_override("font_size", 22)
	_cutin_sub.add_theme_color_override("font_color", Color("ffdf96"))
	_cutin_sub.add_theme_color_override("font_outline_color", Color("0b1218"))
	_cutin_sub.add_theme_constant_override("outline_size", 6)
	strip.add_child(_cutin_sub)

	_cutin_title = Label.new()
	_cutin_title.position = Vector2(68, 108)
	_cutin_title.add_theme_font_override("font", full_cjk)
	_cutin_title.add_theme_font_size_override("font_size", 48)
	_cutin_title.add_theme_color_override("font_color", Color("fff7e0"))
	_cutin_title.add_theme_color_override("font_outline_color", Color("0c131a"))
	_cutin_title.add_theme_constant_override("outline_size", 10)
	strip.add_child(_cutin_title)


var cutins_enabled := false


func _trigger_cutin(resource_id: String, caster_name: String, skill_name: String) -> void:
	if not cutins_enabled or not CUTIN_PATHS.has(resource_id):
		return
	_ensure_cutin_ui()
	if not _cutin_textures.has(resource_id):
		var path: String = CUTIN_PATHS[resource_id]
		if ResourceLoader.exists(path):
			_cutin_textures[resource_id] = load(path)
		else:
			return
	_cutin_art.texture = _cutin_textures[resource_id]
	_cutin_sub.text = caster_name + "  ·  绝技"
	_cutin_title.text = skill_name
	_cutin_timer = _cutin_duration
	_cutin_root.visible = true


func _update_cutin(delta: float) -> void:
	if not _cutin_root or _cutin_timer <= 0.0:
		if _cutin_root:
			_cutin_root.visible = false
		return
	_cutin_timer = maxf(0.0, _cutin_timer - delta)
	var p := 1.0 - (_cutin_timer / _cutin_duration)
	var vp := get_viewport_rect().size
	var strip := _cutin_root.get_node("Strip") as ColorRect
	var enter := smoothstep(0.0, 0.16, p)
	var leave := 1.0 - smoothstep(0.76, 1.0, p)
	var alpha := minf(enter, leave)
	_cutin_root.modulate = Color(1.0, 1.0, 1.0, alpha)
	strip.size.x = vp.x + 80.0
	strip.position.y = vp.y * 0.21
	strip.position.x = -40.0 + (1.0 - enter) * -140.0 + (1.0 - leave) * 140.0
	var art_w := vp.x + 120.0
	var art_h := art_w * 0.5625
	_cutin_art.size = Vector2(art_w, art_h)
	_cutin_art.position = Vector2(-20.0 + p * 30.0, -(art_h - strip.size.y) * 0.36)


func _enter(combat: Dictionary) -> void:
	_leave()
	field.hide()
	for layer in field.get_children():
		if layer is CanvasLayer:
			layer.hide()
	arena = Arena.new()
	add_child(arena)
	arena.prepare(cast.catalog, previous_map)
	arena.camera.make_current()
	fx = FX.new()
	arena.add_child(fx)
	celebration = 0.
	dust = Dust.new()
	arena.add_child(dust)
	_entrance = .44
	_cam_focus = Vector3(0.0, 0.12, 0.15)
	_cam_yaw = 0.0
	_cam_tilt = 32.0
	_cam_zoom = 19.5
	_shake_amp = 0.0
	_last_shake_key = ""
	_cutin_timer = 0.0
	_cutin_last_action_id = ""
	_escape = 0.
	_statuses.clear()
	_down.clear()
	_hurt.clear()
	_spots.clear()
	_mp.clear()
	drain.tracks.clear()
	_last_log = session.runtime().battle_log
	for side in ["party", "enemies"]:
		for f in combat[side]:
			var key := _fighter_id(side, f.slot)
			var puppet := Puppet.new()
			puppet.resource = f.id
			puppet.outline.hide()
			puppet.shadow.scale = Vector3(1.33, 1., 1.31)
			puppet.body.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
			arena.add_child(puppet)
			fighters[key] = puppet
			_spots[key] = Arena.spot(side, f.slot, combat[side].size())
			_statuses[key] = f.status.duplicate()
			_mp[key] = int(f.mp)
			if f.hp <= 0:
				_down[key] = 1.


func _enqueue(log: Array) -> void:
	var batch := {}
	var round_id := _battle_presented_round
	for i in range(_battle_cursor, log.size()):
		var e: Dictionary = log[i]
		if e.type == "round_started":
			round_id = int(e.round) + 1
			batch = {}
			continue
		if e.type in ["action_selected", "battle_script_event", "battle_finished", "item_consumed"]:
			continue
		# Gear and its story flags are already applied in the command menu.
		# Neither event represents an action to animate or delay the next input.
		if e.type in ["equipment_changed", "source_flag"]:
			continue
		# A sealed or unaffordable spell is immediately replaced by an attack.
		# Leave the VM log intact, present only the action that actually happens.
		if e.type == "action" and e.command == "magic" and i + 1 < log.size():
			var next: Dictionary = log[i+1]
			if (next.type == "action" and next.command == "attack"
					and next.side == e.side and next.actor == e.actor):
				continue
		var reason: String = e.get("reason", "")
		# Sleep and confusion replace a turn entirely. Poison and regeneration
		# have their own targets and must not redirect the previous strike.
		if e.type in ["action", "sleep"] or reason in ["poison", "confusion", "regeneration"]:
			batch = {}
		if batch.is_empty():
			batch = {"action": {}, "events": [], "round": round_id}
			_battle_queue.append(batch)
		if e.type == "action":
			batch.action = e
		else:
			batch.events.append(e)
	_battle_cursor = log.size()


func _update_battle(combat: Dictionary, delta: float) -> void:
	if combat.is_empty():
		_leave()
		super({}, 0.)
		return
	var log: Array = session.runtime().battle_log
	if not arena or not is_same(_last_log, log) or arena.builder.record.id != previous_map:
		super({}, 0.)
		_enter(combat)
		super(combat, 0.)
	_entrance = maxf(0., _entrance - delta)
	_enqueue(log)
	_shake_amp = maxf(0.0, _shake_amp - delta * 2.8)
	_update_cutin(delta)
	for key in _hurt:
		_hurt[key] = maxf(0., _hurt[key] - delta)
	for key in _down:
		_down[key] += delta
	if _escape > 0.:
		_escape += delta
	for f in _battle_floaters:
		f.age += delta
	_battle_floaters = _battle_floaters.filter(func(f): return f.age < .83)
	if _active_action.is_empty() and not _battle_queue.is_empty():
		_active_action = _battle_queue.pop_front()
		_battle_presented_round = _active_action.round
		_battle_floaters.clear()
		_active_action.applied = false
		_action_age = 0.
		_active_action.animation = Timing.index(_active_action.action,session.content)
		_active_action.sounded = false
		# This is the last moment before the presentation changes HP and
		# down flags. The session may already have resolved the whole round.
		_active_action.targets = _aim(_active_action.action)
	if not _active_action.is_empty():
		var n: int = _active_action.animation
		var spell := Timing.spell_key(_active_action.action)
		_action_age += delta * (1.45 if _active_action.action.is_empty() else 1.)
		if _active_action.has("carry"):
			_action_age += _active_action.carry
			_active_action.erase("carry")
		var has_flip := n > 0 and FMJFlipbookFx.has(n)
		var use_hd := has_flip or (n == 0 and str(_active_action.action.get("command", "")) == "attack")
		var release := (Timing.hd_cast_time(n, spell) if has_flip else Timing.cast_time(n, spell)) if n else 0.
		var impact := Timing.hd_impact(n, spell) if use_hd else Timing.impact(n, spell)
		var finish := Timing.hd_duration(n, spell) if use_hd else Timing.duration(n, spell)
		# Repeated 1/24 or 1/60 steps can land just below a boundary. Snap
		# only roundoff so geometry, sound and results agree on that frame.
		if absf(_action_age - release) < 1e-10:
			_action_age = release
		elif absf(_action_age - impact) < 1e-10:
			_action_age = impact
		elif absf(_action_age - finish) < 1e-10:
			_action_age = finish
		if _live_frame and n and delta>0.:
			_render_step(n,delta,release,impact)
		var applied_before: bool = _active_action.applied
		if not _active_action.sounded and not _active_action.action.is_empty() and _action_age >= release:
			_active_action.sounded = true
			var cue: Dictionary = _active_action.action.duplicate(true)
			cue.sound_style = FX.sound_style(cue, session.content)
			visual_event.emit(cue)
		if _action_age >= impact and not _active_action.applied:
			_active_action.applied = true
			for e in _active_action.events:
				_present_event(e)
			# Trigger crisp directional camera shake on damage/spell impacts.
			if not _active_action.action.is_empty():
				var cmd_s: String = str(_active_action.action.get("command", ""))
				if cmd_s in ["attack", "magic", "coop", "throw"]:
					_shake_amp = maxf(_shake_amp, 0.28 if cmd_s == "coop" else (0.20 if cmd_s == "magic" else 0.14))
		if _action_age >= finish and (not _live_frame or applied_before or not n):
			_active_action.clear()
	if combat.outcome == "won" and not presentation_busy():
		celebration += delta
	dust.advance(delta, arena.camera.basis)
	for side in ["party", "enemies"]:
		for f in combat[side]:
			var id := _fighter_id(side, f.slot)
			drain.sample(id, float(_battle_hp[id]) / maxf(f.max_hp, 1.))
			drain.sample(id + "mp", _mana_fraction(id,f.max_mp))
	drain.advance(delta)
	_perform(combat)


# Direct stage seeks use the exact GAM clock. The app, which advances once
# per displayed frame, can reserve the last pose before a phase boundary.
func _render_step(n: int, delta: float, release: float, impact: float) -> void:
	# Median of three. A blocking load is not a new display rate.
	var prev := float(_active_action.get("prev_step",delta))
	var step := clampf(float(_active_action.get("prev2_step",prev)),minf(prev,delta),maxf(prev,delta))
	_active_action.prev2_step = prev
	_active_action.prev_step = delta
	if _action_age < release:
		var a: Dictionary = _active_action.action
		if a.command in ["coop","magic"]:
			var ends := Timing.COOP_ENDS
			var count := ends.size()
			if a.command=="magic":
				if a.side=="party":
					ends = Timing.PARTY_ENDS
					count = 3 if n>200 else 5
				else:
					var actor: Puppet = fighters[_fighter_id(a.side,a.actor)]
					var sheet := int(session.content.actors[actor.resource].battle_sprite_index)
					count = Timing.ENEMY_CAST_LENGTHS[sheet]
					ends = [6,12] if count<=2 else Timing.ENEMY_ENDS
			var remaining := maxi(1,ceili((release-_action_age)/step-1e-8))
			_active_action.prep_phase = Timing.render_prep(ends,count,_action_age/release,remaining,_active_action)
		return
	_active_action.erase("prep_phase")
	if _action_age >= impact and not _active_action.get("has_stroke",false):
		# Recover one stroke if a stall spanned the whole effect. Spend
		# this time out of recovery on the next frame. Never replay damage.
		_active_action.carry = _action_age-release
		_action_age = release
	if _action_age < impact:
		var left := maxi(1,ceili((impact-_action_age)/step-1e-8))
		if _active_action.has("carry"):
			left = 1
		var phase := (_action_age-release)/(impact-release)
		if FMJFlipbookFx.has(n):
			_active_action.has_stroke = true
			_active_action.render_phase = clampf(phase, 0.0, 1.0)
		else:
			_active_action.render_phase = Timing.render_phase(n,phase,left,_active_action)


# A joint spell can wrap the 16-bit MP counter. Preserve the source value
# on the fighter but never let either part of the bar exceed its track.
func _mana_fraction(id: String, maximum: float) -> float:
	return clampf(float(_mp[id]) / maxf(maximum, 1.), 0., 1.)


func _present_event(e: Dictionary) -> void:
	visual_event.emit(e.duplicate(true))
	var key := _fighter_id(e.get("side", "party"), e.get("actor", 0))
	var text := ""
	var color := GOLD
	match e.type:
		"vitals":
			_battle_hp[key] = int(e.hp)
			_mp[key] = int(e.mp)
			var hp := int(e.hp_delta)
			var mp := int(e.mp_delta)
			if hp > 0:
				text = "+%d" % hp
				color = Color("9affb1")
				_down.erase(key)
			elif hp < 0:
				_hurt[key] = .36
				text = ("暴击 " if e.get("critical", false) else "") + str(hp)
				if e.reason == "poison":
					text = "毒 " + str(hp)
					color = Color("eac1ff")
				elif e.reason == "confusion":
					text = "乱 " + str(hp)
			if mp and e.reason != "magic_cost":
				if text.is_empty():
					color = Color("90e9ff")
				text += " 气%+d" % mp
		"status":
			_statuses[key][e.status] = e.rounds
			text = {"sleep": "睡眠", "confusion": "混乱", "seal": "封魔", "poison": "中毒"}[e.status]
			color = Color("f2c3ff")
		"status_expired", "cured":
			_statuses[key].erase(e.status)
			if e.type == "cured":
				text = "解除" + FX.STATUS[e.status]
		"sleep":
			text = "沉睡"
		"knocked_out":
			_down[key] = 0.
			dust.land(_spots[key], Color("242132"), true)
			_statuses[key].clear()
		"miss":
			text = "闪避"
		"defend", "automatic_guard":
			text = "防御"
		"flee":
			text = "脱离" if e.success else "未能逃离"
			if e.success:
				_escape = .001
		"modifier":
			text = ("%s%+d" % [{"attack": "攻", "defense": "防", "speed": "速"}[e.stat], e.value])
		"level_up":
			text = "晋级"
		"stolen":
			text = session.content.goods[e.goods_id].name
		"steal_full":
			text = "背包已满"
		"steal_empty", "steal_failed":
			text = "失手"
	if text.is_empty():
		return
	_battle_floaters.append({"key": key, "text": text.strip_edges(), "color": color, "age": 0.})


func _aim(a: Dictionary) -> Array:
	if _active_action.has("targets"):
		return _active_action.targets
	var out := []
	var cmd: String = a.get("command","")
	if cmd == "coop":
		cmd = "attack" if str(a.magic_id).is_empty() else "magic"
	if cmd in ["magic","item","throw"]:
		var entry: Dictionary = session.content.magics[a.resource_id] if cmd=="magic" else session.content.goods[a.resource_id]
		var kind := int(entry.type)
		var helpful := kind in [2,3,4] if cmd=="magic" else cmd=="item"
		var side: String = a.side if helpful else ("enemies" if a.side=="party" else "party")
		# A full heal, a resisted poison and a cure with no effect produce
		# no vitals event. Scope still includes these targets.
		if ChapterItemDetails._for_all(entry):
			for i in 3:
				var key := _fighter_id(side,i)
				if key not in _spots:
					continue
				var down := int(_battle_hp[key])<=0
				if (kind in [11,12] and cmd=="item") or down==(kind in [4,10]):
					out.append(_spots[key])
			return out
		if cmd=="magic" and kind!=4:
			var chosen := _fighter_id(side,a.target)
			if _battle_hp.get(chosen,0)<=0:
				for i in 3:
					var key := _fighter_id(side,i)
					if _battle_hp.get(key,0)>0:
						return [_spots[key]]
	for event in _active_action.get("events", []):
		# Physical hits and misses refer to the resolved slot. The chosen
		# target may already be dead. Never aim at a status or recovery.
		if cmd == "attack" and not (
			event.type == "miss" or (event.type == "vitals"
			and event.get("reason","physical") == "physical" and int(event.hp_delta)<0)
		):
			continue
		if (
			event.type
			not in [
				"miss",
				"status",
				"vitals",
				"modifier",
				"permanent_growth",
				"automatic_guard",
				"defend",
				"cured",
				"steal_full",
				"steal_empty",
				"steal_failed"
			]
		):
			continue
		if (
			event.get("reason")
			in ["magic_cost", "victory_revive", "victory_recovery", "absorb", "escape_revive"]
		):
			continue
		var pos: Vector3 = _spots[_fighter_id(event.side, event.actor)]
		if not out.has(pos):
			out.append(pos)
	if out.is_empty() and a.get("target", -1) >= 0:
		var side := "party" if a.side == "enemies" else "enemies"
		var help: bool = (
			a.command == "item"
			or (
				a.command == "magic"
				and int(session.content.magics[a.resource_id].type) in [2, 3, 4]
			)
		)
		var id := _fighter_id(a.side if help else side, a.target)
		if id in _spots:
			out.append(_spots[id])
	return out


# Artwork extends well past the body in the thrust frame. Use a single
# texel scale per fighter and compensate for perspective on lane changes.
const HeroAnim = preload("res://view/fmj_hero_anim.gd")
const WEAPON_DIR := "res://assets/hd2d/weapons/"


func _update_weapon(actor: Puppet, sheet: String, frame: int, fighter: Dictionary) -> void:
	if not HeroAnim.is_layered_weapon(sheet):
		actor.hide_layered_weapon()
		return
	var row := HeroAnim.weapon_track(sheet, frame)
	if not row.get("visible", false):
		actor.hide_layered_weapon()
		return
	# The combat copy includes changes made in the battle equipment menu.
	var equipment: Array = fighter.get("equipment_ids", [])
	var slug: String = cast.prefixes[actor.resource]
	if equipment.size() > 4 and equipment[4] == "6:7:9":
		slug = "wulong"
	var path := WEAPON_DIR + "weapon_" + slug + ".png"
	var texture: Texture2D = actor.weapon_sprite.texture if actor.weapon_sprite else null
	if not texture or texture.resource_path != path:
		texture = load(path)
	var xy: Array = row.hand_pivot_px
	actor.set_layered_weapon(texture, Vector2(xy[0], xy[1]), actor.body.texture.get_size(),
		actor.body.pixel_size, row.angle_deg, row.scale, row.z_order, row.visible)


func _strip_key(id: String, hero: bool, actor: Puppet, phase: String, melee: bool, own: bool,
		prep: float, hurt: float, cmd := "", performing := false) -> String:
	if _down.has(id) or _escape > 0.:
		return ""
	if not hero:
		# Remastered HD-2D enemy attack sprite sheets (e.g. enemy_11_attack) on melee OR magic release
		var enemy_casting := cmd == "magic" and performing and own and prep >= 0.35
		if own and (phase == "attack" or melee or enemy_casting):
			var ename := str(cast.prefixes[actor.resource]) + "_attack"
			if HeroAnim.has(ename):
				var eprog := clampf(_action_age / maxf(0.1, RELEASE), 0., 1.) if melee else (
					clampf((prep - 0.35) / 0.65, 0., 1.) if enemy_casting else clampf(_action_age / 0.55, 0., 1.)
				)
				return HeroAnim.key(ename, eprog, clock)
		return ""
	var base: String = str(cast.prefixes[actor.resource]) + "_battle"
	var want := "idle"
	var progress := 0.
	if hurt > 0.:
		want = "hurt"
		progress = clampf((.36 - hurt) / .36, 0., 1.)
	elif celebration > 0.:
		want = "victory"
		progress = clampf(celebration / 1.10, 0., 1.)
	elif melee and own:
		if _action_age < RELEASE:
			want = "attack"
			progress = clampf(_action_age / RELEASE, 0., 1.)
		else:
			want = "idle"
	elif phase == "windup" and own:
		if cmd in ["item", "throw"]:
			want = "item"
		elif cmd in ["magic", "coop"]:
			want = "magic"
		else:
			want = "attack"
		progress = 0.
	elif phase == "magic" and own:
		want = "magic"
		progress = clampf(prep, 0., 1.)
	elif phase == "defend" and own:
		want = "defend"
		progress = clampf(_action_age / .55, 0., 1.)
	elif phase == "item" and own:
		want = "item"
		progress = clampf(_action_age / .75, 0., 1.)
	else:
		# Never drop back to low-res static hero sprites during transitional phases.
		want = "idle"
	var name_ := base + "_" + want
	if not HeroAnim.has(name_):
		name_ = base + "_idle"
	if not HeroAnim.has(name_):
		return ""
	return HeroAnim.key(name_, progress, clock + float(actor.get_index()) * .37)


func _unit(resource: String) -> float:
	if not _units.has(resource):
		var idle := cast.key(resource,2,0,"idle")
		if not _art.has(idle):
			_art[idle] = cast.texture(idle).get_image().get_used_rect()
		var box: Rect2i = _art[idle]
		var is_big := Balance.BOSS_HP.has(resource) or resource in VISUAL_BOSSES
		var max_h := 2.75 if is_big else 1.49
		var max_w := 3.10 if is_big else 1.74
		_units[resource] = minf(.026,minf(max_h / box.size.y, max_w / box.size.x))
	return _units[resource]


## Single authoritative visual height in world metres for a fighter across all states.
func _target_height(resource: String) -> float:
	if not _target_heights.has(resource):
		var idle := cast.key(resource, 2, 0, "idle")
		if not _art.has(idle):
			_art[idle] = cast.texture(idle).get_image().get_used_rect()
		var box: Rect2i = _art[idle]
		_target_heights[resource] = float(box.size.y) * _unit(resource)
	return _target_heights[resource]


const STEP := .085
const CONTACT := STEP * 5.
const RELEASE := CONTACT + STEP
const HOME := RELEASE + STEP * 5.


func _approach(origin: Vector3, targets: Array, resource: String, age: float) -> Vector3:
	if age >= HOME or targets.is_empty():
		return origin
	# Sweep weapons address the middle of the formation only once.
	var at := Vector3.ZERO
	for pos: Vector3 in targets:
		at += pos
	at /= targets.size()
	var frame := cast.key(resource,2,1,"attack")
	if not _art.has(frame):
		_art[frame] = cast.texture(frame).get_image().get_used_rect()
	var rect: Rect2i = _art[frame]
	var width := rect.size.x * _unit(resource)
	var reach := width * .63 + .16 if resource.begins_with("3:1:") else maxf(.85,width*.5+.4)
	var stop := at + Vector3.RIGHT * signf(origin.x-at.x) * reach
	# Keep the weapon in contact during the damage cue. Return within
	# the existing recovery interval, before the next actor can move.
	if age >= RELEASE:
		return stop.lerp(origin,smoothstep(RELEASE,HOME,age))
	return origin.lerp(stop,clampf(age / (2.0*STEP),0.,1.))


func _perform(combat: Dictionary) -> void:
	var a: Dictionary = _active_action.get("action", {})
	var cmd: String = a.get("command", "")
	var key := _fighter_id(a.get("side", "party"), a.get("actor", -1))
	var targets := _aim(a)
	var origin: Vector3 = _spots.get(key, Vector3.ZERO)
	var melee := cmd == "attack"
	var n := Timing.index(a,session.content)
	var spell := Timing.spell_key(a)
	var has_flip := n > 0 and FMJFlipbookFx.has(n)
	var cast_dur := Timing.hd_cast_time(n, spell) if has_flip else Timing.cast_time(n, spell)
	var impact_dur := Timing.hd_impact(n, spell) if has_flip else Timing.impact(n, spell)
	var performing := n > 0 and _action_age < impact_dur
	var prep: float = _active_action.get("prep_phase", _action_age / maxf(0.01, cast_dur))
	# Trigger hero pixel cut-in banner on major magic / coop cast release (pure presentation).
	if not a.is_empty() and cmd in ["magic", "coop"] and a.get("side", "") == "party":
		var action_sig := "%d:%s:%s:%s" % [_battle_presented_round, str(a.get("actor", -1)), cmd, str(a.get("resource_id", ""))]
		if action_sig != _cutin_last_action_id and _action_age < maxf(0.25, cast_dur):
			_cutin_last_action_id = action_sig
			var caster_row: Dictionary = combat.party[int(a.actor)]
			var skill_label := "合击"
			if cmd == "magic":
				var mrec: Dictionary = session.content.magics.get(a.get("resource_id", ""), {})
				skill_label = str(mrec.get("name", "术法"))
			_trigger_cutin(str(caster_row.id), str(caster_row.name), skill_label)

	# Rock-steady fixed battle camera (zero idle sway, orbit, zoom, or shake wobble).
	_cam_focus = Vector3(0.0, 0.12, 0.15)
	_cam_yaw = 0.0
	_cam_tilt = 32.0
	_cam_zoom = 19.5
	var dof_dist := 32.0
	var viewport := get_viewport_rect().size
	var ratio := maxf(1., 1.77778 * viewport.y / viewport.x)
	arena.camera.fov = rad_to_deg(2. * atan(tan(deg_to_rad(_cam_zoom * .5)) * ratio))
	arena.track(_cam_focus, _cam_tilt, _cam_yaw)
	if arena.camera.attributes:
		arena.camera.attributes.dof_blur_far_distance = dof_dist
		arena.camera.attributes.dof_blur_amount = 0.088
	# Keep HUD nameplates/HP bars locked cleanly to the battle camera projection.
	queue_redraw()
	var axes := arena.camera.basis
	fx.begin(axes)
	if melee and a.get("side", "") == "party" and not targets.is_empty() and _action_age >= 2.3 * STEP and _action_age <= RELEASE:
		fx.melee_chop(targets[0], clampf((_action_age - 2.3 * STEP) / (RELEASE - 2.3 * STEP), 0.0, 1.0))
	for id in fighters:
		var hero: bool = id.begins_with("party")
		var actor: Puppet = fighters[id]
		var p: Vector3 = _spots[id]
		var phase := "idle"
		var cast_step := -1
		var jump := 0.
		var sign_x := -1. if hero else 1.
		var pulse := sin(clock * 3.1 + actor.get_index())
		var lean := .018 * pulse
		var crouch := -.019 * pulse
		var state: Dictionary = _statuses[id]
		if state.has("poison"):
			lean += sign_x * .097
			crouch += .07
		if state.has("sleep"):
			crouch += .12 + .05 * pulse
			lean += sign_x * (.14 + .073 * pulse)
		if state.has("confusion"):
			lean += sin(clock * 6.) * .19
		if cmd == "coop" and hero and performing and not _down.has(id):
			var slot := int(id.get_slice(":",1))
			var joint := Timing.coop_pose(a.actor,slot,prep)
			lean = 0.
			crouch = 0.
			# Map the original 98,46 centre to the left HD formation, at ground level.
			p = Vector3(-3.55 + (98-joint.x)*.103,0.,(joint.y-46)*.22)
			if joint.z:
				cast_step = 2 if joint.z == 5 else 4
				phase = "defend" if joint.z == 5 and actor.resource != "3:1:1" else "magic"
		elif key == id and cmd != "coop":
			var age := _action_age
			phase = cmd
			if melee:
				p = _approach(origin,targets,actor.resource,age)
				lean = 0.
				crouch = 0.
				var frame := int(age / STEP)
				if age >= RELEASE or frame == 0:
					phase = "idle"
				elif frame < 3:
					phase = "windup" if hero else "idle"
			if n:
				lean = 0.
				crouch = 0.
				phase = "idle"
				if performing:
					if cmd == "magic":
						if hero:
							# 1.3 redraws short casts with party mask 7 at 0x28648.
							# In HD keep the team present and hold the last original
							# pose (5 on a short cast, 7 otherwise) until impact.
							cast_step = Timing.party_cast_step(n,prep)
							p += Vector3(.085,0.,-.043) if cast_step==0 else Vector3(.17,0.,-.128)
							if cast_step >= 2:
								var prepare := actor.resource != "3:1:1" and cast_step == 2 and n <= 200
								phase = "defend" if prepare else "magic"
						else:
							var sheet := int(session.content.actors[actor.resource].battle_sprite_index)
							cast_step = Timing.enemy_cast_step(sheet,prep)
							p += Vector3(-.085,0.,.085) * (mini(cast_step,2) - 1)
							# The two-frame sheets reserve pose 1 for physical attacks.
							phase = str(Timing.enemy_cast_pose(sheet,cast_step))
					elif hero:
						if age < .2:
							phase = "windup"
						elif age < .35:
							phase = "item"
						else:
							phase = "magic"
					else:
						p += Vector3(-.085,0.,.085)
			elif cmd == "defend":
				# Dedicated defence art, without a second spell effect.
				lean = 0.
				crouch = 0.
		actor.body.flip_h = _escape > 0. and hero and not _down.has(id)
		if actor.body.flip_h:
			# The party withdraws on the ground. Preserve the lane and scale.
			p.x -= 9.6 * clampf(_escape / .42, 0., 1.)
			lean = 0.
			crouch = 0.
			phase = "idle"
		elif hero and celebration > 0. and celebration < 1.10:
			var victory := clampf((celebration - .06 * (actor.get_index() % 3)) / .78, 0., 1.)
			jump = sin(victory * PI) * .28
			phase = "windup" if victory < .58 else "idle"
		var hurt: float = _hurt.get(id, 0.)
		if hurt > 0.:
			phase = "hurt"
			if n == Timing.FLYING_SWORD and _active_action.applied:
				var facing := 1.
				var elapsed := .36-hurt
				var recoil := 1.-smoothstep(.02,.36,elapsed)
				p += axes.x*(facing*.21*recoil)
				fx.sword_hit(_spots[id],facing,elapsed)
			elif not hero:
				p += Vector3(.095,0.,.095)
		var alpha := 1.
		if _down.has(id):
			phase = "down"
			# Allies remain targetable. Below the ink cutout threshold even
			# the opaque pixels of the down pose disappeared.
			alpha = .84 if hero else 1. - smoothstep(.14, .62, _down[id])
		actor.position = p
		var pose_index := int(clock*4.)
		if not hero:
			# On two-frame enemies _1 is the strike, not an idle alternate.
			# Keep the ambient clock for sets with a separate attack pose.
			var prefix: String = cast.prefixes[actor.resource]
			if (melee and key == id) or not cast.catalog.artwork.has(prefix + "_attack"):
				pose_index = 1 if phase == "attack" else 0
		actor.frame_key = cast.key(actor.resource, 2, pose_index, phase)
		# Remastered action strips replace the single-pose art while keeping frame_key semantics.
		actor.art_key = _strip_key(id, hero, actor, phase, melee, key == id, prep, hurt, cmd, performing)
		var art_key: String = actor.art_key if not actor.art_key.is_empty() else actor.frame_key
		var tex := cast.texture(art_key)
		if tex == null and not actor.art_key.is_empty():
			actor.art_key = ""
			art_key = actor.frame_key
			tex = cast.texture(art_key)
		if tex == null:
			continue
		if not _art.has(art_key):
			_art[art_key] = tex.get_image().get_used_rect()
		var used: Rect2i = _art[art_key]
		var unit := _unit(actor.resource)
		var target_h := _target_height(actor.resource)
		var sheet_id := ""
		var frame_idx := -1
		if not actor.art_key.is_empty():
			var parts := actor.art_key.rsplit("_s", true, 1)
			sheet_id = parts[0]
			frame_idx = int(parts[1])
			if HeroAnim.has(sheet_id):
				var ref_h := HeroAnim.ref_height_px(sheet_id)
				if ref_h > 0.0:
					unit = target_h / ref_h
				else:
					unit *= HeroAnim.scale(sheet_id)
		elif phase != "down" and used.size.y > 0:
			# Guard any rare non-down static fallback (e.g. mixed-resolution art) against size jumps.
			unit = target_h / float(used.size.y)
		if cast.lift_pixels.has(actor.frame_key):
			jump = cast.lift_pixels[actor.frame_key] * unit
		actor.set_frame(tex, axes, unit)
		actor.body.offset = Vector2(
			tex.get_width() * .5 - used.get_center().x, used.end.y - tex.get_height() * .5
		)
		if hero and phase == "attack" and actor.art_key.is_empty():
			# Align the fighter with the shadow, not the sword tip.
			actor.body.offset.x += used.size.x * .13
		actor.body.position.y = jump + .014
		actor.body.basis = axes.rotated(axes.z,0. if melee or hurt > 0. else lean).scaled_local(
			Vector3(1. + crouch * .37, 1. - crouch, 1.)
		)
		actor.body.alpha_cut = (
			SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS if alpha >= 1. else SpriteBase3D.ALPHA_CUT_DISABLED
		)
		actor.body.modulate = Color(1., 1., 1., alpha)
		actor.body.shaded = false
		cast.dress(actor)
		actor.figure.battle(jump,actor.body.flip_h,alpha)
		if melee and key == id and _action_age > STEP and _action_age < HOME:
			# Smoothly blend the strike-depth nudge so melee lunge/contact/return stay continuous.
			var nudge_w := smoothstep(2.0 * STEP, 3.2 * STEP, _action_age) * (1.0 - smoothstep(RELEASE - 0.5 * STEP, RELEASE + 0.6 * STEP, _action_age))
			if nudge_w > 0.001:
				var mesh := actor.figure.relief
				var eye := arena.camera.global_position
				var depth := maxf(1.0, -arena.camera.to_local(actor.global_position).z)
				var ratio_ := (.36 / depth) * nudge_w
				mesh.global_position = mesh.global_position.lerp(eye, ratio_)
				mesh.scale *= 1. - ratio_
		if hero:
			_update_weapon(actor, sheet_id, frame_idx, combat.party[int(id.get_slice(":", 1))])
		var seal := Vector2.ZERO
		if cast_step >= 2 and actor.frame_key == "hero_battle_magic":
			# Pose 5 joins the hands, 6 raises them, 7 points at the target.
			if cast_step == 2:
				seal = Vector2.RIGHT
			elif cast_step == 3:
				seal = Vector2.ONE
		actor.figure.ink.set_shader_parameter("sword_seal",seal)
		actor.figure.ink.set_shader_parameter("hit_gain",1.65 if hurt > .05 else 1.)
		if not arena.profile.is_empty():
			var is_dark_b := arena.biome in ["cave", "hall", "pier"] or bool(arena.profile[6])
			var is_boss_b := Balance.BOSS_HP.has(actor.resource) or actor.resource in VISUAL_BOSSES
			var amb_b := Color(arena.profile[0]).lerp(Color(arena.profile[2]), 0.42)
			actor.figure.ink.set_shader_parameter("env_tint", amb_b if not is_boss_b else Color("ffe2b2").lerp(amb_b, 0.32))
			actor.figure.ink.set_shader_parameter("env_mix", 0.12 if is_boss_b else (0.14 if is_dark_b else 0.09))
			actor.figure.ink.set_shader_parameter("self_lit", 0.56 if is_boss_b else (0.40 if is_dark_b else 0.34))
			actor.figure.ink.set_shader_parameter("rim_light", 0.34 if is_boss_b else (0.28 if is_dark_b else 0.16))
		actor.lift(jump, alpha, 1.33)
		if actor.visible and alpha > .5:
			for status in _statuses[id]:
				fx.aura(p, status, clock, used.size.y * unit)
			if Balance.BOSS_HP.has(actor.resource):
				fx.boss(p, clock)
		if (not presentation_busy() and combat.phase == "select" and id == _fighter_id("party",selecting)
				and alpha > .5 and not battle_overlay.has_node("BattleSelection")):
			fx.select(p,clock)
	if n and performing and _action_age >= cast_dur:
		var progress: float = _active_action.get("render_phase", Timing.hd_phase(n, _action_age, spell) if has_flip else Timing.phase(n, _action_age, spell))
		fx.action(FX.style(a,session.content),origin,targets,progress,cmd,n,a.resource_id if cmd in ["magic","coop"] else "")
	fx.finish()


func _draw_text(value: String, at: Vector2, pixels: int, tint: Color, centered := false) -> void:
	var face: Font = Binding.BODY if pixels <= 16 else Binding.SERIF
	if centered:
		at.x -= face.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x * .5
	draw_string_outline(face, at.round(), value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, 4, Color(.033, .044, .095, .97*tint.a))
	draw_string(face, at.round(), value, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, tint)


func _plate(id: String) -> Rect2:
	var actor: Puppet = fighters[id]
	var camera := arena.camera
	var foot := camera.unproject_position(actor.position)
	var k_art: String = actor.art_key if (not actor.art_key.is_empty() and _art.has(actor.art_key)) else actor.frame_key
	var used: Rect2i = _art.get(k_art, Rect2i(0, 0, 128, 128))
	var top := camera.unproject_position(actor.position+camera.basis.y*used.size.y*actor.body.pixel_size)
	var w := maxf(108.*scale.x,(foot.y-top.y)*.87)
	return Rect2(foot.x-w*.5,top.y-8.*scale.y,w,foot.y-top.y+46.*scale.y)


func pick_slot(side: String, slots: Array, point: Vector2) -> int:
	if not arena:
		return -1
	var closest := -1
	var distance := INF
	for i in slots:
		var box := _plate(_fighter_id(side,i))
		var d := box.get_center().distance_to(point)
		if box.has_point(point) and d < distance:
			closest = i
			distance = d
	return closest


func _combat_hud(combat: Dictionary) -> void:
	if not arena or battle_overlay.has_node("InventoryBrowser") or battle_overlay.has_node("BattleStatus") or battle_overlay.has_node("BattleResult") or _cutin_timer > 0.0:
		return
	var picker := battle_overlay.get_node_or_null("BattleSelection") as SelectionPanel
	var vp := get_viewport_rect().size
	var full := Rect2(-position / scale, vp / scale)
	var a: Dictionary = _active_action.get("action", {})
	var busy := presentation_busy()
	var resolving: Array = []
	if a.get("command","") in ["attack","magic","coop","item","throw"] and not _active_action.get("applied",false):
		resolving = _aim(a)
	var center := to_local(vp * .5).x
	var left := full.position.x + 18
	var top := full.position.y + 16
	var loc := str(arena.builder.record.name)
	var round_text := "第 %d 回合" % battle_display_round()
	var loc_w := Binding.SERIF.get_string_size(loc, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var round_w := Binding.BODY.get_string_size(round_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var heading_w := loc_w+round_w+46.
	var heading := Binding.box(Color("101427dc"))
	heading.shadow_color = Color("10142769")
	heading.shadow_size = 12
	draw_style_box(heading,Rect2(left,top,heading_w,40))
	_draw_text(loc,Vector2(left+13,top+27),18,Binding.LIGHT)
	_draw_text(round_text,Vector2(left+loc_w+33,top+26),15,Color("c6dbea"))


	if not a.is_empty():
		var title: String = {"attack": "攻击", "defend": "防御", "flee": "逃跑"}.get(a.command, "")
		if a.command == "attack" and _aim(a).size() > 1:
			title = "全体攻击"
		if a.resource_id != "":
			title = (
				session
				. content
				. magics
				. get(a.resource_id, session.content.goods.get(a.resource_id, {}))
				. get("name", "")
			)
		if a.command == "coop":
			title = "合击" if title.is_empty() else "合击 · " + title
		var caption := SelectionPanel.fighter_name(combat[a.side],a.actor) + "   " + title
		var max_half := maxf(140., center - (left + heading_w + 14.))
		var half := clampf(
			Binding.SERIF.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x * .5 + 32.,
			140.,
			max_half
		)
		var banner := Rect2(center - half, top - 1, half * 2., 46)
		draw_style_box(heading, banner)
		var fill := banner.size.x * clampf(_action_age / Timing.duration(Timing.index(a,session.content),Timing.spell_key(a)),0.,1.)
		draw_rect(Rect2(banner.position.x, banner.end.y - 2, fill, 2.), GOLD)
		_draw_text(caption, Vector2(center, top + 29), 20, GOLD, true)
	var safe_bottom := full.end.y - 14.
	var cmd_panel := battle_overlay.get_node_or_null("BattleCommands") as Control
	if cmd_panel and cmd_panel.visible:
		safe_bottom = minf(safe_bottom, cmd_panel.position.y - 19.)
	elif picker and picker.visible:
		safe_bottom = minf(safe_bottom, picker.BAR.position.y - 19.)
	for id in fighters:
		var actor: Puppet = fighters[id]
		if not actor.visible:
			continue
		var side: String = id.get_slice(":", 0)
		var n := int(id.get_slice(":", 1))
		var f: Dictionary = combat[side][n]
		var hero := side == "party"
		var foot := to_local(arena.camera.unproject_position(actor.position))
		foot.y = minf(foot.y, safe_bottom - 44.)
		var r := float(_battle_hp[id]) / maxf(f.max_hp, 1.)
		var mana := _mana_fraction(id,f.max_mp)
		var available: bool = picker and side==picker.side and n in picker.eligible
		var choosing: bool = not busy and combat.phase == "select" and (r>0. or available)
		var marked: bool = picker.marked(side,n) if picker else (cmd_panel and cmd_panel.visible and cmd_panel.get_meta("targeting",false) and not hero and (attack_all or n==target))
		var previewed: bool = picker != null and picker.previewed(side, n)
		var accent := SelectionPanel.ALLY if hero else SelectionPanel.ENEMY
		var draining: bool = drain.tracks[id].rim > r or drain.tracks[id + "mp"].rim > mana
		if (choosing or draining) and actor.body.modulate.a > .1:
			draw_rect(Rect2(foot + Vector2(-46, 4), Vector2(92, 13 if hero else 9)), INK)
			drain.bar(
				self,
				Rect2(foot + Vector2(-44, 6), Vector2(88, 4)),
				id,
				r,
				Color("8ae2b9" if hero else "fc9275")
			)
			if hero:
				drain.bar(
					self,
					Rect2(foot + Vector2(-44, 11), Vector2(88, 3)),
					id + "mp",
					mana,
					Color("78c9ec")
				)
		var aimed: bool = _spots[id] in resolving
		if choosing or aimed:
			if aimed:
				marked = true
			var fname := SelectionPanel.fighter_name(combat[side], n)
			var name_w := Binding.BODY.get_string_size(fname, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			var plate_w := clampf(name_w+19.,58.,160.)
			var plate := Binding.box(Color("101427ec") if (marked or previewed) else Color("10142772"))
			plate.shadow_size = 5
			plate.shadow_color = Color("10142767")
			draw_style_box(plate,Rect2(foot+Vector2(-plate_w*.5,18),Vector2(plate_w,25)))
			if marked or previewed:
				var cursor := to_local(_plate(id).position) + Vector2(_plate(id).size.x*.5/scale.x,-6.-sin(clock*4.)*2.)
				var arrow := PackedVector2Array([cursor+Vector2(-11,-10),cursor+Vector2(0,-6),
					cursor+Vector2(11,-10),cursor+Vector2(0,3),cursor+Vector2(-11,-10)])
				draw_colored_polygon(arrow,accent)
				draw_polyline(arrow,Color("122626"),1.5,true)
			_draw_text(fname, foot + Vector2(0, 37), 16, accent if (marked or previewed) else Color("fff3db"), true)
		var i := 0
		for status in _statuses[id]:
			var at := foot + Vector2(-56 if hero else 56, -91 + i * 25)
			draw_circle(at, 11.8, INK)
			draw_arc(at, 11., 0., TAU, 22, FX.TONES[FX.AURA[status]], 1.6, true)
			_draw_text(FX.STATUS[status], at + Vector2(0, 5), 14, Color.WHITE, true)
			i += 1
	var rows := {}
	var placed_floaters: Array[Rect2] = []
	for hit in _battle_floaters:
		var at := to_local(arena.camera.unproject_position(fighters[hit.key].position))
		var y: float = at.y - 132. - hit.age * 49. - rows.get(hit.key, 0) * 29
		var tint: Color = hit.color
		tint.a = 1. - smoothstep(.48, .83, hit.age)
		var size := 26
		var width := _font.get_string_size(hit.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var pos := Vector2(at.x - width * .5, maxf(y, top + 58.)).round()
		var frect := Rect2(pos.x - 4., pos.y - size, width + 8., size + 4.)
		for prev in placed_floaters:
			if frect.intersects(prev):
				pos.y = maxf(top + 58., prev.position.y - 4.)
				frect.position.y = pos.y - size
		placed_floaters.append(frect)
		draw_string_outline(
			_font,
			pos,
			hit.text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			size,
			9,
			Color(.07, .08, .089, .94 * tint.a)
		)
		draw_string(_font, pos, hit.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, tint)
		rows[hit.key] = rows.get(hit.key, 0) + 1
	if _entrance > 0.:
		draw_rect(full, Color(.024, .044, .051, smoothstep(.0, .44, _entrance) * .82))
