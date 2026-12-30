extends Node2D

const Paint = preload("res://app/paint.gd")
const BG := Color("081125")
const PANEL := Color("10213b")
const LIGHT := Color("193854")
const LINE := Color("31506a")
const INK := Color("fff3ce")
const MUTED := Color("b0c6d7")
const MINT := Color("6ce6cd")
const GOLD := Color("ffca73")
const RED := Color("ff805f")
const BLUE := Color("7ccbff")
const DARK := Color("0c1e34")
const CINNABAR := Color("b7382d")
const BRONZE := Color("ac804d")
const SIZE := Vector2(1280,800)
const FONT_PATH := Paint.ROOT + "font/ZhengGeDianHei-16.ttf"
var art := Paint.new()
var body: Font
var title_face: Font
var numeric: Font
var buttons := []
var focus_buttons := []
var pointer := Vector2(-1,-1)
var focus := -1
var info := ""
var info_until := 0

func init_fonts() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var system := SystemFont.new()
	system.font_names = PackedStringArray(["Microsoft YaHei UI","Noto Sans CJK SC","Noto Sans SC","Droid Sans Fallback","SimSun","sans-serif"])
	body = system
	if FileAccess.file_exists(FONT_PATH):
		var pixels := FontFile.new()
		pixels.data = FileAccess.get_file_as_bytes(FONT_PATH)
		pixels.antialiasing = TextServer.FONT_ANTIALIASING_NONE
		pixels.hinting = TextServer.HINTING_NONE
		pixels.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
		pixels.generate_mipmaps = false
		pixels.oversampling = 0.0
		if pixels.has_char("山".unicode_at(0)):
			pixels.fallbacks = [system]
			body = pixels
	elif ResourceLoader.exists(FONT_PATH):
		var res_font := ResourceLoader.load(FONT_PATH) as Font
		if res_font != null and res_font.has_char("山".unicode_at(0)):
			body = res_font
	elif ResourceLoader.exists("res://art/mod/fonts/ri_serif_body.otf"):
		var fallback_font := ResourceLoader.load("res://art/mod/fonts/ri_serif_body.otf") as Font
		if fallback_font != null:
			body = fallback_font
	title_face = body
	numeric = body

func txt(x: float, y: float, value: String, size := 16, color := INK, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, font: Font = null) -> void:
	if font == null:
		font = body
	# The source glyphs fit a 16-pixel grid. Use integer multiples for headings.
	var px := maxi(1,roundi(float(size)/16.0))*16
	var top := y + floorf((size-px)*0.5)
	var baseline := Vector2(x,top + font.get_ascent(px)).round()
	draw_string(font,baseline,value,align,width,px,color)

func centered(x: float, y: float, w: float, value: String, size := 16, color := INK, face: Font = null) -> void:
	txt(x,y,value,size,color,w,HORIZONTAL_ALIGNMENT_CENTER,face)

func right(x: float, y: float, w: float, value: String, size := 16, color := INK, face: Font = null) -> void:
	txt(x,y,value,size,color,w,HORIZONTAL_ALIGNMENT_RIGHT,face)

func block(x: float, y: float, w: float, h: float, color := PANEL, border := Color.TRANSPARENT) -> void:
	var r := Rect2(roundf(x),roundf(y),roundf(w),roundf(h))
	var decorated: bool = art.enabled and color == PANEL and w > 140 and h > 100
	draw_rect(r,Color(color,0.92) if decorated else color)
	if border.a > 0:
		draw_rect(r,border,false,2.0)
	if decorated:
		draw_rect(r,Color(BRONZE,0.68),false,2.0)
		art.filigree(self,r.grow(-4),Color(GOLD,0.72),18)

func rule(x: float, y: float, width: float, color := LINE) -> void:
	draw_rect(Rect2(roundf(x),roundf(y),roundf(width),1),color)

func meter(x: float, y: float, w: float, h: float, ratio: float, color: Color) -> void:
	var fill := roundf(w * clampf(ratio,0,1))
	block(x-1,y-1,w+2,h+2,BG)
	block(x,y,w,h,LINE)
	if fill <= 0:
		return
	block(x,y,fill,h,color)
	if art.enabled and h >= 6:
		block(x,y,fill,2,color.lightened(0.45))
		block(x,y+h-2,fill,2,color.darkened(0.36))

func register(rect: Rect2, action: String) -> bool:
	if action.is_empty():
		return false
	buttons.append({"rect":rect,"action":action})
	return buttons.size() - 1 == focus or rect.has_point(pointer)

func button(x: float, y: float, w: float, h: float, label: String, action: String, primary := false, accent := MINT, size := 16) -> void:
	var hot := register(Rect2(x,y,w,h),action)
	if art.enabled:
		var base := Color("156159") if primary else Color("152b46")
		if primary and accent == GOLD:
			base = Color("73352a")
		if hot:
			base = base.lerp(accent,0.19)
		var outline := accent if hot or primary else Color("55758c")
		block(x,y+3,w,h,Color("040a18"))
		block(x,y,w,h,base,outline)
		block(x+2,y+2,w-4,2,base.lightened(0.24))
		block(x+2,y+h-5,w-4,3,base.darkened(0.36))
		if hot:
			block(x+2,y+4,3,h-9,accent)
		centered(x,y+(h-size)*0.5-2,w,label,size,INK if primary or hot else (GOLD if accent == GOLD else MINT))
		return
	var bg := accent if primary else LIGHT
	if hot:
		bg = accent.lightened(0.16) if primary else LIGHT.lerp(accent,0.18)
	block(x,y,w,h,bg,accent if hot else (accent if primary else LINE))
	centered(x,y+(h-size)*0.5-3,w,label,size,DARK if primary else (INK if hot else accent))
	if hot:
		rule(x,y+h-2,w,INK)

func vp_size() -> Vector2:
	var s := get_viewport_rect().size
	return s if s.x > 1.0 and s.y > 1.0 else SIZE


func notice(message: String) -> void:
	info = message
	info_until = Time.get_ticks_msec() + 2800
	queue_redraw()

func toast() -> void:
	if info.is_empty() or Time.get_ticks_msec() > info_until:
		return
	var vp := vp_size()
	var w := minf(vp.x - 32.0, body.get_string_size(info, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 64.0)
	var x := (vp.x - w) * 0.5
	if "brotato" in self and self.brotato != null and self.brotato.th != null and self.brotato.th.is_mcs() and self.brotato.th.ui_tex("jade_tab") != null:
		var r := Rect2(x, vp.y - 36.0, w, 32.0)
		draw_texture_rect(self.brotato.th.ui_tex("jade_tab"), r, false, Color.WHITE)
		self.brotato.th.txt_center(self, "bold", r, info, 12, self.brotato.th.c("ink_title"))
		return
	var y := vp.y - 28.0
	block(x, y, w, 25, Color("102628"), Color("a58b58"))
	centered(x, y + 4, w, info, 16, INK)

func background() -> void:
	buttons.clear()
	var vp := vp_size()
	draw_rect(Rect2(Vector2.ZERO, vp), BG)
	if art.enabled:
		return
	for i in range(0, int(vp.x) + 1, 80):
		draw_line(Vector2(i, 0), Vector2(i, vp.y), Color(LINE, 0.16))
	for i in range(0, int(vp.y) + 1, 80):
		rule(0, i, vp.x, Color(LINE, 0.16))

func backdrop(id: String, shade_alpha := 0.74) -> void:
	var frame := Rect2(Vector2.ZERO, vp_size())
	if art.scene(self, id, frame):
		draw_rect(frame, Color(BG, shade_alpha))
		art.fade(self, frame, Color(BG, 0.07), Color(BG, 0.82))

func token(key: String, x: float, y: float, size: float) -> void:
	art.icon(self,key,Vector2(x,y),Vector2.ONE*size)

func heading(section: String, title: String, subtitle: String) -> void:
	txt(56,34,section,15,MINT)
	txt(54,63,title,38,INK,-1,HORIZONTAL_ALIGNMENT_LEFT,title_face)
	txt(57,126,subtitle,16,MUTED)

func time_label(ticks: int) -> String:
	var seconds := ceili(ticks/60.0)
	return "%02d:%02d" % [floori(seconds/60.0),seconds%60]

func food_label(catalog, amounts: Dictionary) -> String:
	var parts := PackedStringArray()
	for key in amounts:
		if amounts[key] <= 0:
			continue
		var label: String = {"heal":"生命","stones":"元石"}.get(key,"")
		if label.is_empty():
			label = catalog.offers[key].name
		parts.append("%s ×%d" % [label,amounts[key]])
	return "  ·  ".join(parts)

func condition(item: Dictionary) -> String:
	var text: String = ["饱足","虚弱","休眠"][item.hunger]
	return "受伤 · " + text if item.injured else text

func top_actions(can_save: bool) -> void:
	button(780,44,104,39,"F2  蛊谱","guide")
	if can_save:
		button(894,44,104,39,"F5  保存","save")
	button(1008,44,104,39,"F9  读取","load")
	button(1122,44,104,39,"F1  帮助","help")

func footer(text: String) -> void:
	rule(56,730,1168)
	txt(56,752,text,15,MUTED)

func shade() -> void:
	buttons.clear()
	draw_rect(Rect2(Vector2.ZERO, vp_size()), Color(0.015, 0.042, 0.052, 0.84))
