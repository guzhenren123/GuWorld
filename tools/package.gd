extends SceneTree

const ModCatalog = preload("res://rules/brotato/mod_catalog.gd")
var version: String = ProjectSettings.get_setting("application/config/version")
var bundle_dir := "res://exports/GuWorld-" + version + "/"
const NAME := "Godot_v4.8-stable_win64"
var packed := 0
var arena_grounds: Array[String] = []
var pack := PCKPacker.new()

func _initialize() -> void:
	var is_test := OS.get_cmdline_user_args().has("--test")
	if is_test:
		var stamp := Time.get_datetime_string_from_system().replace("-", "").replace(":", "").replace("T", "-")
		bundle_dir = "res://exports/GuWorld-Test-" + version + "-" + stamp + "/"
		if DirAccess.dir_exists_absolute(bundle_dir):
			push_error("Test bundle already exists: " + bundle_dir)
			quit(1)
			return
	var defs := ModCatalog.new()
	if not defs.load_all() or not OS.has_feature("windows") or Engine.get_version_info().hex != 0x040800:
		push_error("This local test bundle expects Godot 4.8 on Windows.")
		quit(1)
		return
	if DirAccess.make_dir_recursive_absolute(bundle_dir) != OK:
		quit(1)
		return
	if pack.pck_start(bundle_dir+"GuWorld.pck") != OK or not _add("res://project.godot"):
		quit(1)
		return
	for arena in defs.arenas:
		arena_grounds.append(str(arena.ground_art))
	for folder in ["app","rules","content","adapters","art/pixel","art/mod","art/ui_mcs","audio/bgm"]:
		if not _walk("res://"+folder):
			quit(1)
			return
	if not _bundle_font_notice():
		push_error("Could not include art/pixel/font/OFL.txt from the working tree or Git.")
		quit(1)
		return
	if pack.flush() != OK:
		quit(1)
		return
	if DirAccess.copy_absolute("res://.tools/bin/"+NAME+".exe",bundle_dir+NAME+".exe") != OK:
		quit(1)
		return
	var launcher := FileAccess.open(bundle_dir+"play.cmd",FileAccess.WRITE)
	var save_override := "setlocal\r\nset \"APPDATA=%~dp0userdata\"\r\n" if is_test else ""
	launcher.store_string("@echo off\r\n" + save_override + "cd /d \"%~dp0\"\r\nstart \"\" \"%~dp0"+NAME+".exe\" --main-pack \"%~dp0GuWorld.pck\"\r\n")
	launcher.close()
	var license := FileAccess.open(bundle_dir+"Godot-LICENSES.txt",FileAccess.WRITE)
	license.store_line(Engine.get_license_text())
	for part in Engine.get_copyright_info():
		license.store_line(JSON.stringify(part,"  "))
	var texts := Engine.get_license_info()
	for key in texts:
		license.store_line(key)
		license.store_line(texts[key])
	license.close()
	var notes := FileAccess.open(bundle_dir+"试玩说明.txt",FileAccess.WRITE)
	notes.store_string("\ufeff蛊界土豆兄弟（GuWorld "+version+"）纯 MOD 独立试玩版\r\n\r\n【启动方式】\r\n请完整解压本压缩包后，双击目录内的 play.cmd 即可启动游戏。\r\n\r\n【核心操作】\r\n- WASD：走位移动\r\n- 空格或 Shift 腾挪，Q 护体，E 或 C 控敌\r\n- 按住左键朝鼠标方向持续催蛊，M 切换心念御蛊和自发御蛊\r\n- 右键优先催杀招，否则使用散手。1–4 指定杀招，凝招时可按 Q 稳招\r\n- R 元海潮涌，T 碎石补元，X 切换越阶强催\r\n- 金圈敌人剩三成气血时双蛊分飞，七秒内靠近一只，按 F 炼化\r\n- 波次间打开「蛊师宝鉴」：空窍破转、道痕流派（含 RPG 天赋星图自由洗点）、炼蛊、魂魄温养、赌石\r\n\r\n【常用快捷键】\r\n- F10：画面 / 分辨率 / 音量 / 主题设置\r\n- F11 / Alt+Enter：一键切换全屏 / 窗口\r\n- F8：开关背景音乐（BGM）　　B：开关战斗音效\r\n- F1：修行手册与帮助　　F3：切换美术视图　　V：开关战斗特效\r\n- F5：手动保存　　F9：读取存档（每波结束自动保存）\r\n- H：蛊师列传与形貌切换\r\n\r\n【说明】\r\n本目录包含 Godot 4.8 Windows 引擎及全部游戏资源包，请保留目录内全部文件。\r\n原著设定及专名仅供内部试玩测试，未核实发行授权。Godot 许可见 Godot-LICENSES.txt，字体许可见 Font-OFL.txt。\r\n")
	if is_test:
		notes.store_string("\r\n【本次测试】\r\n- 青茅山第一波可夺雷盾蛊或雷翼蛊。炼成消耗 36 真元，方源瞬炼，其他蛊师需在圈内护持。\r\n- 月光蛊连发月刃，白豕蛊近战淬体，冰刃风暴越转越强。\r\n- 已收录分光剑蛊、剑衣蛊、引锋蛊和三才截锋阵。\r\n- 六套人物动作和全套怪物图集已更新，怪物等级看血条颜色。\r\n- 测试存档与设置写入解压目录内的 userdata。\r\n")
	notes.close()
	print("Local bundle ",packed," files, ",ProjectSettings.globalize_path(bundle_dir))
	quit(0)

func _bundle_font_notice() -> bool:
	var path := "art/pixel/font/OFL.txt"
	var dest := bundle_dir + "Font-OFL.txt"
	if FileAccess.file_exists("res://" + path):
		# _walk already included the local copy in the PCK.
		return DirAccess.copy_absolute("res://" + path, dest) == OK
	# A sparse checkout may omit the notice. Write only into the bundle.
	var output := []
	var args := ["-C", ProjectSettings.globalize_path("res://"), "cat-file", "blob", "HEAD:" + path]
	if OS.execute("git", args, output) != 0 or output.is_empty() or str(output[0]).strip_edges().is_empty():
		return false
	var file := FileAccess.open(dest, FileAccess.WRITE)
	if file == null or not file.store_string(output[0]):
		return false
	file.close()
	packed += 1
	return pack.add_file("res://" + path, dest) == OK

func _add(path: String) -> bool:
	packed += 1
	return pack.add_file(path,path) == OK

func _walk(path: String) -> bool:
	for file in DirAccess.get_files_at(path):
		# Keep legacy source art available to the importer without shipping both generations.
		if path == "res://art/mod/arenas" and file.ends_with("_ground_art.png") and path.path_join(file) not in arena_grounds:
			continue
		if path == "res://art/mod/hub" and file == "hub_ground.png":
			continue
		if file.get_extension() in ["gd","tscn","gdshader","json","png","ttf","otf","txt","mp3","ogg"] and not _add(path.path_join(file)):
			return false
	for folder in DirAccess.get_directories_at(path):
		if not _walk(path.path_join(folder)):
			return false
	return true
