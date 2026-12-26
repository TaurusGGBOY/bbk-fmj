extends RefCounted
## Native turn-based combat resolution for FMJ HD-2D remake.
## Rule evidence and unresolved reverse-engineering details: docs/chapter1/combat.md.

const FORMAT := 1
const LEGACY_RULESET := "bbk-a100-candidate-v1"
const V2_RULESET := "bbk-a100-candidate-v2"
const RULESET := "bbk-a100-candidate-v3"
# P1, 02:28–02:50 and 04:12–04:26. Only these two player attacks have
# repeated full and/or finishing hits to compare with the catalog.
const BASE_DAMAGE_SPELLS := ["4:1:1", "4:1:8"]  # 飞剑斩, 降魔符法
const RULE_SOURCE := "erduoniba/baye-fmj-app@60c41ea2d9932b295833ece7004394497610596a:Fmj/fmj_c_engine/engine.c"
const STATUS_BITS := {"poison": 8, "confusion": 4, "seal": 2, "sleep": 1}
const STAT_KEYS := ["max_hp", "max_mp", "attack", "defense", "speed", "lingli", "luck"]
const PURPLE_CROWN := "6:1:6"

var _catalog: Dictionary = {}
var _options: Dictionary = {}
var _state: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _events: Array = []
var _error := ""
## Transient trainer switches & multipliers passed from ChapterSession (never serialized).
var trainer := {}

func configure(catalog: Dictionary, options: Dictionary = {}) -> void:
	_catalog = catalog.duplicate(true)
	_options = options.duplicate(true)

func _valid_enemy_slots(options: Dictionary, count: int) -> bool:
	if not options.has("enemy_source_slots"): return true
	var slots: Variant = options.enemy_source_slots
	if not slots is Array or slots.size() != count: return false
	var previous := -1
	for slot in slots:
		if not _saved_integer(slot, previous + 1, 2): return false
		previous = int(slot)
	return true

func _enemy_slot(index: int) -> int:
	return int(_options.enemy_source_slots[index]) if _options.has("enemy_source_slots") else index

func _enemy_index(source: int) -> int:
	if not _options.has("enemy_source_slots"): return source
	for i in _options.enemy_source_slots.size():
		if _enemy_slot(i) == source: return i
	return -1

func begin(party: Array, enemies: Array, rng_seed: int) -> Dictionary:
	if not _valid_enemy_slots(_options, enemies.size()):
		return _failure("Invalid source enemy slots")
	if party.is_empty() or enemies.is_empty() or party.size() > 3 or enemies.size() > 3:
		return _failure("Combat requires 1–3 party members and 1–3 enemies")
	var p: Array = []
	var e: Array = []
	for side in [party, enemies]:
		for input in side:
			if not input is Dictionary:
				return _failure("Fighter must be a Dictionary")
			for key in ["id", "name", "hp", "max_hp", "mp", "max_mp", "attack", "defense", "speed", "luck", "lingli", "level"]:
				if not input.has(key):
					return _failure("Fighter %s missing source field %s" % [input.get("id", "?"), key])
			if int(input.hp) < 0 or int(input.hp) > int(input.max_hp) or int(input.mp) < 0 or int(input.mp) > int(input.max_mp):
				return _failure("Fighter HP/MP outside source limits")
	for input in party:
		p.append(_fighter(input, "party", p.size()))
	for input in enemies:
		e.append(_fighter(input, "enemies", e.size()))
	if _living(p).is_empty() or _living(e).is_empty():
		return _failure("Both sides must contain a living fighter")
	_rng.seed = rng_seed
	_state = {"version": FORMAT, "ruleset": RULESET, "rules_source": RULE_SOURCE,
		"rules_verified_original": false, "enemy_rules": 1, "physical_rules": 1, "growth_rules": 1, "firmware_rules": 1, "party": p, "enemies": e, "round": 0,
		"phase": "select", "pending": [], "rewards": {"money": 0, "experience": 0, "goods": {}},
		"inventory": _options.get("inventory", {}).duplicate(true),
		"options": _options.duplicate(true), "rng_seed": str(rng_seed), "rng_state": str(_rng.state),
		"resolved_actions": 0, "outcome": "", "event_rounds_seen": [], "drops": {}}
	_events = [{"type": "battle_started", "round": 0, "party_count": p.size(), "enemy_count": e.size()}]
	_error = ""
	_check_round_events()
	return _result()

func snapshot() -> Dictionary:
	if not _state.is_empty():
		_state.rng_state = str(_rng.state)
	return _plain(_state)

func restore(saved: Dictionary) -> Dictionary:
	var problem := _validate_saved_combat(saved)
	if not problem.is_empty():
		return _failure(problem)
	_state = _plain(saved)
	_options = _state.options.duplicate(true)
	_rng.seed = int(str(saved.rng_seed))
	_rng.state = int(str(saved.rng_state))
	_events = []
	_error = ""
	return _result()

func action(command: Dictionary) -> Dictionary:
	if _state.is_empty():
		return _failure("Combat has not begun")
	if _state.phase == "finished":
		return _failure("Combat is already finished; rewards cannot be claimed twice")
	var before := snapshot()
	_events = []
	_error = ""
	if _state.phase == "event":
		if command.get("type") != "resume_event":
			return _failure("A source battle event must be resolved before selecting an action")
		_state.phase = "select"
		return _result()
	var actor_index := int(command.get("actor", _next_actor()))
	if actor_index != _next_actor():
		return _failure("Select the next living party member's action")
	if command.get("type") == "back":
		# $1c16e returns to the previous selectable party member. Forced
		# turns in between have only placeholders, never a player choice.
		var previous := _previous_choice()
		if previous < 0:
			return _failure("No previous party command")
		_state.pending.resize(previous)
		_events.append({"type": "action_cancelled", "actor": _next_actor()})
		return _result()
	if command.get("type") == "coop":
		var actor: Dictionary = _state.party[actor_index]
		if not _can_cooperate(actor):
			return _failure("Cooperation requires two living allies and an able initiator")
		var spell_id := _coop_spell(actor)
		var all := _coop_group(actor, spell_id)
		var target := _next_living(_state.enemies, 0)
		if not all and _living(_state.enemies).size() > 1 and not command.has("target"):
			return _failure("Select an enemy for cooperation")
		if not all and command.has("target"):
			if not _saved_integer(command.target, 0, _state.enemies.size() - 1) or int(_state.enemies[int(command.target)].hp) <= 0:
				return _failure("Invalid cooperation target")
			target = int(command.target)
		# 03 / 04 replace the entire unspent prefix. $AA slots still
		# participate in turn order, poison, confusion and renewal.
		_state.pending.clear()
		for slot in _living(_state.party):
			if slot == actor_index:
				_queue_action({"type": "coop", "actor": slot, "side": "party",
					"magic_id": spell_id, "target_all": all, "target": target})
			else:
				_state.pending.append({"type": "assist", "actor": slot, "side": "party"})
	elif command.get("type") == "surround":
		# The group command replaces the whole unspent prefix. Queue ordinary
		# attacks so status, equipment reach and retargeting use normal resolution.
		var target := _next_living(_state.enemies, 0)
		_state.pending.clear()
		for slot in _living(_state.party):
			_queue_action({"type": "attack", "actor": slot, "side": "party", "target": target})
	else:
		var selected := command.duplicate(true)
		selected.actor = actor_index
		selected.side = "party"
		var validation := _validate_command(selected)
		if not validation.is_empty():
			return _failure(validation)
		_queue_action(selected)
	if _next_actor() < 0:
		_resolve_round()
	if not _error.is_empty():
		var problem := _error
		restore(before)
		return _failure(problem)
	return _result()

func _queue_action(selected: Dictionary) -> void:
	_state.pending.append(selected)
	_events.append({"type": "action_selected", "actor": selected.actor, "command": selected.duplicate(true)})

## Validate a checkpoint without assigning it to the live driver or drawing RNG values.
func _validate_saved_combat(saved: Dictionary) -> String:
	if not _saved_json(saved):
		return "Combat checkpoint is not finite JSON data"
	if not _saved_integer(saved.get("version"), FORMAT, FORMAT) or saved.get("ruleset") not in [LEGACY_RULESET, V2_RULESET, RULESET] or saved.get("rules_source") != RULE_SOURCE or saved.get("rules_verified_original") != false:
		return "Unsupported combat save version or ruleset"
	if saved.has("enemy_rules") and not _saved_integer(saved.enemy_rules, 1, 1):
		return "Unknown enemy rules"
	if saved.has("physical_rules") and not _saved_integer(saved.physical_rules, 1, 1):
		return "Unknown physical rules"
	if saved.has("pending_empty_drops") and not _saved_integer(saved.pending_empty_drops, 0, 3):
		return "Invalid pending empty drop count"
	if saved.has("growth_rules") and not _saved_integer(saved.growth_rules, 1, 1):
		return "Unknown growth rules"
	if saved.has("firmware_rules") and not _saved_integer(saved.firmware_rules, 1, 1):
		return "Unknown firmware rules"
	for key in ["party", "enemies", "pending", "event_rounds_seen"]:
		if not saved.get(key) is Array: return "Malformed combat array: " + key
	for key in ["options", "inventory", "drops", "rewards"]:
		if not saved.get(key) is Dictionary: return "Malformed combat dictionary: " + key
	for key in ["round", "resolved_actions"]:
		if not _saved_integer(saved.get(key)): return "Invalid combat counter: " + key
	for key in ["rng_seed", "rng_state"]:
		var value: Variant = saved.get(key)
		if not value is String or not value.is_valid_int() or str(int(value)) != value:
			return "Invalid saved combat random state"
	if saved.get("phase") not in ["select", "event", "finished"] or not saved.get("outcome") is String:
		return "Malformed combat phase"
	for side in ["party", "enemies"]:
		if saved[side].is_empty() or saved[side].size() > 3: return "Combat side must have 1–3 fighters"
		for slot in saved[side].size():
			var fighter: Variant = saved[side][slot]
			var problem := _validate_saved_fighter(fighter, side, slot)
			if not problem.is_empty(): return problem
			if fighter.has("joint_overflow") and saved.phase == "finished":
				return "Cooperation MP cannot leave combat"
	for key in ["inventory", "drops"]:
		var problem := _validate_saved_goods(saved[key])
		if not problem.is_empty(): return problem
	var rewards: Dictionary = saved.rewards
	if not _saved_integer(rewards.get("money")) or not _saved_integer(rewards.get("experience")) or not rewards.get("goods") is Dictionary:
		return "Malformed combat reward record"
	var goods_problem := _validate_saved_goods(rewards.goods)
	if not goods_problem.is_empty(): return goods_problem
	var options: Dictionary = saved.options
	if not _valid_enemy_slots(options, saved.enemies.size()): return "Invalid saved enemy slots"
	if options.has("inventory"):
		if not options.inventory is Dictionary: return "Malformed initial inventory"
		var problem := _validate_saved_goods(options.inventory)
		if not problem.is_empty(): return problem
	if options.has("dodge_enabled") and not options.dodge_enabled is bool: return "Malformed dodge option"
	if options.has("scene_slot_one") and not options.scene_slot_one is bool: return "Malformed scene slot flag"
	if options.has("random_fight") and not options.random_fight is bool: return "Malformed random battle option"
	if options.has("max_rounds") and not _saved_integer(options.max_rounds): return "Malformed round limit"
	if options.has("leader_slot") and not _saved_integer(options.leader_slot, 0, saved.party.size() - 1): return "Invalid party leader slot"
	var round_events: Variant = options.get("round_events", [])
	if not round_events is Array: return "Malformed battle event table"
	var possible_events: Array = []
	var current_event := false
	for event in round_events:
		if not event is Dictionary or not _saved_integer(event.get("round")) or not _saved_integer(event.get("event_id"), 0, 255): return "Invalid source battle event"
		possible_events.append(str(int(event.event_id)))
		if int(event.round) == int(saved.round) and str(int(event.event_id)) in saved.event_rounds_seen: current_event = true
	var seen: Array = []
	for event in saved.event_rounds_seen:
		if not event is String or event not in possible_events or event in seen: return "Invalid completed battle event"
		seen.append(event)
	if options.has("balance_version") and not _saved_integer(options.balance_version,1,1): return "Unknown balance version"
	var living_party := _living(saved.party)
	var living_enemies := _living(saved.enemies)
	if saved.phase == "finished":
		if not saved.pending.is_empty() or saved.outcome not in ["won", "lost", "fled", "timeout"]: return "Invalid finished battle"
		if saved.outcome == "won":
			if not living_enemies.is_empty() or living_party.is_empty(): return "Victory conflicts with surviving fighters"
			var money := 0
			var experience := 0
			for enemy in saved.enemies:
				money += int(enemy.get("reward_money", 0))
				experience += int(enemy.get("reward_exp", 0))
			if int(rewards.money) != money or int(rewards.experience) != experience or rewards.goods != saved.drops: return "Victory reward record conflicts with resolved enemies"
		elif saved.outcome == "lost" and (not living_party.is_empty() or living_enemies.is_empty()): return "Defeat conflicts with surviving fighters"
		elif saved.outcome == "fled" and not bool(options.get("random_fight", false)): return "A scripted battle cannot have fled"
		elif saved.outcome == "timeout" and int(options.get("max_rounds", 0)) <= 0: return "Battle timeout requires a round limit"
	else:
		if not saved.outcome.is_empty() or living_party.is_empty() or living_enemies.is_empty(): return "Unfinished battle has invalid outcome or empty living side"
		if saved.phase == "event" and (not saved.pending.is_empty() or not current_event): return "Battle event pause has no current source event"
	if saved.outcome != "won" and (int(rewards.money) != 0 or int(rewards.experience) != 0 or not rewards.goods.is_empty()): return "Unwon battle cannot contain claimed rewards"
	if saved.phase == "select" and saved.pending.size() >= living_party.size(): return "Fully selected round cannot remain queued"
	# Reuse the real command validator against an isolated prefix queue. This validates
	# learned spells, target sides, MP, item types and reservations without resolving turns.
	var validator = get_script().new()
	validator._catalog = _catalog
	validator._state = saved.duplicate(true)
	validator._state.pending = []
	for command in saved.pending:
		if not command is Dictionary or not command.get("type") is String or command.get("side") != "party" or not _saved_integer(command.get("actor"), 0, saved.party.size() - 1): return "Malformed saved action"
		if int(command.actor) != validator._next_actor(): return "Saved actions are not the living party prefix"
		if command.has("target") and not _saved_integer(command.target, -1, 2): return "Malformed action target"
		if command.has("token") and not command.token is String: return "Malformed action token"
		for key in ["magic_id", "goods_id"]:
			if command.has(key) and not command[key] is String: return "Malformed action resource reference"
		# A legal equipment change may lower MP after this command was selected.
		# Execution already falls back to attack when MP is no longer sufficient.
		var problem: String = validator._validate_command(command, false)
		if not problem.is_empty(): return "Invalid saved action: " + problem
		validator._state.pending.append(command)
	return ""

func _validate_saved_fighter(fighter: Variant, side: String, slot: int) -> String:
	if not fighter is Dictionary: return "Malformed saved fighter"
	for key in ["id", "name"]:
		if not fighter.get(key) is String or fighter[key].is_empty(): return "Saved fighter missing " + key
	if fighter.get("side") != side or not _saved_integer(fighter.get("slot"), slot, slot): return "Saved fighter slot or side does not match its array"
	for key in ["hp", "max_hp", "mp", "max_mp", "attack", "defense"]:
		if not _saved_integer(fighter.get(key), 0, 65535): return "Invalid saved fighter word: " + key
	for key in ["speed", "luck", "lingli", "level"]:
		if not _saved_integer(fighter.get(key), 0, 255): return "Invalid saved fighter byte: " + key
	if side == "party" and int(fighter.level) < 1: return "Player growth level must start at one"
	var wrapped: bool = side == "party" and fighter.get("joint_overflow") == true and int(fighter.mp) > int(fighter.max_mp)
	if fighter.has("joint_overflow") and not wrapped: return "Invalid cooperation MP marker"
	if int(fighter.hp) > int(fighter.max_hp) or (int(fighter.mp) > int(fighter.max_mp) and not wrapped): return "Saved fighter HP/MP outside limits"
	if not _saved_integer(fighter.get("experience")) or not fighter.get("defending") is bool: return "Malformed saved fighter runtime fields"
	for key in ["reward_exp", "reward_money", "next_level_exp", "magic_learn_count"]:
		if fighter.has(key) and not _saved_integer(fighter[key]): return "Invalid fighter counter: " + key
	for key in ["hp_per_round", "mp_per_round", "immune_mask_raw", "base_immune_mask_raw", "attack_mask_raw", "attack_rounds", "status_rounds", "iq", "intelligence"]:
		if fighter.has(key) and not _saved_integer(fighter[key], 0, 255): return "Invalid fighter source byte: " + key
	if fighter.has("status_recovery_rounds") and not _saved_integer(fighter.status_recovery_rounds,0,2): return "Invalid status recovery duration"
	if not fighter.get("status") is Dictionary or not fighter.get("modifiers") is Dictionary: return "Malformed saved fighter effects"
	for effect in fighter.status:
		if effect not in STATUS_BITS or not _saved_integer(fighter.status[effect], 1, 256): return "Invalid saved status or remaining duration"
	for stat in fighter.modifiers:
		var modifier: Variant = fighter.modifiers[stat]
		if stat not in ["attack", "defense", "speed"] or not modifier is Dictionary: return "Invalid saved stat modifier"
		if not _saved_integer(modifier.get("value"), -65535, 65535) or not _saved_integer(modifier.get("rounds"), 0, 255): return "Invalid saved modifier amount or duration"
	for key in ["magic_ids", "learned_extra_magic_ids", "equipment_ids"]:
		if not fighter.has(key): continue
		if not fighter[key] is Array or (key == "equipment_ids" and fighter[key].size() != 8): return "Malformed fighter resource list"
		for id in fighter[key]:
			if not id is String: return "Invalid fighter resource identity"
			if id.is_empty() and key != "equipment_ids": return "Empty magic identity"
			var section := "goods_by_id" if key == "equipment_ids" else "magics_by_id"
			if not id.is_empty() and not _catalog.get(section, {}).is_empty() and not _catalog[section].has(id): return "Unknown fighter resource " + id
	for key in ["magic_chain", "level_chain"]:
		if not fighter.has(key): continue
		if not fighter[key] is String: return "Malformed fighter chain reference"
		var section := "magic_chains_by_id" if key == "magic_chain" else "levelup_chains_by_id"
		if not fighter[key].is_empty() and not _catalog.get(section, {}).is_empty() and not _catalog[section].has(fighter[key]): return "Unknown fighter chain " + fighter[key]
	for key in ["carry_goods_raw", "drop_goods_raw"]:
		if not fighter.has(key): continue
		if not fighter[key] is Array or fighter[key].size() != 3: return "Malformed enemy goods tuple"
		for value in fighter[key]:
			if not _saved_integer(value, 0, 255): return "Invalid enemy goods tuple value"
	if fighter.has("equipment_ids") and not _catalog.get("goods_by_id", {}).is_empty():
		var equipment_types := [6, 6, 5, 3, 7, 2, 4, 1]
		for index in 8:
			var id: String = fighter.equipment_ids[index]
			if not id.is_empty() and _resource_type(_catalog.goods_by_id[id]) != equipment_types[index]: return "Saved equipment type does not match its slot"
	return ""

func _validate_saved_goods(goods: Dictionary) -> String:
	for id in goods:
		if not id is String or id.is_empty() or not _saved_integer(goods[id]): return "Invalid saved item quantity or identity"
		if not _catalog.get("goods_by_id", {}).is_empty() and not _catalog.goods_by_id.has(id): return "Unknown saved item " + id
	return ""

static func _saved_integer(value: Variant, minimum: int = 0, maximum: int = 2147483647) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) == floor(float(value)) and value >= minimum and value <= maximum

static func _saved_json(value: Variant, depth: int = 0) -> bool:
	if depth > 32: return false
	if value is Dictionary:
		for key in value:
			if not key is String or not _saved_json(value[key], depth + 1): return false
		return true
	if value is Array:
		for item in value:
			if not _saved_json(item, depth + 1): return false
		return true
	if value is float: return is_finite(value) and absf(value) <= 9007199254740991.0
	if value is int: return value >= -9007199254740991 and value <= 9007199254740991
	return value == null or value is bool or value is String

# P6 249–262 and 372–403 s: both party members can queue the last copy of these
# weapons. A queued throw is still a claim on the item until the round resolves.
func _paired_throw(id: String) -> bool:
	return _state.ruleset == RULESET and id in ["6:7:13", "6:7:10", "6:7:23"]

func _reserved_count(id: String) -> int:
	var count := 0
	for cmd in _state.pending:
		if cmd.get("goods_id") == id:
			count += 1
	return count

func _can_queue_goods(id: String) -> bool:
	var held := int(_state.inventory.get(id, 0))
	if bool(trainer.get("infinite_items", false)):
		return held >= 1
	var reserved := _reserved_count(id)
	return held > reserved or (held == 1 and reserved == 1 and _paired_throw(id))

func available_actions(actor_index: int = -1) -> Dictionary:
	if _state.is_empty() or _state.phase != "select":
		return {}
	if actor_index < 0:
		actor_index = _next_actor()
	if actor_index < 0 or actor_index >= _state.party.size():
		return {}
	var actor: Dictionary = _state.party[actor_index]
	var magic_ids: Array = []
	for id in _known_magics(actor):
		var magic := _magic(str(id))
		var mp_ok: bool = bool(trainer.get("lock_mp", false)) or int(actor.mp) >= _cost(magic)
		if not magic.is_empty() and not _has_status(actor, "seal") and mp_ok:
			magic_ids.append(id)
	var goods_ids: Array = []
	for id in _state.inventory:
		if _can_queue_goods(id) and _catalog.get("goods_by_id", {}).has(id):
			var item: Dictionary = _catalog.goods_by_id[id]
			if _resource_type(item) in [7, 8, 9, 10, 11, 12]:
				goods_ids.append(id)
	var spell_id := _coop_spell(actor)
	return {"actor": actor_index, "attack": true, "defend": true,
		"back": _previous_choice() >= 0, "coop": _can_cooperate(actor),
		"coop_magic_id": spell_id, "coop_all": _coop_group(actor, spell_id),
		"flee": bool(_options.get("random_fight", false)), "magic_ids": magic_ids,
		"goods_ids": goods_ids, "enemy_targets": _living(_state.enemies), "ally_targets": range(_state.party.size())}

## Equipment is a menu operation during selection, never a combat action.
func equip_during_selection(goods_id: String, slot: int, actor_index: int) -> Dictionary:
	if _state.is_empty() or _state.phase != "select":
		return _failure("Equipment requires battle command selection")
	if actor_index < 0 or actor_index >= _state.party.size():
		return _failure("Equipment recipient does not exist")
	var result := equip_actor(_state.party[actor_index], _state.inventory, goods_id, slot)
	if not result.ok: return _failure(str(result.error))
	var reserved := {}
	for command in _state.pending:
		if command.get("type") in ["item", "throw"]:
			var id := str(command.goods_id)
			reserved[id] = int(reserved.get(id, 0)) + 1
	for id in reserved:
		var required := mini(int(reserved[id]), int(_state.inventory.get(id, 0)))
		if int(result.inventory.get(id, 0)) < required:
			return _failure("Equipment is reserved by a selected item action")
	_state.party[actor_index] = result.actor
	_state.inventory = result.inventory
	_events = result.events
	_error = ""
	return _result()

## Applies a field item without entering battle or altering an active combat instance.
func use_field_item(party: Array, inventory: Dictionary, goods_id: String, target: int) -> Dictionary:
	if not _catalog.get("goods_by_id", {}).has(goods_id):
		return {"ok": false, "error": "Missing source goods %s" % goods_id}
	if target < 0 or target >= party.size() or int(inventory.get(goods_id, 0)) < 1:
		return {"ok": false, "error": "Invalid field item target or empty inventory"}
	var goods: Dictionary = _catalog.goods_by_id[goods_id]
	var kind := _resource_type(goods)
	if kind == 13:
		return {"ok": true, "party": party.duplicate(true), "inventory": inventory.duplicate(true),
			"events": [{"type": "field_script_event", "event_id": 255, "goods_id": goods_id}]}
	if kind not in [9, 10, 11]:
		return {"ok": false, "error": "This goods class has no field healing effect"}
	var isolated = get_script().new()
	isolated.configure(_catalog)
	isolated.trainer = trainer
	var actors: Array = []
	for entry in party:
		actors.append(_fighter(entry, "party", actors.size()))
	isolated._state = {"party": actors, "enemies": [], "inventory": inventory.duplicate(true), "drops": {}}
	isolated._use_goods(actors[target], {"type": "item", "goods_id": goods_id, "target": target})
	if not isolated._error.is_empty():
		return {"ok": false, "error": isolated._error}
	return {"ok": true, "party": _plain(actors), "inventory": _plain(isolated._state.inventory), "events": _plain(isolated._events)}

func use_field_magic(party: Array, actor_index: int, magic_id: String, target: int) -> Dictionary:
	if actor_index < 0 or actor_index >= party.size() or target < 0 or target >= party.size():
		return {"ok": false, "error": "Field magic actor or target is outside party"}
	var spell := _magic(magic_id)
	if spell.is_empty() or _resource_type(spell) not in [3, 4]:
		return {"ok": false, "error": "Only source restoration or revival magic can be used in the field"}
	if magic_id not in _known_magics(party[actor_index]) or (not bool(trainer.get("lock_mp", false)) and int(party[actor_index].mp) < _cost(spell)) or int(party[actor_index].hp) <= 0:
		return {"ok": false, "error": "Field spell not learned, insufficient MP, or caster is down"}
	var actors: Array = []
	for entry in party:
		actors.append(_fighter(entry, "party", actors.size()))
	if _has_status(actors[actor_index], "seal"):
		return {"ok": false, "error": "Caster is sealed"}
	var isolated = get_script().new()
	isolated.configure(_catalog)
	isolated.trainer = trainer
	isolated._state = {"party": actors, "enemies": [], "drops": {}}
	isolated._cast(actors[actor_index], {"magic_id": magic_id, "target": target})
	if not isolated._error.is_empty():
		return {"ok": false, "error": isolated._error}
	return {"ok": true, "party": _plain(actors), "events": _plain(isolated._events)}

## Equipment ARS totals already include worn goods. Replace their contribution once.
## Slots follow importer: accessory1, accessory2, wrist, feet, weapon, body, shoulder, head.
func equip_actor(actor_input: Dictionary, inventory_input: Dictionary, goods_id: String, requested_slot: int = -1) -> Dictionary:
	var actor := actor_input.duplicate(true)
	var inventory := inventory_input.duplicate(true)
	var equipment: Array = actor.get("equipment_ids", ["", "", "", "", "", "", "", ""]).duplicate()
	if equipment.size() != 8:
		return {"ok": false, "error": "Source equipment array must contain eight slots"}
	var incoming: Dictionary = {}
	var slot := requested_slot
	if not goods_id.is_empty():
		incoming = _catalog.get("goods_by_id", {}).get(goods_id, {})
		if incoming.is_empty():
			return {"ok": false, "error": "Missing source equipment %s" % goods_id}
		var kind := _resource_type(incoming)
		if kind < 1 or kind > 7:
			return {"ok": false, "error": "Goods is not equipment"}
		var actor_number := int(actor.get("index", str(actor.id).get_slice(":", 2)))
		if actor_number <= 0 or not (int(incoming.get("enable_mask_raw", 0)) & (1 << (actor_number - 1))):
			return {"ok": false, "error": "Source equipment restriction excludes this actor"}
		var slots := {1: 7, 2: 5, 3: 3, 4: 6, 5: 2, 7: 4}
		if kind == 6:
			if slot < 0:
				slot = 0 if str(equipment[0]).is_empty() else 1
			if slot not in [0, 1]:
				return {"ok": false, "error": "Decoration must use an accessory slot"}
		else:
			if slot >= 0 and slot != int(slots[kind]):
				return {"ok": false, "error": "Equipment type does not match requested slot"}
			slot = int(slots[kind])
		if int(inventory.get(goods_id, 0)) <= 0 and equipment[slot] != goods_id:
			return {"ok": false, "error": "Equipment is absent from inventory"}
	if slot < 0 or slot > 7:
		return {"ok": false, "error": "An equipment slot is required when removing gear"}
	var old_id := str(equipment[slot])
	if old_id == goods_id:
		return {"ok": true, "actor": actor, "inventory": inventory, "events": []}
	var outgoing: Dictionary = {}
	if not old_id.is_empty():
		outgoing = _catalog.get("goods_by_id", {}).get(old_id, {})
		if outgoing.is_empty():
			return {"ok": false, "error": "Missing currently equipped source goods %s" % old_id}
	for stat in STAT_KEYS:
		var old_bonus := _worn_bonus(actor, outgoing, stat)
		var new_bonus := equipment_bonus(incoming, stat)
		# GAM $2111f and $21ae9 remove the previous bonus before adding
		# the next. Unsigned primary stats use word arithmetic. Other
		# bonuses floor each subtraction at zero, even during a swap.
		var primary: bool = (slot == 4 and stat == "attack") or (slot in [2,3,5,6,7] and stat == "defense")
		_change_stat(actor, stat, new_bonus - old_bonus, true, old_bonus, primary)
	if old_id == PURPLE_CROWN:
		actor.erase("crown_signed_attack")
	if goods_id == PURPLE_CROWN:
		actor.crown_signed_attack = true
	for stat in ["hp_per_round", "mp_per_round"]:
		actor[stat] = int(actor.get(stat, 0)) - int(outgoing.get(stat, 0)) + int(incoming.get(stat, 0))
	var old_equipped_mask := 0
	for id in equipment:
		var item: Dictionary = _catalog.get("goods_by_id", {}).get(str(id), {})
		if _resource_type(item) in [1, 2, 3, 4, 5]:
			old_equipped_mask |= int(item.get("effect_mask_raw", 0))
	actor.base_immune_mask_raw = int(actor.get("base_immune_mask_raw", int(actor.get("immune_mask_raw", 0)) & ~old_equipped_mask))
	if not old_id.is_empty():
		inventory[old_id] = int(inventory.get(old_id, 0)) + 1
	if not goods_id.is_empty():
		inventory[goods_id] = int(inventory.get(goods_id, 0)) - 1
	equipment[slot] = goods_id
	actor.equipment_ids = equipment
	if slot in [0,1]:
		# $21580 writes byte 3 even when the latest charm grants no spell.
		# Explicit removal in the desktop UI leaves only the other slot.
		var source: Dictionary = incoming if not incoming.is_empty() else _catalog.get("goods_by_id", {}).get(equipment[1-slot], {})
		actor.joint_magic_index = int(source.get("joint_magic_index", 0))
	actor.immune_mask_raw = int(actor.base_immune_mask_raw)
	for id in equipment:
		var item: Dictionary = _catalog.get("goods_by_id", {}).get(str(id), {})
		if _resource_type(item) in [1, 2, 3, 4, 5]:
			actor.immune_mask_raw = int(actor.immune_mask_raw) | int(item.get("effect_mask_raw", 0))
	if slot == 4:
		actor.attack_mask_raw = int(incoming.get("effect_mask_raw", 0))
		actor.attack_rounds = int(incoming.get("rounds", 0))
	actor.hp = mini(int(actor.hp), int(actor.max_hp))
	actor.mp = mini(int(actor.mp), int(actor.max_mp))
	actor.erase("joint_overflow")
	var changes: Array = [{"type": "equipment_changed", "slot": slot, "old_id": old_id, "goods_id": goods_id}]
	if int(outgoing.get("event_id", 0)) != 0:
		changes.append({"type": "source_flag", "flag": int(outgoing.event_id), "value": 0})
	if int(incoming.get("event_id", 0)) != 0:
		changes.append({"type": "source_flag", "flag": int(incoming.event_id), "value": 1})
	return {"ok": true, "actor": _plain(actor), "inventory": _plain(inventory), "events": changes}

func _joint_magic_index(actor: Dictionary) -> int:
	var ids: Array = actor.get("equipment_ids", [])
	var active: Variant = actor.get("joint_magic_index", -1)
	# Older saves lack wear order. Prefer the second occupied slot, and
	# never accept a spell that neither equipped accessory grants.
	var fallback := -1
	for slot in [1,0]:
		if slot >= ids.size() or ids[slot] == "": continue
		var goods: Dictionary = _catalog.get("goods_by_id", {}).get(ids[slot], {})
		if int(goods.get("type", 0)) != 6: continue
		var index := int(goods.get("joint_magic_index", 0))
		if active == index: return index
		if fallback < 0: fallback = index
	return maxi(0, fallback)

func _change_stat(actor: Dictionary, stat: String, delta: int, gear_change := false,
		removed := 0, primary := false) -> void:
	var limit := 999 if stat in ["max_hp", "max_mp", "attack", "defense"] else 99
	var shown := int(actor.get(stat, 0))
	if _state.get("ruleset", RULESET) != RULESET:
		# Active older battles keep their original clamping policy.
		actor[stat] = clampi(shown + delta, 0, limit)
		return
	var excess: Dictionary = actor.equipment_excess if actor.get("equipment_excess") is Dictionary else {}
	# $21fe3 stores only the bounded value. Retain a pre-existing carry
	# from an older desktop save until that particular stat is in range.
	if not excess.has(stat):
		var total := (shown + delta) & 0xffff if primary else maxi(0, shown - removed) + removed + delta
		actor[stat] = clampi(total, 0, limit)
		return
	if delta == 0: return
	var carried: Variant = excess[stat]
	var total := shown + (int(carried) if _saved_integer(carried, -8 * 255, 8 * 255) else 0)
	if gear_change:
		total += delta
	else:
		# Permanent growth is capped on the unequipped stat, not the panel.
		var bonus := 0
		for id in actor.get("equipment_ids", []):
			bonus += _worn_bonus(actor, _catalog.get("goods_by_id", {}).get(id, {}), stat)
		total = clampi(total - bonus + delta, 0, limit) + bonus
	actor[stat] = clampi(total, 0, limit)
	if total == actor[stat]:
		excess.erase(stat)
		if excess.is_empty():
			actor.erase("equipment_excess")
	else:
		excess[stat] = total - int(actor[stat])
		actor.equipment_excess = excess

static func has_legacy_crown(actor: Dictionary, id: String) -> bool:
	return id == PURPLE_CROWN and not actor.get("crown_signed_attack", false)

static func _worn_bonus(actor: Dictionary, goods: Dictionary, stat: String) -> int:
	# Pre-fix saves include +132 in the panel. Keep that contribution until
	# removal, including when computing the unequipped stat for growth.
	if stat == "attack" and has_legacy_crown(actor, goods.get("id", "")):
		return 132
	return equipment_bonus(goods, stat)

static func equipment_bonus(goods: Dictionary, stat: String) -> int:
	if goods.is_empty():
		return 0
	if stat in ["max_hp", "max_mp"]:
		return int(goods.get(stat + "_effect", goods.get(stat + "_delta", 0)))
	# engine.c __8E84 / _00221AE9: only primary weapon attack and armor
	# defense are unsigned. The other field uses bit 7 as a minus sign.
	if stat in ["attack", "defense"]:
		var kind := int(goods.get("type", 0))
		var effects: Array = goods.get("effect_bytes_raw", [])
		if kind >= 1 and kind <= 7 and effects.size() == 8:
			var value := int(effects[3 if stat == "attack" else 2])
			if (stat == "attack" and kind == 7) or (stat == "defense" and kind <= 5):
				return value
			return -(value & 127) if value >= 128 else value
	return int(goods.get(stat, 0))

func _fighter(input: Dictionary, side: String, slot: int) -> Dictionary:
	var out := input.duplicate(true)
	out.side = side
	out.slot = slot
	out.status = input.get("status", {}).duplicate(true)
	out.modifiers = input.get("modifiers", {}).duplicate(true)
	out.defending = false
	out.experience = int(input.get("experience", 0))
	return out

func _next_actor() -> int:
	for i in _living(_state.party):
		var chosen := false
		for cmd in _state.pending:
			if int(cmd.actor) == i:
				chosen = true
		if not chosen:
			return i
	return -1

func _previous_choice() -> int:
	for i in range(_state.pending.size() - 1, -1, -1):
		if not _forced_turn(_state.party[int(_state.pending[i].actor)]):
			return i
	return -1

func _can_cooperate(actor: Dictionary) -> bool:
	return int(actor.hp) > 0 and not _forced_turn(actor) and _living(_state.party).size() > 1

func _coop_spell(actor: Dictionary) -> String:
	var index := _joint_magic_index(actor)
	return "4:1:%d" % index if index else ""

func _coop_group(actor: Dictionary, spell_id: String) -> bool:
	if not spell_id.is_empty():
		return _for_all(_magic(spell_id))
	return (int(actor.get("attack_mask_raw", 0)) & 16) != 0

func _coop_power(first: int) -> int:
	# GAM 1.3 $27f23. The next party ID is tested before advancing.
	# Each term is shifted separately, even for a fallen supporter.
	var power := 0
	# On a full team the read after slot 2 overlaps the high byte
	# of the first NPC / chest pointer ($19d5). A live pointer lets
	# the routine wrap and subtract the earlier slot from 3 + first.
	var wrap: bool = _state.party.size() == 3 and _options.get("scene_slot_one", false)
	for i in range(0 if wrap else first, _state.party.size()):
		var member: Dictionary = _state.party[i]
		var shift := i - first if i >= first else 3 + first - i
		power += int(member.attack) >> shift
		power += (int(member.modifiers.get("attack", {}).get("value", 0)) & 0xffff) >> shift
	return power & 0xffff

func _validate_command(cmd: Dictionary, selecting: bool = true) -> String:
	var actor: Dictionary = _state.party[int(cmd.actor)]
	var kind := str(cmd.get("type", ""))
	if kind not in ["attack", "defend", "flee", "magic", "item", "throw"]:
		return "Unknown combat command: %s" % kind
	if kind in ["attack", "magic", "item", "throw"]:
		var target := int(cmd.get("target", -1))
		var help := kind == "item"
		if kind == "magic":
			var id := str(cmd.get("magic_id", ""))
			var spell := _magic(id)
			if spell.is_empty():
				return "Missing source magic %s" % id
			if id not in _known_magics(actor):
				return "Actor has not learned %s" % id
			if _has_status(actor, "seal"):
				return "Actor is sealed"
			if selecting and not bool(trainer.get("lock_mp", false)) and int(actor.mp) < _cost(spell):
				return "Insufficient MP"
			help = _resource_type(spell) in [2, 3, 4]
		if kind in ["item", "throw"]:
			var id := str(cmd.get("goods_id", ""))
			if not _catalog.get("goods_by_id", {}).has(id):
				return "Missing source goods %s" % id
			if not _can_queue_goods(id):
				return "No remaining item %s" % id
			var item_type := _resource_type(_catalog.goods_by_id[id])
			if (kind == "throw" and item_type not in [7, 8]) or (kind == "item" and item_type not in [9, 10, 11, 12]):
				return "Goods cannot be used with this command"
		var targets: Array = _state.party if help else _state.enemies
		if target < 0 or target >= targets.size():
			return "Target index is outside the correct side"
	return ""

func _resolve_round() -> void:
	var queue: Array = _state.pending.duplicate(true)
	var selected_goods: Array[int] = []
	var legacy_throws: Array[int] = []
	for cmd in queue:
		var member: Dictionary = _state.party[int(cmd.actor)]
		member.defending = cmd.type == "defend" and not _forced_turn(member)
		if cmd.type in ["item", "throw"] and not _forced_turn(member):
			if _uses_enemy_rules():
				selected_goods.append(int(cmd.actor))
			elif _state.ruleset == RULESET and cmd.type == "throw" and _resource_type(_catalog.goods_by_id[cmd.goods_id]) == 7:
				# Existing v3 fights keep the throw-through-sleep rule.
				legacy_throws.append(int(cmd.actor))
	for i in _living(_state.enemies):
		queue.append({"side": "enemies", "actor": i, "type": "ai"})
	for n in queue.size():
		queue[n].priority = _priority(queue[n])
		queue[n].order = n
	queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.order) < int(b.order) if int(a.priority) == int(b.priority) else int(a.priority) > int(b.priority))
	_events.append({"type": "round_started", "round": int(_state.round), "order": queue.duplicate(true)})
	for queued in queue:
		if _outcome():
			break
		var actor: Dictionary = _state[queued.side][int(queued.actor)]
		# 1.3 GAM $24113 calls $3c7f9 before checking HP, regeneration and
		# sleep/confusion. An interrupted action still spends the selected item.
		var paid := false
		if queued.side == "party" and int(queued.actor) in selected_goods:
			paid = _take_one(str(queued.goods_id))
			if not paid:
				# An earlier actor spent the last copy. $3cb56 switches to attack.
				queued = {"type": "attack", "target": 0}
		if int(actor.hp) <= 0:
			continue
		if actor.side == "party":
			_change(actor, int(actor.get("hp_per_round", 0)), int(actor.get("mp_per_round", 0)), "regeneration")
		if queued.type == "throw" and int(queued.actor) in legacy_throws:
			_execute(actor, queued)
		elif _has_status(actor, "sleep"):
			_events.append(_actor_event("sleep", actor))
		elif _has_status(actor, "confusion"):
			_self_attack(actor)
		# A faster ally can cure a forced turn. A placeholder that granted
		# no guard at selection must not play a defend action on recovery.
		elif queued.type != "assist" and (queued.type != "defend" or actor.defending):
			var cmd: Dictionary = _enemy_action(actor) if queued.type == "ai" else queued
			_execute(actor, cmd, paid)
		if not _error.is_empty():
			return
		if _state.phase == "finished":
			return
		if int(actor.hp) > 0 and _has_status(actor, "poison"):
			_change(actor, -(int(actor.hp) >> 2), 0, "poison")
		_decay(actor)
		_state.resolved_actions = int(_state.resolved_actions) + 1
	if _outcome():
		return
	_state.pending = []
	_state.round = int(_state.round) + 1
	for actor in _state.party:
		actor.defending = false
	if int(_options.get("max_rounds", 0)) > 0 and int(_state.round) > int(_options.max_rounds):
		_finish("timeout")
	else:
		_check_round_events()

# A command overridden by sleep or confusion grants neither early guard nor
# the priority of a fast cure. Old saves retain the selected command's perks.
func _forced_turn(actor: Dictionary) -> bool:
	return _state.ruleset == RULESET and (_has_status(actor, "sleep") or _has_status(actor, "confusion"))

func _priority(cmd: Dictionary) -> int:
	var actor: Dictionary = _state[cmd.side][int(cmd.actor)]
	var speed := _stat(actor, "speed")
	if cmd.side == "party" and not _forced_turn(actor):
		if cmd.type == "magic" and _resource_type(_magic(str(cmd.magic_id))) in [3, 4]:
			speed += speed >> 1
		elif cmd.type == "item" and _resource_type(_catalog.goods_by_id[str(cmd.goods_id)]) in [9, 10]:
			speed += speed >> 1
	return speed & 255

# Before this change v3 saves used the raw target roll and no spell guard
# draw. Preserve both decisions and the random stream until that battle ends.
func _uses_enemy_rules() -> bool:
	return _state.get("enemy_rules", 0) == 1 and _state.ruleset == RULESET

func _enemy_action(actor: Dictionary) -> Dictionary:
	var roll := _random()
	# Candidate _0022475F reuses the IQ percentile for both spell and slot.
	var pct := roll % 100
	var slot := (pct if _uses_enemy_rules() else roll) % 3
	var chosen := _next_living(_state.party, slot)
	var cmd := {"type": "attack", "side": "enemies", "actor": int(actor.slot), "target": chosen}
	var magic_ids := _known_magics(actor)
	var iq := int(actor.get("iq", actor.get("intelligence", 0)))
	if pct >= 100 - iq and not magic_ids.is_empty() and not _has_status(actor, "seal"):
		var id := str(magic_ids[pct % magic_ids.size()])
		var magic := _magic(id)
		if magic.is_empty():
			_error = "Missing enemy magic %s" % id
		elif int(actor.mp) >= _cost(magic):
			cmd.type = "magic"
			cmd.magic_id = id
			if _resource_type(magic) in [2, 3, 4]:
				cmd.target = _next_living(_state.enemies, slot, true)
	return cmd

func _execute(actor: Dictionary, cmd: Dictionary, goods_paid := false) -> void:
	_events.append({"type": "action", "side": actor.side, "actor": int(actor.slot), "command": cmd.type,
		"target": int(cmd.get("target", -1)), "resource_id": cmd.get("magic_id", cmd.get("goods_id", ""))})
	match str(cmd.type):
		"coop":
			var event: Dictionary = _events.back()
			event.actor_id = actor.id
			event.target_all = cmd.target_all
			event.magic_id = cmd.magic_id
			if not str(cmd.magic_id).is_empty():
				_cast(actor, cmd)
			else:
				var group: Array = _opponents(actor)
				var target := _retarget(group, int(cmd.target))
				if target >= 0:
					event.power = _coop_power(int(actor.slot))
					_physical_targets(actor, group, _living(group) if cmd.target_all else [target], int(event.power))
		"attack":
			var group: Array = _opponents(actor)
			var target := _retarget(group, int(cmd.get("target", 0)))
			if target < 0:
				return
			var all := int(actor.get("attack_mask_raw", 0)) > 15
			_physical_targets(actor, group, _living(group) if all else [target])
		"defend":
			_events.append(_actor_event("defend", actor))
		"flee":
			var success := false
			if bool(_options.get("random_fight", false)):
				if bool(trainer.get("always_flee", false)):
					success = true
				else:
					# _0023CFE5 compares the first enemy's base stats, even if down.
					# Reuse one draw for all four terms. A tie is a failed attempt.
					var foe: Dictionary = _state.enemies[0]
					var roll := _random()
					var runner := roll % (int(actor.luck) + 1) + roll % (int(actor.speed) + 1)
					var pursuer := roll % (int(foe.luck) + 1) + roll % (int(foe.speed) + 1)
					success = runner > pursuer
			_events.append({"type": "flee", "side": actor.side, "actor": int(actor.slot), "success": success})
			if success:
				_finish("fled")
		"magic":
			if _has_status(actor, "seal") or (not bool(trainer.get("lock_mp", false)) and int(actor.mp) < _cost(_magic(str(cmd.magic_id)))):
				_execute(actor, {"type": "attack", "target": 0})
			else:
				_cast(actor, cmd)
		"item", "throw":
			_use_goods(actor, cmd, goods_paid)
		_:
			_error = "Unimplemented combat command %s" % cmd.type

func _physical_guard(target: Dictionary) -> bool:
	if target.defending:
		return true
	if _has_status(target, "sleep") or _has_status(target, "confusion") or _random() % 100 <= 90:
		return false
	_events.append(_actor_event("automatic_guard", target))
	return true

func _physical_targets(actor: Dictionary, group: Array, slots: Array, power := -1) -> void:
	for i in slots:
		_physical(actor, group[i], power)
	if actor.side != "party" or _state.get("physical_rules", 0) != 1 or not _uses_enemy_rules():
		return
	# GAM 0x270ad: finish every strike, then roll weapon status (0x4218a),
	# then check drops (0x4355d). The status check includes missed strikes.
	var mask := int(actor.get("attack_mask_raw", 0)) & 15
	if mask != 0:
		for i in slots:
			if group[i].hp == 0:
				_random() # The original rolls luck before the fallen slot is removed.
			else:
				_apply_status(group[i], mask, int(actor.get("attack_rounds", 0)), true)
	for i in slots:
		if group[i].hp == 0:
			_roll_drop(group[i])

func _physical(actor: Dictionary, target: Dictionary, power := -1) -> void:
	# GAM 1.3 at 0x24635: choose a target, roll guard at 0x2774b, then
	# test the strike at 0x264fa. A miss consumes the guard draw too.
	# Pre-change snapshots use the old hit-first order until battle ends.
	var gam_physical: bool = _state.get("physical_rules", 0) == 1 and _uses_enemy_rules()
	var guard: bool = target.side == "party" and gam_physical and _physical_guard(target)
	var roll := _random()
	var threshold := _stat(target, "speed") + 50 - _stat(actor, "speed")
	if threshold <= 0:
		threshold = 10
	if _options.get("dodge_enabled", true) and roll % 200 < threshold:
		_events.append(_actor_event("miss", target))
		return
	if target.side == "party" and not gam_physical:
		guard = _physical_guard(target)
	var attack := _stat(actor, "attack") if power < 0 else power
	var damage := physical_damage(attack, int(_stat(target, "defense")), roll, target.side == "party", guard)
	if _options.get("balance_version",0) == 1 and target.side == "enemies":
		damage = balanced_physical_damage(attack, _stat(target, "defense"), roll)
	var defer_effects: bool = actor.side == "party" and gam_physical
	_change(target, -damage, 0, "physical", defer_effects)
	if defer_effects:
		return
	_apply_status(target, int(actor.get("attack_mask_raw", 0)) & 15, int(actor.get("attack_rounds", actor.get("status_rounds", 0))), true)

static func balanced_physical_damage(attack:int, defense:int, roll:int) -> int:
	var base:=maxi(int(attack*0.35),attack-int(defense*0.5))
	return maxi(1,base + roll % maxi(1,int(base*0.2)))

static func physical_damage(attack: int, defense: int, roll: int, target_is_party: bool, guard: bool = false) -> int:
	var denominator := (defense >> 3) + 1 if target_is_party else maxi(defense >> 3, 1)
	var span := (attack >> 4) + 1 if target_is_party else (attack >> 2)
	if span == 0:
		span = 10
	var damage := int(attack / denominator) + roll % span
	return damage >> 1 if guard and target_is_party else damage

func _self_attack(actor: Dictionary) -> void:
	var attack := _stat(actor, "attack")
	var defense := _stat(actor, "defense")
	var roll := _random()
	var shift := 2 if actor.side == "party" else 3
	var random_shift := 4 if actor.side == "party" else 2
	var damage := int(attack / ((defense >> shift) + 1)) + roll % ((attack >> random_shift) + 1)
	_change(actor, -damage, 0, "confusion")

# Candidate _0022773B rolls before hit checks, once per targeted slot.
# Group spells visit all three slots, even empty ones. Never emit a guard
# for a missing or fallen member. The mask expires with this one cast.
func _spell_guards(slots: Array, damaging := true) -> int:
	var mask := 0
	for slot in slots:
		var target: Dictionary = _state.party[slot] if slot < _state.party.size() else {}
		if not target.is_empty() and (target.defending or _has_status(target, "sleep") or _has_status(target, "confusion")):
			continue
		if _random() % 100 > 90 and damaging and int(target.get("hp", 0)) > 0:
			mask |= 1 << slot
			_events.append(_actor_event("automatic_guard", target))
	return mask

func _cast(actor: Dictionary, cmd: Dictionary) -> void:
	var spell := _magic(str(cmd.magic_id))
	var kind := _resource_type(spell)
	if kind not in [1, 2, 3, 4, 5]:
		_error = "Unknown or unvalidated magic class %d" % kind
		return
	var help := kind in [2, 3, 4]
	var group: Array = _allies(actor) if help else _opponents(actor)
	var chosen := int(cmd.target)
	if kind != 4:
		chosen = _retarget(group, chosen)
	if chosen < 0 or chosen >= group.size():
		_error = "Magic target is invalid"
		return
	var targets: Array = range(group.size()) if _for_all(spell) else [chosen]
	_change(actor, 0, -_cost(spell), "magic_cost", false, cmd.get("type") == "coop")
	var gam: bool = _state.get("physical_rules", 0) == 1 and _uses_enemy_rules() and _options.get("balance_version", 0) != 1
	var guards := 0
	# $2464f calls $2774b even for a healing spell. Consume those draws
	# without showing a defensive reaction to a harmless spell.
	if actor.side == "enemies" and _uses_enemy_rules() and (kind == 1 or gam):
		var guard_slots := [_enemy_slot(chosen)] if help else targets
		guards = _spell_guards(range(3) if _for_all(spell) else guard_slots, kind == 1)
	var rolls := {}
	if gam and kind == 1:
		# $3eca9 / $42399 visit all live slots even for single casts.
		# With $1929 clear only the caster on the party side still
		# rolls. $42714 skips the enemy draw, not its guard check.
		var roll_damage: bool = actor.side == "party" or _options.get("dodge_enabled", true)
		# Without the draw, the word on the enemy spell stack is the
		# caster pose pointer written by the preceding $29d37/$29d3c.
		var pose_word := 0 if roll_damage else 0x8729 + 6 * _enemy_slot(int(actor.slot))
		for slot in _living(group):
			rolls[slot] = _random() if roll_damage else pose_word
	var has_modifier := false
	if gam and kind in [1, 2]:
		for stat in ["attack_percent", "defense_percent", "speed_percent"]:
			if int(spell.get(stat, 0)) != 0:
				# $23a29 returns the signed base, not the float temporary.
				if not has_modifier:
					spell = spell.duplicate()
					has_modifier = true
				spell[stat] = 100
	var absorbed_hp := 0
	var absorbed_mp := 0
	for i in targets:
		var target: Dictionary = group[i]
		match kind:
			1:
				if int(target.hp) <= 0:
					continue
				var roll: int = rolls[i] if gam else _random()
				var miss_threshold := maxi(_stat(target, "speed") + 20 - _stat(actor, "speed"), 0)
				if _options.get("balance_version",0) == 1: miss_threshold = clampi(miss_threshold,5,25)
				var hp_effect := _effect(spell, "hp_effect")
				var mp_effect := _effect(spell, "mp_effect")
				if _options.get("dodge_enabled", true) and roll % 100 < miss_threshold:
					if not gam or hp_effect != 0 or mp_effect != 0:
						_events.append(_actor_event("miss", target))
					if not gam:
						continue
					# $2645e / $25f0a replace missed HP/MP with zero.
					# The luck test below still runs for secondary effects.
					hp_effect = 0
					mp_effect = 0
				var hp_damage := absi(hp_effect)
				# The stated drain is per living target. Apply guard and caps below.
				var fixed_drain: bool = not gam and _state.ruleset == RULESET and cmd.magic_id == "4:1:11"
				if not fixed_drain:
					if _options.get("balance_version", 0) == 1:
						hp_damage = balanced_magic_damage(hp_damage, int(actor.lingli), int(target.lingli), roll, target.side == "party")
					elif gam or _state.ruleset == LEGACY_RULESET or actor.side != "party" or cmd.magic_id not in BASE_DAMAGE_SPELLS:
						hp_damage = magic_damage(hp_damage, int(actor.lingli), int(target.lingli), roll, false, gam)
				var mp_damage := magic_damage(absi(mp_effect), int(actor.lingli), int(target.lingli), roll, target.side == "party", gam)
				if target.side == "party" and (target.defending or (guards & (1 << i)) != 0):
					hp_damage -= hp_damage >> 2
				hp_damage = mini(hp_damage, int(target.hp))
				mp_damage = mini(mp_damage, int(target.mp))
				_change(target, -hp_damage, -mp_damage, "magic")
				if hp_effect < 0 or mp_effect < 0:
					if not gam:
						_change(actor, hp_damage if hp_effect < 0 else 0, mp_damage if mp_effect < 0 else 0, "absorb")
					elif actor.side == "party" or int(target.hp) > 0:
						# $3f623 sums occupied enemy slots. $42dac additionally
						# skips party members knocked out by this very spell.
						if hp_effect < 0: absorbed_hp += hp_damage
						if mp_effect < 0: absorbed_mp += mp_damage
				if gam and (_status_mask(spell) != 0 or has_modifier):
					# One shared check, including a lethal hit.
					if not _passes_luck(target) or int(target.hp) <= 0:
						continue
				_apply_status(target, _status_mask(spell), _rounds(spell), not gam)
				_apply_modifiers(target, spell, -1)
			2:
				if int(target.hp) > 0:
					_apply_modifiers(target, spell, 1)
			3:
				if int(target.hp) > 0:
					_change(target, _effect(spell, "hp_effect"), 0, "restore")
					_cure(target, _status_mask(spell))
			4:
				if int(target.hp) == 0:
					_change(target, int(int(target.max_hp) * _effect(spell, "hp_effect") / 100), 0, "revive")
					if gam and actor.side == "enemies":
						_cure(target, 15)
			5:
				_steal(actor, target)
	if absorbed_hp != 0 or absorbed_mp != 0:
		_change(actor, absorbed_hp, absorbed_mp, "absorb")

## Playability balance: bounded spirit ratio avoids zero damage and explosive
## sequential scaling. Enemy spell pressure is sized for 300–500 HP parties.
static func balanced_magic_damage(base: int, caster_spirit: int, target_spirit: int, roll: int, target_is_party: bool = false) -> int:
	if base == 0: return 0
	var amount := maxi(1, int(float(base) * (100 + caster_spirit) / (100 + target_spirit)))
	if target_is_party: amount = maxi(1, int(amount * 0.35))
	return amount + ((roll % amount) >> 4)

static func magic_damage(base: int, caster_spirit: int, target_spirit: int, roll: int, reverse_spirit: bool = false, word_math := false) -> int:
	if base == 0:
		return 0
	var direction := -1 if reverse_spirit else 1
	var amount := base + direction * caster_spirit * (base >> 6)
	if word_math: amount &= 0xffff
	var product := target_spirit * (amount >> 6)
	amount -= direction * product
	if word_math: amount &= 0xffff
	if amount <= 0:
		# Exact cancellation leaves the second multiplier's product
		# in $26:$27. The ROM uses that word for a nonzero roll % 0.
		return ((product & 0xffff) >> 4) if word_math and roll != 0 else 0
	amount += (roll % amount) >> 4
	return (amount & 0xffff) if word_math else amount

func _take_one(id: String) -> bool:
	var held := int(_state.inventory.get(id, 0))
	if held < 1:
		return false
	if bool(trainer.get("infinite_items", false)):
		return true
	_state.inventory[id] = held - 1
	_events.append({"type": "item_consumed", "goods_id": id, "quantity": 1})
	return true

func _use_goods(actor: Dictionary, cmd: Dictionary, goods_paid := false) -> void:
	var id := str(cmd.goods_id)
	if not goods_paid and not _take_one(id):
		var legacy_pair: bool = cmd.type == "throw" and not _uses_enemy_rules() and _paired_throw(id) and _reserved_count(id) == 2
		if not legacy_pair:
			_error = "Item exhausted before action %s" % id
			return
	var goods: Dictionary = _catalog.goods_by_id[id]
	var kind := _resource_type(goods)
	var group: Array = _allies(actor) if cmd.type == "item" else _opponents(actor)
	var target := int(cmd.target)
	var targets: Array = range(group.size()) if _for_all(goods) else [target]
	if kind == 13:
		_error = "Source goods class %d requires unvalidated throw/earth-escape semantics" % kind
		return
	for i in targets:
		var dst: Dictionary = group[i]
		match kind:
			7:
				_throw_weapon(actor, dst, goods)
			8:
				if int(dst.hp) > 0:
					var hp := _effect(goods, "hp_effect")
					var mp := _effect(goods, "mp_effect")
					_change(dst, -absi(hp), -absi(mp), "throw")
					# C _00241014 restores the full encoded magnitude per target;
					# it does not limit absorption to the target's remaining resource.
					_change(actor, -hp if hp < 0 else 0, -mp if mp < 0 else 0, "absorb")
					_apply_status(dst, _status_mask(goods), _rounds(goods), true)
			9:
				if int(dst.hp) > 0:
					_change(dst, _effect(goods, "hp_effect"), _effect(goods, "mp_effect"), "medicine")
					_cure(dst, _status_mask(goods))
			10:
				if int(dst.hp) == 0:
					_change(dst, int(int(dst.max_hp) * int(goods.get("restore_percent_raw", _effect(goods, "hp_effect"))) / 100), 0, "life_medicine")
			11:
				for stat in STAT_KEYS:
					var value := int(goods.get(stat + "_effect", goods.get(stat, 0)))
					_change_stat(dst, stat, value)
				_events.append(_actor_event("permanent_growth", dst))
			12:
				_apply_modifiers(dst, goods, 1)
			_:
				_error = "Unknown goods effect type %d" % kind

func _apply_modifiers(actor: Dictionary, resource: Dictionary, direction: int) -> void:
	var rounds := _rounds(resource)
	for stat in ["attack", "defense", "speed"]:
		var percent := int(resource.get(stat + "_percent", 0))
		if percent == 0:
			continue
		actor.modifiers[stat] = {"value": int(int(actor[stat]) * percent / 100) * direction, "rounds": rounds}
		_events.append({"type": "modifier", "side": actor.side, "actor": int(actor.slot), "stat": stat, "value": actor.modifiers[stat].value, "rounds": rounds})

func _passes_luck(target: Dictionary) -> bool:
	var roll := _random() % 90
	return int(target.luck) < roll or roll > 60

func _apply_status(actor: Dictionary, mask: int, rounds: int, test_luck: bool) -> void:
	if mask == 0 or int(actor.hp) <= 0:
		return
	if actor.side == "party" and bool(trainer.get("immune_status", false)):
		return
	if test_luck and not _passes_luck(actor):
		return
	for name in STATUS_BITS:
		var bit: int = STATUS_BITS[name]
		if mask & bit and not (int(actor.get("immune_mask_raw", 0)) & bit):
			if actor.side == "party" and _options.get("balance_version",0) == 1 and name in ["sleep","confusion","seal"]:
				if int(actor.get("status_recovery_rounds",0)) > 0 or actor.status.has(name): continue
				var limit := 2 if name == "seal" else 1
				actor.status[name] = mini(rounds,limit) if rounds > 0 else limit
			else:
				# 1.3 怨妇幻妖3 and 蚀骨毒咒 encode zero. The first tick
				# decrements that byte to 0xff, the inactive sentinel.
				actor.status[name] = rounds if rounds > 0 else (1 if _uses_enemy_rules() else 256)
			_events.append({"type": "status", "side": actor.side, "actor": int(actor.slot), "status": name, "rounds": actor.status[name]})

func _cure(actor: Dictionary, mask: int) -> void:
	for name in STATUS_BITS:
		if mask & int(STATUS_BITS[name]) and actor.status.has(name):
			actor.status.erase(name)
			if actor.side == "party" and _options.get("balance_version",0) == 1 and name in ["sleep","confusion","seal"]: actor.status_recovery_rounds = 2
			_events.append({"type": "cured", "side": actor.side, "actor": int(actor.slot), "status": name})

func _decay(actor: Dictionary) -> void:
	if int(actor.get("status_recovery_rounds",0)) > 0: actor.status_recovery_rounds = int(actor.status_recovery_rounds)-1
	for name in actor.status.keys():
		actor.status[name] = int(actor.status[name]) - 1
		if int(actor.status[name]) <= 0:
			actor.status.erase(name)
			if actor.side == "party" and _options.get("balance_version",0) == 1 and name in ["sleep","confusion","seal"]: actor.status_recovery_rounds = 2
			_events.append({"type": "status_expired", "side": actor.side, "actor": int(actor.slot), "status": name})
	for key in actor.modifiers.keys():
		# GAM $3d52a: a zero timer wraps to inactive without clearing the
		# separate speed byte. Replacement and battle cleanup still clear it.
		if key == "speed" and int(actor.modifiers[key].rounds) == 0 and _uses_enemy_rules():
			continue
		actor.modifiers[key].rounds = int(actor.modifiers[key].rounds) - 1
		if int(actor.modifiers[key].rounds) <= 0:
			actor.modifiers.erase(key)

func _outcome() -> bool:
	if _state.phase == "finished":
		return true
	if _living(_state.enemies).is_empty():
		_finish("won")
		return true
	if _living(_state.party).is_empty():
		_finish("lost")
		return true
	return false

func _finish(outcome: String) -> void:
	if _state.phase == "finished":
		return
	if outcome == "won":
		var exp := 0
		var money := 0
		for enemy in _state.enemies:
			exp += int(enemy.get("reward_exp", 0))
			money += int(enemy.get("reward_money", 0))
		var exp_mult := maxf(1.0, float(trainer.get("exp_mult", 1.0)))
		var money_mult := maxf(1.0, float(trainer.get("money_mult", 1.0)))
		exp = int(round(float(exp) * exp_mult))
		money = int(round(float(money) * money_mult))
		_state.rewards = {"experience": exp, "money": money, "goods": {}}
		var recovery := _random() % 10 + 15
		for actor in _state.party:
			if int(actor.hp) <= 0:
				_change(actor, 1, 0, "victory_revive")
				continue
			# P1 02:59.75 shows the last hit's HP/MP, before victory recovery.
			var end_vitals := {"hp": int(actor.hp), "mp": int(actor.mp)}
			var mp_gain := int((int(actor.max_mp) - int(actor.mp)) * recovery / 100)
			if actor.has("joint_overflow"):
				# $8e93 first adds the 16-bit percentage recovery, then caps.
				mp_gain = int((((int(actor.max_mp) - int(actor.mp)) * recovery) & 0xffff) / 100)
			_change(actor, int((int(actor.max_hp) - int(actor.hp)) * recovery / 100), mp_gain, "victory_recovery")
			actor.experience = int(actor.experience) + exp
			if _gam_growth() and exp_mult <= 1.0:
				actor.experience = int(actor.experience) & 0xffff
			_level_up(actor, end_vitals)
			actor.experience = clampi(int(actor.experience), 0, 2147483647)
			if not _error.is_empty():
				return
		_drop_rewards()
	elif outcome == "fled":
		for actor in _state.party:
			if int(actor.hp) <= 0:
				_change(actor, 1, 0, "escape_revive")
	for actor in _state.party:
		# Keep the transient word out of field and post-battle saves.
		if actor.erase("joint_overflow"):
			actor.mp = mini(int(actor.mp), int(actor.max_mp))
		actor.status.clear()
		actor.modifiers.clear()
		actor.defending = false
	_state.outcome = outcome
	_state.phase = "finished"
	_state.pending = []
	_events.append({"type": "battle_finished", "outcome": outcome, "rewards": _state.rewards.duplicate(true)})

# A4980 and A4988 $DCB1 leave the previous word in $26:$27 when
# dividing a nonzero word by zero. Already-running older battles
# retain their original fallback until the next encounter.
func _remainder(roll: int, divisor: int, previous: int) -> int:
	if divisor > 0:
		return roll % divisor
	return previous if roll != 0 and _state.get("firmware_rules", 0) == 1 else 0

func _gam_growth() -> bool:
	# Existing v3 battles predate this rule. Keep their saved combat behavior.
	return _state.get("growth_rules", 0) == 1 and _state.get("ruleset") == RULESET

func _level_up(actor: Dictionary, end_vitals: Dictionary = {}) -> void:
	var chain_id := str(actor.get("level_chain", ""))
	if chain_id.is_empty():
		if int(actor.get("next_level_exp", 0)) > 0 and int(actor.experience) > int(actor.next_level_exp):
			_error = "Missing source level chain for %s" % actor.id
		return
	var chains: Dictionary = _catalog.get("levelup_chains_by_id", {})
	if not chains.has(chain_id):
		_error = "Missing source level chain %s" % chain_id
		return
	var chain: Dictionary = chains[chain_id]
	var rows: Array = chain.get("levels", chain.get("records", []))
	if rows.is_empty():
		_error = "Source level chain has no records"
		return
	var initial_level := int(actor.level)
	var old_row := _level_record(rows, initial_level)
	if old_row.is_empty():
		_error = "Source level chain lacks level %d" % initial_level
		return
	# GAM 1.3 at 0x2e655 checks each threshold against a running remainder,
	# but returns only the last threshold to the caller for the XP deduction.
	var gam := _gam_growth()
	var legacy: bool = _state.get("ruleset", RULESET) == LEGACY_RULESET
	var remaining := int(actor.experience)
	var last_cost := 0
	var current := old_row
	while int(actor.level) < rows.size():
		var threshold := int(current.get("next_exp", current.get("next_level_exp", current.get("experience", 0))))
		if threshold <= 0 or remaining <= threshold:
			break
		var next := _level_record(rows, int(actor.level) + 1)
		if next.is_empty():
			_error = "Source level chain lacks next level"
			return
		remaining -= threshold
		last_cost = threshold
		actor.level = int(actor.level) + 1
		current = next
		if not gam and not legacy:
			break
	if int(actor.level) == initial_level:
		return
	actor.experience = int(actor.experience) - last_cost if gam else remaining
	# Apply the row delta so equipment and permanent stat gains survive.
	var roll := _random() if gam or legacy else 0
	var stats_before := {"hp": int(end_vitals.get("hp", actor.hp)), "mp": int(end_vitals.get("mp", actor.mp))}
	var stats_after := {}
	for key in STAT_KEYS:
		if not current.has(key) or not old_row.has(key):
			_error = "Missing level growth field %s" % key
			return
		var difference := int(current[key]) - int(old_row[key])
		# 0x2e0f1 and 0x2e299 reuse one roll. The denominator is a word
		# (including the -13 row); the shifted result is stored in a byte.
		var span := (difference & 0xffff) if gam else difference
		var extra := 0
		if key in ["max_hp", "max_mp"]:
			# For 15 -> 17 and 35 -> 36 one delta is zero. The last
			# word is the address of the local in the victory routine,
			# which depends on the caller (walk or event dispatcher).
			var local := 0x179a if _options.get("random_fight", false) else 0x1776
			var remainder := _remainder(roll, span, local) if gam else roll % maxi(span, 1)
			extra = (remainder >> 3) & 255
		stats_before[key] = int(actor[key])
		_change_stat(actor, key, difference + extra)
		stats_after[key] = int(actor[key])
	actor.hp = int(actor.max_hp)
	actor.mp = int(actor.max_mp)
	stats_after.hp = actor.hp
	stats_after.mp = actor.mp
	actor.next_level_exp = int(current.get("next_exp", current.get("next_level_exp", 0)))
	actor.magic_learn_count = _learned_count(actor)
	_events.append({"type": "level_up", "side": actor.side, "actor": int(actor.slot),
		"old_level": initial_level, "level": int(actor.level), "magic_ids": _known_magics(actor),
		"stats_before": stats_before, "stats_after": stats_after})

func _roll_drop(enemy: Dictionary) -> void:
	var drop: Array = enemy.get("drop_goods_raw", [])
	if drop.size() < 3 or int(drop[2]) <= 0:
		return
	var gam: bool = _state.get("physical_rules", 0) == 1 and _uses_enemy_rules()
	var blank := int(drop[0]) <= 0 or int(drop[1]) <= 0
	if blank and not gam:
		return
	if bool(trainer.get("always_drop", false)):
		if not blank:
			var did := "6:%d:%d" % [int(drop[0]), int(drop[1])]
			_state.drops[did] = int(_state.drops.get(did, 0)) + 1
		return
	var lead: Dictionary = _state.party[clampi(int(_options.get("leader_slot", 0)), 0, _state.party.size() - 1)]
	# $4382e leaves the enemy stat pointer in the remainder word.
	var roll := _random()
	var address := 0x1838 + 51 * _enemy_slot(int(enemy.slot))
	var first := _remainder(roll, int(lead.luck), address if gam else 0)
	var second := _remainder(roll, int(enemy.luck), first if gam else 0)
	if (first & 255) + 1 > (second & 255) and roll % 4 != 0:
		# GAM 0x435d3 rolls all 63 records. 0x3cd77 increments the first
		# free row even for [0,0,1]. Its quantity carries into the next
		# new item, not a duplicate. 0x2cc0f skips any leftover blank.
		if blank:
			_state.pending_empty_drops = int(_state.get("pending_empty_drops", 0)) + 1
			return
		var id := "6:%d:%d" % [int(drop[0]), int(drop[1])]
		var count := int(_state.drops.get(id, 0))
		if gam and count == 0:
			count = int(_state.get("pending_empty_drops", 0))
			_state.erase("pending_empty_drops")
		_state.drops[id] = count + 1

func _drop_rewards() -> void:
	_state.rewards.goods = _state.drops.duplicate(true)

func _steal(actor: Dictionary, target: Dictionary) -> void:
	var carried: Array = target.get("carry_goods_raw", [])
	if carried.size() < 3 or int(carried[2]) <= 0:
		_events.append(_actor_event("steal_empty", target))
		return
	# $2f756 takes luck from the slot facing the thief. $2f694 takes
	# the loot from the selected victim, which may be a different slot.
	var gam: bool = _state.get("physical_rules", 0) == 1 and _uses_enemy_rules()
	var luck := int(target.luck)
	var slot := int(actor.slot)
	var current: bool = gam and _state.get("firmware_rules", 0) == 1
	if gam:
		var index := _enemy_index(slot)
		var opposite: Dictionary = _state.enemies[index] if index >= 0 and index < _state.enemies.size() else {}
		if current:
			luck = int(opposite.get("luck", 0)) if int(opposite.get("hp", 0)) > 0 else 0
		elif int(opposite.get("hp", 0)) > 0 and int(opposite.luck) > 0:
			luck = int(opposite.luck)
	var roll := _random()
	var span := 3 if int(actor.luck) > luck else 2
	var first := _remainder(roll, int(actor.luck), 51 * slot if current else 0)
	var second := _remainder(roll, luck, first if current else 0)
	if first + 1 > second and roll % span != 0:
		var id := "6:%d:%d" % [int(carried[0]), int(carried[1])]
		# 0x2f65a debits the victim before 0x03425 calls bag insertion.
		target.carry_goods_raw[2] = int(carried[2]) - 1
		var full := gam and ChapterSession.bag_room(_state.inventory, id) == 0
		if not full:
			_state.inventory[id] = int(_state.inventory.get(id, 0)) + 1
		var event := _actor_event("steal_full" if full else "stolen", target)
		event.goods_id = id
		event.quantity = 0 if full else 1
		_events.append(event)
	else:
		_events.append(_actor_event("steal_failed", target))

static func weapon_throw_damage(goods: Dictionary, ruleset: String = RULESET) -> int:
	var bytes: Array = goods.get("effect_bytes_raw", [])
	if bytes.size() != 8:
		return -1
	var damage := int(bytes[3]) & 127
	# P6 379.85 and 382.45: 嗜血剑 hits for 6522. The candidate C
	# formula adds a spurious 128 for its negative defence byte.
	var mapping := {6: 8192, 7: 4096, 4: 2048, 5: 1024, 0: 512, 1: 256, 2: 128}
	for i in mapping:
		if i == 2 and ruleset == RULESET and goods.get("id") == "6:7:13":
			continue
		if int(bytes[i]) != 0:
			damage |= int(mapping[i])
	return damage

func _throw_weapon(_actor: Dictionary, target: Dictionary, goods: Dictionary) -> void:
	var damage := weapon_throw_damage(goods, _state.ruleset)
	if damage < 0:
		_error = "Weapon throw requires eight original goods effect bytes"
		return
	_change(target, -damage, 0, "weapon_throw")
	_apply_status(target, _status_mask(goods), _rounds(goods), true)

func _check_round_events() -> void:
	for entry in _options.get("round_events", []):
		if int(entry.get("round", 0)) == int(_state.round) and not str(entry.get("event_id", "")) in _state.event_rounds_seen:
			_state.event_rounds_seen.append(str(entry.event_id))
			_state.phase = "event"
			_events.append({"type": "battle_script_event", "event_id": entry.event_id, "round": int(_state.round)})

func _change(actor: Dictionary, hp_delta: int, mp_delta: int, reason: String, defer_drop := false, joint := false) -> void:
	if actor.side == "party":
		if hp_delta < 0:
			if bool(trainer.get("lock_hp", false)):
				hp_delta = 0
			elif float(trainer.get("defense_mult", 1.0)) > 1.0 and reason in ["physical", "magic", "confusion", "throw", "weapon_throw"]:
				hp_delta = -maxi(1, int(round(float(-hp_delta) / float(trainer.defense_mult))))
		if mp_delta < 0 and bool(trainer.get("lock_mp", false)):
			mp_delta = 0
	elif actor.side == "enemies" and hp_delta < 0 and reason in ["physical", "magic", "throw", "weapon_throw"]:
		if bool(trainer.get("one_hit_kill", false)):
			hp_delta = -maxi(int(actor.hp), -hp_delta)
		elif float(trainer.get("damage_mult", 1.0)) > 1.0:
			hp_delta = -maxi(1, int(round(float(-hp_delta) * float(trainer.damage_mult))))
	var old_hp := int(actor.hp)
	var old_mp := int(actor.mp)
	actor.hp = clampi(old_hp + hp_delta, 0, int(actor.max_hp))
	# $25e75 subtracts even when the initiator is sealed or has no MP.
	# Ordinary spells still check their cost before reaching this point.
	if joint or actor.has("joint_overflow"):
		actor.mp = (old_mp + mp_delta) & 0xffff
		if reason == "victory_recovery" or mp_delta > 0:
			actor.mp = mini(int(actor.mp), int(actor.max_mp))
		if int(actor.mp) > int(actor.max_mp):
			actor.joint_overflow = true
		else:
			actor.erase("joint_overflow")
	else:
		actor.mp = clampi(old_mp + mp_delta, 0, int(actor.max_mp))
	if int(actor.hp) != old_hp or int(actor.mp) != old_mp:
		_events.append({"type": "vitals", "side": actor.side, "actor": int(actor.slot), "reason": reason,
			"hp_delta": int(actor.hp) - old_hp, "mp_delta": int(actor.mp) - old_mp, "hp": int(actor.hp), "mp": int(actor.mp)})
	if old_hp > 0 and int(actor.hp) == 0:
		actor.status.clear()
		actor.modifiers.clear()
		_events.append(_actor_event("knocked_out", actor))
		if actor.side == "enemies" and not defer_drop:
			_roll_drop(actor)

## Level tables may end their learning schedule with zero-filled rows. Those
## rows never unlearn skills. Scan the reached prefix, also repairing visibility
## for already affected saves without writing invented resources into them.
func _learned_count(actor: Dictionary) -> int:
	var count := int(actor.get("magic_learn_count",0))
	if actor.get("side", "party") != "party": return count
	var chain: Dictionary = _catalog.get("levelup_chains_by_id",{}).get(str(actor.get("level_chain","")),{})
	var rows: Array = chain.get("levels",chain.get("records",[]))
	for index in rows.size():
		var row: Dictionary = rows[index]
		if int(row.get("level",index+1)) > int(actor.level): break
		count = maxi(count,int(row.get("learn_count",row.get("magic_learn_count",0))))
	return count

func _known_magics(actor: Dictionary) -> Array:
	var chain_id := str(actor.get("magic_chain", ""))
	var chain: Dictionary = _catalog.get("magic_chains_by_id", {}).get(chain_id, {})
	var list: Array = chain.get("magic_ids", chain.get("entries", []))
	if list.is_empty() and actor.has("magic_ids"):
		return actor.magic_ids.duplicate()
	var count := mini(_learned_count(actor), list.size())
	var ids: Array = []
	for item in list.slice(0, count):
		ids.append(str(item.get("id", item.get("magic_id", ""))) if item is Dictionary else str(item))
	for id in actor.get("learned_extra_magic_ids", []):
		if id not in ids:
			ids.append(id)
	return ids

# Resolve only the documented discrepancies. Never edit the imported
# resources in place, since an in-progress v1/v2 battle can still be loaded.
static func resolved_spell(spell: Dictionary, ruleset: String = RULESET, legacy_v3 := false) -> Dictionary:
	if ruleset != RULESET:
		return spell
	match spell.get("id", ""):
		"4:1:11": # 百虫欺天: D4 FE is -300 as signed little endian.
			var bytes := PackedByteArray(spell.get("effect_bytes_raw", []))
			if bytes.size() >= 2:
				var drain := spell.duplicate()
				drain.hp_effect = bytes.decode_s16(0)
				return drain
		"4:1:72":
			# 1.3 GAM $20874 reads $50, a duration with no status bit.
			if not legacy_v3:
				return spell
			var dream := spell.duplicate()
			dream.status_mask = int(spell.get("status_mask", 0)) | STATUS_BITS.sleep
			return dream
		"4:1:79", "4:2:4": # 定影神咒, 疾风步 both specify five turns.
			if int(spell.get("rounds", 0)) == 0:
				var speed_spell := spell.duplicate()
				if legacy_v3:
					speed_spell.rounds = 5
					speed_spell.status_rounds = 5
				else:
					# $23988 calculates a percentage in a temporary, but
					# $23a29 returns the signed original speed instead.
					speed_spell.speed_percent = 100
				return speed_spell
	return spell

func _magic(id: String) -> Dictionary:
	return resolved_spell(_catalog.get("magics_by_id", {}).get(id, {}), _state.get("ruleset", RULESET), not _uses_enemy_rules())

func _resource_type(resource: Dictionary) -> int:
	if resource.has("resource_type"):
		return int(resource.resource_type)
	if resource.has("type"):
		return int(resource.type)
	var pieces := str(resource.get("id", "")).split(":")
	return int(pieces[1]) if pieces.size() == 3 else -1

func _for_all(resource: Dictionary) -> bool:
	return bool(resource.get("target_all", resource.get("all_targets", int(resource.get("effect_mask_raw", 0)) > 15)))

func _cost(resource: Dictionary) -> int:
	return int(resource.get("cost_mp", resource.get("mp_cost", 0)))

func _effect(resource: Dictionary, key: String) -> int:
	return int(resource.get(key, resource.get("effects", {}).get(key, 0)))

func _status_mask(resource: Dictionary) -> int:
	return int(resource.get("status_mask", resource.get("status_mask_raw", resource.get("effect_mask_raw", 0)))) & 15

func _rounds(resource: Dictionary) -> int:
	return int(resource.get("rounds", resource.get("status_rounds", 0)))

func _stat(actor: Dictionary, key: String) -> int:
	return maxi(int(actor[key]) + int(actor.modifiers.get(key, {}).get("value", 0)), 0)

func _has_status(actor: Dictionary, name: String) -> bool:
	return int(actor.status.get(name, 0)) > 0

func _allies(actor: Dictionary) -> Array:
	return _state[actor.side]

func _opponents(actor: Dictionary) -> Array:
	return _state.enemies if actor.side == "party" else _state.party

func _living(group: Array) -> Array:
	var alive: Array = []
	for i in group.size():
		if int(group[i].hp) > 0:
			alive.append(i)
	return alive

func _next_living(group: Array, start: int, source_slots := false) -> int:
	for delta in 3:
		var slot := (start + delta) % 3
		if source_slots:
			slot = _enemy_index(slot)
		if slot >= 0 and slot < group.size() and int(group[slot].hp) > 0:
			return slot
	return -1

func _retarget(group: Array, index: int) -> int:
	if index >= 0 and index < group.size() and int(group[index].hp) > 0:
		return index
	return _next_living(group, 0)

func _level_record(rows: Array, level: int) -> Dictionary:
	for row in rows:
		if int(row.get("level", rows.find(row) + 1)) == level:
			return row
	return {}

func _random() -> int:
	return int(_rng.randi() & 65535)

func _actor_event(kind: String, actor: Dictionary) -> Dictionary:
	return {"type": kind, "side": actor.side, "actor": int(actor.slot)}

func _result() -> Dictionary:
	return {"ok": true, "snapshot": snapshot(), "events": _plain(_events), "next_actor": _next_actor() if _state.get("phase") == "select" else -1}

func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message, "snapshot": snapshot(), "events": []}

func _plain(value: Variant) -> Variant:
	if value is Dictionary:
		var result: Dictionary = {}
		for key in value:
			result[str(key)] = _plain(value[key])
		return result
	if value is Array:
		var result: Array = []
		for item in value:
			result.append(_plain(item))
		return result
	if value is float and is_finite(value) and floor(value) == value:
		return int(value)
	if value is StringName:
		return str(value)
	return value
