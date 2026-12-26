extends SceneTree
## The standalone save switch in GUT 1:0:6 is outside the opening path.


func _initialize() -> void:
	var content := ChapterContent.new()
	var session := ChapterSession.new(content)
	if not content.load_file("res://data/game/classic.json").ok or not session.start_new().ok:
		quit(1)
		return
	session.runtime().request = {}
	for pick in [1, -1, 0]:
		session._start_script("1:0:6")
		var result := session.pump()
		var menu := session.request()
		if not result.ok or menu.get("choices") != ["允许存盘", "禁止存盘"]:
			quit(1)
			return
		if not session.respond({"choice":pick, "token":menu.token}).ok or not session.ready():
			quit(1)
			return
		if session.runtime().save_enabled != (pick == 0):
			quit(1)
			return
	print("FMJ_MENU_PASS")
	quit()
