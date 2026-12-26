class_name ChapterItemDetails
extends RefCounted
## Shared read-only player descriptions. Values follow ChapterCombat, not prose parsing.

const Combat = preload("res://src/chapter1/chapter_combat.gd")
const SLOT_NAMES := ["佩饰一", "佩饰二", "护腕", "鞋履", "武器", "衣服", "披风", "头饰"]
const STAT_NAMES := {"max_hp": "生命上限", "max_mp": "真气上限", "attack": "攻击", "defense": "防御", "speed": "身法", "lingli": "灵力", "luck": "吉运", "hp_per_round": "每回合生命", "mp_per_round": "每回合真气"}
const STATUS_NAMES := {8: "中毒", 4: "混乱", 2: "封魔", 1: "昏睡"}

static func goods_kind_name(goods: Dictionary) -> String:
	return str({1: "头饰", 2: "衣服", 3: "鞋履", 4: "披风", 5: "护腕", 6: "佩饰", 7: "武器", 8: "投掷道具", 9: "恢复药品", 10: "复苏药品", 11: "成长药品", 12: "战斗增益", 13: "特殊道具", 14: "剧情物品"}.get(_kind(goods), "物品"))

static func slot_name(slot: int) -> String:
	return SLOT_NAMES[slot] if slot >= 0 and slot < SLOT_NAMES.size() else "装备栏"

# The 1.3 descriptions disagree with the bonuses at $2111f. Keep both
# visible in the shop and before confirming a swap, including on worn gear.
static func gear_note(goods: Dictionary) -> String:
	match goods.get("id"):
		"6:1:2":
			return "1.3 实效  防御 " + _signed(Combat.equipment_bonus(goods, "defense"))
		"6:1:6":
			return "1.3 实效  身法 %s，灵力不变" % _signed(Combat.equipment_bonus(goods, "speed"))
		"6:2:13":
			return "1.3 实效  攻击 %s、防御 %s" % [_signed(Combat.equipment_bonus(goods, "attack")), _signed(Combat.equipment_bonus(goods, "defense"))]
	return ""

static func goods_text(goods: Dictionary, ruleset: String = Combat.RULESET) -> String:
	if goods.is_empty(): return "暂无物品资料。"
	var lines: Array[String] = [_description(goods), "类型：" + goods_kind_name(goods)]
	var kind := _kind(goods)
	if kind >= 1 and kind <= 7:
		var note := gear_note(goods)
		if not note.is_empty():
			lines[0] = "原文  " + lines[0]
			lines.push_front(note)
		var bonuses := _stat_effects(goods)
		lines.append("装备属性：" + ("、".join(bonuses) if not bonuses.is_empty() else "无基础属性变化"))
		if kind == 6:
			lines.append("位置：佩饰一或佩饰二，可选择替换位置。")
		if kind in [1, 2, 3, 4, 5] and _mask(goods) != 0:
			lines.append("免疫：" + _statuses(_mask(goods)))
		if kind == 7:
			if _mask(goods) != 0: lines.append("攻击有机会附加：" + _statuses(_mask(goods)) + _status_duration(goods))
			var damage := Combat.weapon_throw_damage(goods, ruleset)
			if damage >= 0: lines.append("战斗投掷：消耗一件，对%s造成 %d 生命伤害。" % [_target(goods, false), damage])
	elif kind == 8:
		lines.append("战斗投掷 · " + _target(goods, false) + " · 消耗一件")
		_append_damage(lines, goods, false)
		if _mask(goods) != 0: lines.append("有机会附加：" + _statuses(_mask(goods)) + _status_duration(goods))
	elif kind == 9:
		lines.append("探索、战斗均可使用 · " + _target(goods, true) + " · 仅对存活目标生效")
		var effects: Array[String] = []
		for stat in ["hp", "mp"]:
			var amount := _effect(goods, stat + "_effect")
			if amount != 0: effects.append("%s%s %d" % ["恢复" if amount > 0 else "减少", "生命" if stat == "hp" else "真气", absi(amount)])
		if not effects.is_empty(): lines.append("效果：" + "、".join(effects) + "，不超过当前上限。")
		if _mask(goods) != 0: lines.append("解除：" + _statuses(_mask(goods)))
	elif kind == 10:
		lines.append("探索、战斗均可使用 · " + _target(goods, true) + " · 仅对倒地目标生效")
		lines.append("复苏并恢复最大生命的 %d%%（向下取整）。" % int(goods.get("restore_percent_raw", _effect(goods, "hp_effect"))))
	elif kind == 11:
		lines.append("探索、战斗均可使用 · " + _target(goods, true))
		var changes := _stat_effects(goods)
		lines.append("永久改变：" + ("、".join(changes) if not changes.is_empty() else "无基础属性变化"))
		lines.append("提高生命或真气上限时，不同时恢复当前值。")
	elif kind == 12:
		lines.append("仅战斗中使用 · " + _target(goods, true))
		_append_modifiers(lines, goods, 1)
	elif kind == 13:
		lines.append("特殊用途：按当前场景的剧情条件使用。")
	elif kind == 14:
		lines.append("剧情用途：由相应事件使用，可在此查看说明。")
	if kind in [8, 9, 10, 11, 12]: lines.append("每次使用消耗一件；全体效果也只消耗一件。" if _for_all(goods) else "每次使用消耗一件。")
	return "\n".join(lines)

# Absorption and percentage changes use the later battle revision. The
# zero-duration speed effects predate it and still apply in partial v3 saves.
static func magic_description(spell: Dictionary, ruleset: String = Combat.RULESET, old_battle := false, old_effects := false) -> String:
	var text := str(spell.get("description", "")).strip_edges()
	if spell.get("id") == "4:1:72" and not (ruleset == Combat.RULESET and old_battle):
		text += "\n1.3 版施展此术会消耗真气，目标不会昏睡。"
	if ruleset != Combat.RULESET or old_battle: return text
	var note := ""
	if spell.get("id") in ["4:1:79", "4:2:4"]:
		var effect := "有机会使身法降为 0" if spell.id == "4:1:79" else "身法加倍"
		note = effect + "，直至被替换或战斗结束。"
	elif not old_effects and spell.get("id") == "4:1:11":
		note = "每人基础吸取 300 点，受双方灵力、防御和剩余生命影响。"
	elif not old_effects and _kind(spell) in [1,2]:
		var parts: Array[String] = []
		for stat in ["attack", "defense", "speed"]:
			if int(spell.get(stat + "_percent", 0)) != 0:
				parts.append(STAT_NAMES[stat] + ("加倍" if _kind(spell) == 2 else "降为 0"))
		if not parts.is_empty():
			note = "有机会使" if _kind(spell) == 1 else ""
			note += "%s，持续 %d 回合，替换同属性效果。" % ["、".join(parts), _rounds(spell)]
	if note.is_empty(): return text
	return "1.3 实效  " + note + ("\n原文  " + text if not text.is_empty() else "")

static func magic_text(source: Dictionary, ruleset: String = Combat.RULESET, old_battle := false, old_effects := false) -> String:
	var spell := Combat.resolved_spell(source, ruleset, old_battle)
	if spell.is_empty(): return "暂无术法资料。"
	var kind := _kind(spell)
	var gam := ruleset == Combat.RULESET and not old_battle and not old_effects
	var text := magic_description(spell, ruleset, old_battle, old_effects)
	var lines: Array[String] = [text if not text.is_empty() else _description(spell), "真气消耗：%d" % int(spell.get("cost_mp", spell.get("mp_cost", 0)))]
	lines.append(("探索、战斗均可施展" if kind in [3, 4] else "仅战斗中施展") + " · " + _target(spell, kind in [2, 3, 4]))
	match kind:
		1:
			if not gam or spell.get("id") != "4:1:11": _append_damage(lines, spell, true)
			if _mask(spell) != 0: lines.append("有机会附加：" + _statuses(_mask(spell)) + _status_duration(spell, old_battle or ruleset != Combat.RULESET))
			if not gam: _append_modifiers(lines, spell, -1)
		2:
			if not gam: _append_modifiers(lines, spell, 1)
			lines.append("仅对存活目标生效。")
		3:
			if _effect(spell, "hp_effect") != 0: lines.append("恢复生命 %d，不超过当前生命上限。" % _effect(spell, "hp_effect"))
			if _mask(spell) != 0: lines.append("解除：" + _statuses(_mask(spell)))
			lines.append("仅对存活目标生效。")
		4:
			lines.append("复苏并恢复最大生命的 %d%%（向下取整）；仅对倒地目标生效。" % _effect(spell, "hp_effect"))
		5:
			lines.append("尝试取得敌人携带的物品，成功率受双方吉运影响。")
	lines.append("施法者须存活、未被封魔且真气足够。")
	return "\n".join(lines)

static func usable_actors_text(content: ChapterContent, goods: Dictionary) -> String:
	if _kind(goods) < 1 or _kind(goods) > 7: return ""
	var names: Array[String] = []
	var ids := content.actors.keys()
	ids.sort()
	for id in ids:
		var actor: Dictionary = content.actors[id]
		if _kind(actor) != 1: continue
		var number := int(actor.get("index", str(id).get_slice(":", 2)))
		if number > 0 and (int(goods.get("enable_mask_raw", 0)) & (1 << (number - 1))): names.append(str(actor.get("name", "角色")))
	return "可装备：" + ("、".join(names) if not names.is_empty() else "当前角色目录中无人可装备")

static func equipment_preview(content: ChapterContent, actor: Dictionary, inventory: Dictionary, id: String, slot: int = -1) -> Dictionary:
	# Only the incoming and worn records are needed; avoid copying the entire chapter on focus changes.
	var catalog: Dictionary = {}
	var equipment: Array = actor.get("equipment_ids", ["", "", "", "", "", "", "", ""])
	for item_id in equipment + [id]:
		if content.goods.has(str(item_id)): catalog[str(item_id)] = content.goods[str(item_id)]
	var combat := Combat.new()
	combat.configure({"goods_by_id": catalog})
	var result: Dictionary = combat.equip_actor(actor.duplicate(true), inventory.duplicate(true), id, slot)
	if not result.ok:
		var error := _equipment_error(str(result.error))
		return {"ok": false, "text": error, "slot": slot, "error": error, "changes": []}
	var selected_slot := slot
	if selected_slot < 0 and not id.is_empty():
		var kind := _kind(content.goods[id])
		selected_slot = (0 if str(equipment[0]).is_empty() else 1) if kind == 6 else int({1: 7, 2: 5, 3: 3, 4: 6, 5: 2, 7: 4}.get(kind, -1))
	var old_id := str(equipment[selected_slot])
	var old_name := str(content.goods.get(old_id, {}).get("name", "空位"))
	var new_name := str(content.goods.get(id, {}).get("name", "空位"))
	var lines: Array[String] = ["%s：%s → %s" % [slot_name(selected_slot), old_name, new_name]]
	if Combat.has_legacy_crown(actor, old_id):
		lines.append("此存档保留紫金冠的攻击 +132。卸下再穿戴时，攻击改为 -4。")
	var changes: Array = []
	for key in STAT_NAMES:
		var before := int(actor.get(key, 0))
		var after := int(result.actor.get(key, 0))
		if before != after:
			changes.append({"stat": key, "before": before, "after": after, "delta": after - before})
			lines.append("%s  %d → %d（%s）" % [STAT_NAMES[key], before, after, _signed(after - before)])
	if changes.is_empty(): lines.append("基础属性不变。")
	for stat in ["hp", "mp"]:
		if int(actor.get(stat, 0)) != int(result.actor.get(stat, 0)):
			lines.append("当前%s将调整为 %d。" % ["生命" if stat == "hp" else "真气", int(result.actor.get(stat, 0))])
	var before_mask := int(actor.get("immune_mask_raw", 0)) & 15
	var after_mask := int(result.actor.get("immune_mask_raw", 0)) & 15
	if before_mask != after_mask: lines.append("免疫：%s → %s" % [_statuses(before_mask), _statuses(after_mask)])
	if selected_slot == 4:
		var old_attack_mask := int(actor.get("attack_mask_raw", 0)) & 15
		var new_attack_mask := int(result.actor.get("attack_mask_raw", 0)) & 15
		if old_attack_mask != new_attack_mask: lines.append("攻击附加：%s → %s" % [_statuses(old_attack_mask), _statuses(new_attack_mask)])
	return {"ok": true, "text": "\n".join(lines), "slot": selected_slot, "error": "", "changes": changes, "actor": result.actor, "inventory": result.inventory, "old_id": old_id}

static func _description(resource: Dictionary) -> String:
	var description := str(resource.get("description", "")).strip_edges()
	return description if not description.is_empty() else "暂无文字说明，具体效果见下方。"

static func _stat_effects(goods: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for stat in STAT_NAMES:
		if _kind(goods) == 11 and stat not in Combat.STAT_KEYS: continue
		var amount: int
		if _kind(goods) == 11: amount = int(goods.get(stat + "_effect", goods.get(stat, 0)))
		else: amount = Combat.equipment_bonus(goods, stat)
		if amount != 0: out.append(STAT_NAMES[stat] + " " + _signed(amount))
	return out

static func _append_damage(lines: Array[String], resource: Dictionary, is_magic: bool) -> void:
	for stat in ["hp", "mp"]:
		var amount := _effect(resource, stat + "_effect")
		if amount == 0: continue
		var name := "生命" if stat == "hp" else "真气"
		lines.append("%s%s伤害 %d%s" % ["基础" if is_magic else "", name, absi(amount), "，并吸取至施用者。" if amount < 0 else "。"])
	if is_magic and resource.get("id") == "4:1:11" and _effect(resource, "hp_effect") == -300:
		lines.append("每人最多吸取 300 点，受防御和剩余生命限制。")
	elif is_magic:
		lines.append("实际伤害受双方灵力、命中和战斗状态影响。")

static func _append_modifiers(lines: Array[String], resource: Dictionary, direction: int) -> void:
	if resource.get("id") in ["4:1:79", "4:2:4"] and int(resource.get("speed_percent", 0)) == 100:
		return # Already described with the original duration behavior above.
	var parts: Array[String] = []
	for stat in ["attack", "defense", "speed"]:
		var percent := int(resource.get(stat + "_percent", 0)) * direction
		if percent != 0: parts.append(STAT_NAMES[stat] + " " + _signed(percent) + "%")
	if not parts.is_empty(): lines.append("战斗效果：%s，持续 %d 回合；同属性增益或减益会被替换。" % ["、".join(parts), _rounds(resource)])

static func _equipment_error(error: String) -> String:
	if "restriction excludes" in error: return "此角色不能装备这件物品。"
	if "absent from inventory" in error: return "行囊中没有这件装备。"
	if "not equipment" in error: return "这件物品不能装备。"
	if "Decoration must" in error: return "佩饰只能放入佩饰一或佩饰二。"
	if "does not match" in error: return "这件装备与所选位置不符。"
	if "slot is required" in error: return "请先选择要卸下的装备位置。"
	return "装备资料不完整，暂时无法替换。"

static func _target(resource: Dictionary, ally: bool) -> String:
	return ("我方全体" if ally else "敌方全体") if _for_all(resource) else ("我方单体" if ally else "敌方单体")

static func _statuses(mask: int) -> String:
	var names: Array[String] = []
	for bit in STATUS_NAMES:
		if mask & int(bit): names.append(STATUS_NAMES[bit])
	return "、".join(names) if not names.is_empty() else "无"

static func _status_duration(resource: Dictionary, old_battle := true) -> String:
	return "（%d 回合）。" % (_rounds(resource) if _rounds(resource) > 0 else (256 if old_battle else 1))

static func _signed(value: int) -> String:
	return ("+" if value >= 0 else "") + str(value)

static func _kind(resource: Dictionary) -> int:
	return int(resource.get("resource_type", resource.get("type", str(resource.get("id", "")).get_slice(":", 1))))

static func _for_all(resource: Dictionary) -> bool:
	return bool(resource.get("target_all", resource.get("all_targets", int(resource.get("effect_mask_raw", 0)) > 15)))

static func _effect(resource: Dictionary, key: String) -> int:
	return int(resource.get(key, resource.get("effects", {}).get(key, 0)))

static func _mask(resource: Dictionary) -> int:
	return int(resource.get("status_mask", resource.get("status_mask_raw", resource.get("effect_mask_raw", 0)))) & 15

static func _rounds(resource: Dictionary) -> int:
	return int(resource.get("rounds", resource.get("status_rounds", 0)))
