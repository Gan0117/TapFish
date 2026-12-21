class_name FishdexScene
extends Control
## Fishdex collection view with Season, Biome, and Rarity filters.
## Undiscovered species appear as silhouettes with habitat/season/time hints.
## Discovered species show crisp sprites, S/M/L checkmarks, total caught, and description.

signal sfx_requested(sfx_name: String, pitch_scale: float)

const FISH_DIR: String = "res://assets/art/fish/"
const SILHOUETTE_PATH: String = "res://assets/art/fish/fish_silhouette.png"

const RARITY_COLORS: Dictionary = {
	"common": Color(0.55, 0.50, 0.42, 1.0),
	"rare": Color(0.24, 0.53, 0.85, 1.0),
	"legendary": Color(0.88, 0.62, 0.14, 1.0),
}

const SEASON_KEYS: Array[String] = ["", "spring", "summer", "autumn", "winter"]
const SEASON_LABELS: Array[String] = ["All Seasons", "Spring", "Summer", "Autumn", "Winter"]
const BIOME_KEYS: Array[String] = ["", "biome_pond", "biome_river", "biome_ocean"]
const BIOME_LABELS: Array[String] = ["All Biomes", "Pond", "River", "Ocean"]
const RARITY_KEYS: Array[String] = ["", "common", "rare", "legendary"]
const RARITY_LABELS: Array[String] = ["All Rarities", "Common", "Rare", "Legendary"]

@onready var progress_label: Label = $MainVBox/SummaryCard/SummaryVBox/ProgressLabel
@onready var progress_bar: ProgressBar = $MainVBox/SummaryCard/SummaryVBox/ProgressBar
@onready var season_filter: OptionButton = $MainVBox/FilterRow/SeasonFilter
@onready var biome_filter: OptionButton = $MainVBox/FilterRow/BiomeFilter
@onready var rarity_filter: OptionButton = $MainVBox/FilterRow/RarityFilter
@onready var dex_list: VBoxContainer = $MainVBox/DexScroll/DexList
@onready var empty_label: Label = $MainVBox/EmptyLabel


func _ready() -> void:
	_populate_filters()
	season_filter.item_selected.connect(_on_filter_changed)
	biome_filter.item_selected.connect(_on_filter_changed)
	rarity_filter.item_selected.connect(_on_filter_changed)

	EventBus.fish_caught.connect(func(_r: Dictionary) -> void: _on_data_changed())
	EventBus.inventory_changed.connect(_on_data_changed)
	refresh()


func _populate_filters() -> void:
	season_filter.clear()
	for label_txt: String in SEASON_LABELS:
		season_filter.add_item(label_txt)

	biome_filter.clear()
	for label_txt: String in BIOME_LABELS:
		biome_filter.add_item(label_txt)

	rarity_filter.clear()
	for label_txt: String in RARITY_LABELS:
		rarity_filter.add_item(label_txt)


func _on_filter_changed(_idx: int) -> void:
	sfx_requested.emit("ui_click", 1.0)
	refresh()


func _on_data_changed() -> void:
	if visible:
		refresh()


## Rebuilds the Fishdex summary and filtered species list.
func refresh() -> void:
	if AppContainer.content_db == null or AppContainer.player_state == null:
		return

	var total_species: int = AppContainer.content_db.get_all_fish().size()
	var discovered_count: int = AppContainer.player_state.get_unique_species_count()
	progress_label.text = "Fishdex: %d / %d Discovered" % [discovered_count, total_species]
	progress_bar.max_value = maxf(1.0, float(total_species))
	progress_bar.value = float(discovered_count)

	var sel_season: String = SEASON_KEYS[clampi(season_filter.selected, 0, SEASON_KEYS.size() - 1)]
	var sel_biome: String = BIOME_KEYS[clampi(biome_filter.selected, 0, BIOME_KEYS.size() - 1)]
	var sel_rarity: String = RARITY_KEYS[clampi(rarity_filter.selected, 0, RARITY_KEYS.size() - 1)]

	for child: Node in dex_list.get_children():
		child.queue_free()

	var filtered: Array[Dictionary] = AppContainer.content_db.filter_fish_for_dex(sel_biome, sel_season, sel_rarity)
	empty_label.visible = filtered.is_empty()

	var entries: Dictionary = AppContainer.player_state.fishdex_entries
	for species: Dictionary in filtered:
		var species_id: String = String(species.get("id", ""))
		var discovered: bool = entries.has(species_id)
		var entry_data: Dictionary = entries.get(species_id, {}) if discovered else {}
		dex_list.add_child(_build_dex_card(species, discovered, entry_data))


func _build_dex_card(species: Dictionary, discovered: bool, entry_data: Dictionary) -> PanelContainer:
	var species_id: String = String(species.get("id", ""))
	var species_name: String = String(species.get("name", species_id))
	var rarity: String = String(species.get("rarity", "common"))
	var desc: String = String(species.get("description", ""))

	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_card_style(discovered))

	var hbox: HBoxContainer = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	card.add_child(hbox)

	var icon_frame: PanelContainer = PanelContainer.new()
	var frame_sb: StyleBoxFlat = StyleBoxFlat.new()
	frame_sb.bg_color = Color(0.24, 0.34, 0.44, 0.22) if discovered else Color(0.18, 0.16, 0.15, 0.35)
	frame_sb.border_width_left = 1
	frame_sb.border_width_top = 1
	frame_sb.border_width_right = 1
	frame_sb.border_width_bottom = 1
	frame_sb.border_color = Color(0.45, 0.28, 0.16, 0.8)
	frame_sb.content_margin_left = 4.0
	frame_sb.content_margin_right = 4.0
	frame_sb.content_margin_top = 4.0
	frame_sb.content_margin_bottom = 4.0
	frame_sb.corner_radius_top_left = 3
	frame_sb.corner_radius_top_right = 3
	frame_sb.corner_radius_bottom_left = 3
	frame_sb.corner_radius_bottom_right = 3
	frame_sb.anti_aliasing = false
	icon_frame.add_theme_stylebox_override("panel", frame_sb)
	icon_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(icon_frame)

	var icon: TextureRect = TextureRect.new()
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(44, 44)
	if discovered:
		icon.texture = _load_texture(FISH_DIR + species_id + ".png")
	else:
		icon.texture = _load_texture(SILHOUETTE_PATH)
		icon.modulate = Color(0.15, 0.14, 0.18, 0.90)
	icon_frame.add_child(icon)

	var info_col: VBoxContainer = VBoxContainer.new()
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.add_theme_constant_override("separation", 3)
	hbox.add_child(info_col)

	# Title row + rarity pill
	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	info_col.add_child(title_row)

	var name_lbl: Label = Label.new()
	name_lbl.text = species_name if discovered else "???"
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.clip_text = true
	name_lbl.add_theme_font_size_override("font_size", 13)
	name_lbl.add_theme_color_override("font_color", Color(0.18, 0.11, 0.06, 1.0) if discovered else Color(0.36, 0.30, 0.25, 1.0))
	title_row.add_child(name_lbl)

	title_row.add_child(_make_pill(rarity.to_upper(), RARITY_COLORS.get(rarity, RARITY_COLORS["common"]), Color(1, 0.98, 0.9, 1)))

	if discovered:
		var sizes_row: HBoxContainer = HBoxContainer.new()
		sizes_row.add_theme_constant_override("separation", 4)
		info_col.add_child(sizes_row)

		var caught_sizes: Array = entry_data.get("sizes_caught", []) if entry_data.get("sizes_caught", []) is Array else []
		for sz_pair: Array in [["small", "S"], ["medium", "M"], ["large", "L"]]:
			var has_sz: bool = caught_sizes.has(sz_pair[0])
			var bg: Color = Color(0.32, 0.66, 0.26, 1.0) if has_sz else Color(0.68, 0.62, 0.54, 0.7)
			var fg: Color = Color(1.0, 0.98, 0.9, 1.0) if has_sz else Color(0.38, 0.32, 0.26, 1.0)
			var txt: String = "✓%s" % sz_pair[1] if has_sz else String(sz_pair[1])
			sizes_row.add_child(_make_pill(txt, bg, fg))

		var count_lbl: Label = Label.new()
		count_lbl.text = "  ×%d" % int(entry_data.get("total_caught", 0))
		count_lbl.add_theme_font_size_override("font_size", 11)
		count_lbl.add_theme_color_override("font_color", Color(0.38, 0.26, 0.16, 1.0))
		sizes_row.add_child(count_lbl)

		var best_sz: String = String(entry_data.get("best_size", "small")).capitalize()
		var best_lbl: Label = Label.new()
		best_lbl.text = "Best: %s" % best_sz
		best_lbl.add_theme_font_size_override("font_size", 11)
		best_lbl.add_theme_color_override("font_color", Color(0.20, 0.44, 0.20, 1.0))
		info_col.add_child(best_lbl)

		var desc_lbl: Label = Label.new()
		desc_lbl.text = desc
		desc_lbl.add_theme_font_size_override("font_size", 11)
		desc_lbl.add_theme_color_override("font_color", Color(0.32, 0.22, 0.14, 1.0))
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_col.add_child(desc_lbl)
	else:
		var hint_lbl: Label = Label.new()
		hint_lbl.text = _format_hints(species)
		hint_lbl.add_theme_font_size_override("font_size", 11)
		hint_lbl.add_theme_color_override("font_color", Color(0.42, 0.33, 0.25, 1.0))
		hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_col.add_child(hint_lbl)

	return card


func _format_hints(species: Dictionary) -> String:
	var biomes_raw: Array = species.get("biomes", []) if species.get("biomes", []) is Array else []
	var seasons_raw: Array = species.get("seasons", []) if species.get("seasons", []) is Array else []
	var times_raw: Array = species.get("times", []) if species.get("times", []) is Array else []
	var weathers_raw: Array = species.get("weathers", []) if species.get("weathers", []) is Array else []

	var b_names: Array[String] = []
	for b: Variant in biomes_raw:
		b_names.append(String(b).replace("biome_", "").capitalize())

	var s_txt: String = "Any Season"
	if seasons_raw.size() > 0 and seasons_raw.size() < 4:
		var sn: Array[String] = []
		for s: Variant in seasons_raw:
			sn.append(String(s).capitalize())
		s_txt = "/".join(sn)

	var t_txt: String = "Any Time"
	if times_raw.size() > 0 and times_raw.size() < 4:
		var tn: Array[String] = []
		for t: Variant in times_raw:
			tn.append(String(t).capitalize())
		t_txt = "/".join(tn)

	var w_txt: String = "Any Weather"
	if weathers_raw.size() > 0 and weathers_raw.size() < 3:
		var wn: Array[String] = []
		for w: Variant in weathers_raw:
			wn.append(String(w).capitalize())
		w_txt = "/".join(wn)

	return "Habitat: %s\n%s · %s · %s" % [", ".join(b_names), s_txt, t_txt, w_txt]


func _make_pill(text_val: String, bg: Color, fg: Color) -> PanelContainer:
	var pill: PanelContainer = PanelContainer.new()
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.content_margin_left = 5.0
	sb.content_margin_right = 5.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	sb.corner_radius_top_left = 3
	sb.corner_radius_top_right = 3
	sb.corner_radius_bottom_left = 3
	sb.corner_radius_bottom_right = 3
	sb.anti_aliasing = false
	pill.add_theme_stylebox_override("panel", sb)

	var lbl: Label = Label.new()
	lbl.text = text_val
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", fg)
	pill.add_child(lbl)
	return pill


func _make_card_style(discovered: bool) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	sb.bg_color = Color(0.957, 0.894, 0.757, 1.0) if discovered else Color(0.84, 0.78, 0.67, 0.94)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 3
	sb.border_color = Color(0.451, 0.278, 0.165, 1.0) if discovered else Color(0.42, 0.36, 0.30, 0.9)
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.anti_aliasing = false
	return sb


func _load_texture(path: String) -> Texture2D:
	if path == "" or not ResourceLoader.exists(path):
		return null
	return load(path) as Texture2D
