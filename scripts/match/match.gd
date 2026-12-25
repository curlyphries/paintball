class_name Match
extends Node3D
## One match from start to finish. Builds the MatchContext, loads the map, spawns
## everyone and hands over to MatchFlow. Everything else hangs off the context.

const HUD_SCENE_PATH := "res://scenes/ui/hud.tscn"
## Optional helpers from layers above this one. Loaded by path so this file never names their types.
## Each is a Node script with `func setup(ctx: MatchContext, match: Match) -> void`.
const NET_SYNC_PATH := "res://scripts/net/match_sync.gd"
const ADDON_PATHS: Array[String] = [
	"res://scripts/audio/audio_director.gd",
	"res://scripts/ui/debug/bot_debug_overlay.gd",
	"res://scripts/ui/debug/perf_overlay.gd",
]
const LOCAL_SOLO_ID := 1
const NAV_WAIT_FRAMES := 180

var ctx: MatchContext
var flow: MatchFlow
## Brings tagged bodies back in.
var comebacks: ReturnService
var bounds: BoundsGuard
## The network link for this match, or null in solo play.
var sync: Node

var _loading: Label

@onready var _world: Node3D = $World
@onready var _combatants: Node3D = $Combatants
@onready var _ui: CanvasLayer = $UI


func _ready() -> void:
	var options: MatchOptions = GameSettings.take_next_match()
	ctx = _build_context(options)
	_show_loading()
	_load_map()
	ctx.map = MapContract.from_map(_world, ctx.config.team_count)
	ctx.roster = _build_roster()
	ctx.rules = ModeFactory.create(ctx.config)
	ctx.rules.setup(ctx.config, ctx.roster, ctx.scores)
	_add_services()
	await _navigation_ready()
	if not is_inside_tree():
		return
	Spawner.spawn_all(ctx, _combatants)
	if ctx.local_combatant() == null:
		_add_overview_camera()
	_add_hud()
	_add_addons()
	_hide_loading()
	if sync != null and sync.has_method("wait_until_ready"):
		# Online: don't start the countdown until everyone has loaded in (or the wait times out).
		await sync.call("wait_until_ready")
		if not is_inside_tree():
			return
	flow.start()


## This machine just became the room host. Its bots start thinking here and it decides the flow.
func promote_to_host() -> void:
	HostSwitch.promote(self)


## Another machine is the host now (this one was away). Hand the bots and the deciding back.
func demote_to_client() -> void:
	HostSwitch.demote(self)


## Paths don't work until the navigation map has taken in the loaded map. The first sync can
## happen before the map's region is part of it, so this waits for a real path, not a counter.
func _navigation_ready() -> void:
	var nav_map: RID = get_world_3d().navigation_map
	var team_ids: Array[int] = ctx.roster.team_ids()
	var first_team: int = team_ids[0] if not team_ids.is_empty() else TeamRoster.NO_TEAM
	var from: Vector3 = ctx.map.base_position(first_team)
	var to: Vector3 = ctx.map.enemy_base_position(first_team)
	var free: Array[Vector3] = ctx.map.free_spawns()
	if from.is_equal_approx(to) and free.size() >= 2:
		from = free[0]
		to = free[free.size() - 1]
	if from.is_equal_approx(to):
		# Nothing on this map to test a path between. Give the server a moment and go.
		await get_tree().physics_frame
		await get_tree().physics_frame
		return
	for i: int in NAV_WAIT_FRAMES:
		await get_tree().physics_frame
		if NavigationServer3D.map_get_path(nav_map, from, to, true).size() >= 2:
			return
	push_warning("Match: no walking path across the map. Bots will walk in straight lines.")


func _exit_tree() -> void:
	if ctx != null:
		ctx.dispose()


## Leaves the match for the scene the options asked for.
func leave() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file(ctx.options.return_scene)


func _build_context(options: MatchOptions) -> MatchContext:
	var context := MatchContext.new()
	context.options = options
	context.catalog = GameCatalog.load_default()
	context.config = context.catalog.mode(options.mode_key).duplicate() as ModeConfig
	if options.team_size > 0:
		context.config.team_size = options.team_size
	_take_win_numbers(context.config, options)
	if options.return_hold_seconds >= 0.0:
		context.config.return_hold_seconds = options.return_hold_seconds
	if options.seed_value != 0:
		context.rng.seed = options.seed_value
	else:
		context.rng.randomize()
	context.world = _world
	context.events = MatchEvents.new()
	context.events.name = "MatchEvents"
	add_child(context.events)
	context.loadouts.setup(context.events)
	context.events.loadout_chosen.connect(_on_loadout_chosen)
	context.scores = ScoreKeeper.new()
	context.stats = MatchStats.new()
	context.clock = MatchClock.new()
	context.tags = TagAuthority.new(context)
	if options.networked:
		context.local_id = options.local_id
		context.is_host = options.is_host
	else:
		context.local_id = -1 if options.bots_only else LOCAL_SOLO_ID
	# Signal to signal, with no lambda in between: a lambda here would hold the context
	# and the context would hold it, and neither would ever be freed.
	context.scores.changed.connect(context.events.score_changed.emit)
	context.clock.second_ticked.connect(context.events.clock_tick.emit)
	return context


## The picked score and clock take over from the mode's own. In a mode played in rounds
## the same two numbers mean rounds to win and seconds a round.
static func _take_win_numbers(config: ModeConfig, options: MatchOptions) -> void:
	var rounds: bool = config.uses_rounds()
	if options.score_to_win > 0 and rounds:
		config.rounds_to_win = options.score_to_win
	elif options.score_to_win > 0:
		config.score_to_win = options.score_to_win
	if options.time_limit_seconds >= 0 and rounds:
		config.round_seconds = options.time_limit_seconds
	elif options.time_limit_seconds >= 0:
		config.time_limit_seconds = options.time_limit_seconds


func _build_roster() -> TeamRoster:
	if ctx.options.networked and not ctx.options.roster_data.is_empty():
		return TeamRoster.from_dict(ctx.options.roster_data)
	return RosterBuilder.build(ctx.config, ctx.catalog.teams, _humans(), ctx.options.fill_bots)


func _humans() -> Dictionary[int, Dictionary]:
	var humans: Dictionary[int, Dictionary] = {}
	if not ctx.options.bots_only:
		humans[LOCAL_SOLO_ID] = {"name": "You", "team": 0}
	return humans


func _load_map() -> void:
	var info: MapInfo = ctx.catalog.map(ctx.options.map_key)
	var scene: PackedScene = load(info.scene_path) as PackedScene
	if scene == null:
		push_error("Match: could not load map scene %s" % info.scene_path)
		return
	var map: Node = scene.instantiate()
	map.name = "Map"
	_world.add_child(map)


func _add_services() -> void:
	ctx.projectiles = ProjectileService.new()
	ctx.projectiles.name = "ProjectileService"
	_world.add_child(ctx.projectiles)
	ctx.projectiles.setup(ctx)
	ctx.paint = PaintService.new()
	ctx.paint.name = "PaintService"
	_world.add_child(ctx.paint)
	ctx.paint.setup(ctx.config.paint_persists)
	var poofs := PoofService.new()
	poofs.name = "PoofService"
	_world.add_child(poofs)
	poofs.setup(ctx)
	comebacks = ReturnService.new()
	comebacks.name = "ReturnService"
	add_child(comebacks)
	comebacks.setup(ctx)
	flow = MatchFlow.new()
	flow.name = "MatchFlow"
	flow.authoritative = ctx.is_host
	add_child(flow)
	flow.setup(ctx, comebacks)
	bounds = BoundsGuard.new()
	bounds.name = "BoundsGuard"
	add_child(bounds)
	bounds.setup(ctx)
	var announcer := Announcer.new()
	announcer.name = "Announcer"
	add_child(announcer)
	announcer.setup(ctx)


## The main marker the local player picked, kept for the next match.
func _on_loadout_chosen(id: int) -> void:
	var picked: WeaponDef = ctx.loadouts.picked(id) if ctx != null else null
	if picked != null and id == ctx.local_id and ctx.options.remember_marker:
		GameSettings.remember_marker(picked.key)


## Something to read while the map loads, so the screen is never just dark.
func _show_loading() -> void:
	_loading = Label.new()
	_loading.text = "Loading %s..." % ctx.catalog.map(ctx.options.map_key).display_name
	_loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	_loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_loading.add_theme_font_size_override(&"font_size", 30)
	_ui.add_child(_loading)


func _hide_loading() -> void:
	if is_instance_valid(_loading):
		_loading.queue_free()


func _add_hud() -> void:
	if not ctx.options.show_hud or not ResourceLoader.exists(HUD_SCENE_PATH):
		return
	var hud: Node = (load(HUD_SCENE_PATH) as PackedScene).instantiate()
	_ui.add_child(hud)
	if hud.has_method("setup"):
		hud.call("setup", ctx, self)


func _add_addons() -> void:
	if ctx.options.networked:
		sync = _add_script_node(NET_SYNC_PATH)
	for path: String in ADDON_PATHS:
		_add_script_node(path)


func _add_script_node(path: String) -> Node:
	if not ResourceLoader.exists(path):
		return null
	var node: Node = (load(path) as GDScript).new() as Node
	if node == null:
		push_error("Match: %s is not a Node script" % path)
		return null
	add_child(node)
	if node.has_method("setup"):
		node.call("setup", ctx, self)
	return node


## A bird's-eye camera for matches nobody is playing in.
func _add_overview_camera() -> void:
	var camera := Camera3D.new()
	camera.name = "OverviewCamera"
	add_child(camera)
	camera.global_position = Vector3(0.0, 38.0, 30.0)
	camera.look_at(Vector3.ZERO)
	camera.current = true
