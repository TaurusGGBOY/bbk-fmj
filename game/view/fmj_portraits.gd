extends RefCounted
## An illustrated identity is tied to a spoken line, never to the nearest map slot.
const PATH := "res://assets/portraits/"
const PARTY := {"3:1:1": "柳清风", "3:1:2": "慕容小梅", "3:1:3": "袁萍芷"}
var roster: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH + "roster.json"))
var _cache := {}


func portrait(who: String) -> AtlasTexture:
	var key: String = PARTY.get(who, who)
	if not roster.has(key):
		return null
	if not _cache.has(key):
		var row: Array = roster[key]
		var piece := AtlasTexture.new()
		piece.atlas = load(PATH + "ink_%d.png" % int(row[0]))
		piece.region = Rect2(row[1], row[2], row[3], row[4])
		piece.filter_clip = true
		_cache[key] = piece
	return _cache[key]


# Script addresses survive save/restore. Slots, proximity and a generic caption
# such as 游人 do not uniquely identify a speaker during a staged conversation.
const VISITORS := {
	"1:2:1": {482:11, 523:12, 548:13, 579:14, 614:15, 667:16, 710:17},
	"1:5:1": {970:15, 997:16, 1038:17, 1114:13, 1149:14},
	"1:9:1": {1171:13, 1234:13, 1279:14, 1319:15, 1358:16, 1418:17},
	"1:11:1": {327:13, 414:14, 481:15, 569:16, 652:17}
}
const PHARMACIES := ["1:2:3", "1:5:3", "1:7:6", "1:8:4", "1:10:6", "1:11:5"]


func for_line(who: String, token: String) -> AtlasTexture:
	var parts := token.rsplit(":", true, 2)
	if parts.size() == 3:
		var script := parts[0]
		var npc := int(VISITORS.get(script, {}).get(int(parts[1]), 0))
		if who == "掌柜":
			npc = 12 if script in PHARMACIES else 11
		if who == "游人" and script in ["1:7:1", "1:7:2"]:
			npc = 15
		if npc:
			return portrait("npc_%d" % npc)
	return portrait(who)
