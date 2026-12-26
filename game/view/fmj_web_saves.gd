extends SaveStore
## Web-only UI bridge. No paths or JavaScript source come from the imported file.
const PACK := "fmj-chapter1-candidate"
var app
var _browser: JavaScriptObject
var _checked: JavaScriptObject
var _chosen: JavaScriptObject
var _slot := 0
var _panel: WeakRef
var _saving := false
var awaiting_notice := false


func _init(owner) -> void:
	super("user://chapter1-saves")
	app = owner
	JavaScriptBridge.eval(FileAccess.get_file_as_string("res://web/local_saves.js"), true)
	_browser = JavaScriptBridge.get_interface("fmjLocal")
	_checked = JavaScriptBridge.create_callback(_verified)
	_chosen = JavaScriptBridge.create_callback(_selected)


func save_slot(slot: int, snapshot: Dictionary) -> Dictionary:
	var result := super(slot, snapshot)
	if result.ok:
		var path := _slot_path(slot)
		awaiting_notice = true
		_browser.verify(path, FileAccess.get_file_as_string(path), _checked)
	return result


func _verified(args: Array) -> void:
	var slot := str(args[0]).get_file().get_basename().right(2).to_int()
	app._toast(("已保存至本机浏览器  ·  存档 %d" % slot) if args[1] else "未能确认本机保存，请导出存档")


func download(slot: int) -> void:
	var result := load_slot(slot, PACK, app.content.identity)
	if not result.ok:
		app._toast("此卷没有可用存档")
		return
	var path := _slot_path(slot) + (".bak" if result.recovered else "")
	JavaScriptBridge.download_buffer(
		FileAccess.get_file_as_bytes(path), "FMJ-%02d.json" % slot, "application/json"
	)


func choose(panel: Panel, slot: int, saving: bool) -> void:
	_panel = weakref(panel)
	_slot = slot
	_saving = saving
	_browser.choose(MAX_FILE_BYTES, _chosen)


func _selected(args: Array) -> void:
	var p = _panel.get_ref()
	if not p or not p.is_inside_tree():
		return
	var result := decode_backup(str(args[0]), PACK, app.content.identity)
	if not result.ok or not ChapterSession.new(app.content).restore_snapshot(result.value).ok:
		app._toast("存档无效或版本不符，原存档保留")
		return
	# A valid retry can arrive before the previous error toast expires.
	app.toast_time = 0.
	app.notice.hide()
	var record: Dictionary = result.value
	var title: String = app.content.display_scene_name(record)
	var detail := "即将写入「%s」。已有存档保留一份备份。\n不会自动读取或改变当前游戏。" % title
	app._confirm("ImportConfirm","导入至存档 %d？" % _slot,detail,"确认导入",
		_install.bind(_slot,record,_saving),app.pages.slots.bind(_saving,"导入存档",_slot))


func _install(slot: int, record: Dictionary, saving: bool) -> void:
	var result := save_slot(slot, record)
	app._save_menu(saving)
	app._toast("正在保存" if result.ok else app._save_failure_message(str(result.error)))
