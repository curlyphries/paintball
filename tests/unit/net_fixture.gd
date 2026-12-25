extends RefCounted
## The smallest thing the net scripts can run against: a MatchContext with real bodies,
## flow, the way back in and paintballs, but no map, no HUD, no bot thinking and no relay.
## The room is faked by setting NetworkManager's state. Nothing is connected, so every
## message this machine sends fails to go out, and NetworkManager.send_dropped hands it
## to `sent` for the test to read.
##   const Fixture: GDScript = preload("res://tests/unit/net_fixture.gd")
##   var fixture = Fixture.new(self, Fixture.GUEST)        # this machine plays GUEST
## Call close() in after_each.

const COMBATANT_SCENE: PackedScene = preload("res://scenes/combatant.tscn")
const HOST := 1
const GUEST := 2
const OTHER := 3
const BOT := 100
const RED := 0
const BLUE := 1
const SEED := 4242

var ctx: MatchContext
var match_node: QuietMatch
var world: Node3D
## The game messages this machine tried to send, oldest first, as they would go on the wire.
var sent: Array[Dictionary] = []
## The relay's own messages this machine tried to send (claim_host and the like), by type.
var relay_sent: Array[String] = []


func _init(test: GutTest, local_id: int, mode_key: StringName = &"tdm") -> void:
	_fake_room(local_id)
	world = Node3D.new()
	test.add_child_autofree(world)
	ctx = MatchContext.new()
	ctx.catalog = GameCatalog.load_default()
	ctx.config = ctx.catalog.mode(mode_key).duplicate() as ModeConfig
	ctx.world = world
	ctx.events = MatchEvents.new()
	world.add_child(ctx.events)
	ctx.scores = ScoreKeeper.new()
	ctx.stats = MatchStats.new()
	ctx.clock = MatchClock.new()
	ctx.tags = TagAuthority.new(ctx)
	ctx.local_id = local_id
	ctx.is_host = local_id == HOST
	ctx.roster = _roster()
	ctx.options = _options(local_id, mode_key)
	ctx.rules = ModeFactory.create(ctx.config)
	ctx.rules.setup(ctx.config, ctx.roster, ctx.scores)
	ctx.map = MapContract.from_map(world, ctx.config.team_count)
	ctx.projectiles = ProjectileService.new()
	world.add_child(ctx.projectiles)
	ctx.projectiles.setup(ctx)
	ctx.paint = PaintService.new()
	world.add_child(ctx.paint)
	ctx.paint.setup(true)
	# A Match that never enters the tree: its _ready would load a whole map.
	match_node = QuietMatch.new()
	test.autofree(match_node)
	match_node.ctx = ctx
	match_node.comebacks = ReturnService.new()
	world.add_child(match_node.comebacks)
	match_node.comebacks.setup(ctx)
	match_node.flow = MatchFlow.new()
	match_node.flow.authoritative = ctx.is_host
	world.add_child(match_node.flow)
	match_node.flow.setup(ctx, match_node.comebacks)
	for id: int in ctx.roster.all_members():
		_spawn(id)


## Forgets the room. Call from after_each.
func close() -> void:
	NetworkManager.send_dropped.disconnect(_on_send_dropped)
	# The context and the things it holds point at each other. Match lets go the same way.
	ctx.dispose()
	NetworkManager.ws = null
	NetworkManager._connected = false
	NetworkManager._reset_state()


func body(id: int) -> Combatant:
	return ctx.combatants.find(id)


## Round one, live, with everybody in play where they stand.
func go_live() -> void:
	var spots: Dictionary[int, Transform3D] = {}
	match_node.flow.apply_round_start(1, spots, 0.0)
	match_node.flow.apply_go_live()


## A message arrives from another machine, after the trip through JSON the relay gives it.
func receive(from_id: int, message: Dictionary) -> void:
	var wire: Variant = JSON.parse_string(JSON.stringify(message))
	NetworkManager.game_data_received.emit(from_id, wire)


## The relay tells this machine that the host has changed.
func change_host(new_host_id: int) -> void:
	NetworkManager._set_host(new_host_id)


## Every message of one kind that this machine tried to send.
func sent_of(kind: StringName) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for message: Dictionary in sent:
		if message.get(NetKeys.KIND) == String(kind):
			found.append(message)
	return found


## A sent message read back the way another machine would read it.
func read(message: Dictionary, from_id: int, host_id: int) -> Dictionary:
	var protocol := NetProtocol.new()
	protocol.roster = ctx.roster
	return protocol.unpack(from_id, host_id, JSON.parse_string(JSON.stringify(message)))


func _fake_room(local_id: int) -> void:
	NetworkManager.room_code = "TEST01"
	NetworkManager.local_player_id = local_id
	NetworkManager.local_player_name = "P%d" % local_id
	NetworkManager.host_id = HOST
	NetworkManager.is_host = local_id == HOST
	NetworkManager.room_memory = {}
	NetworkManager.players = []
	for id: int in [HOST, GUEST, OTHER]:
		NetworkManager.players.append({"id": float(id), "name": "P%d" % id, "isHost": id == HOST})
	NetworkManager.send_dropped.connect(_on_send_dropped)


func _roster() -> TeamRoster:
	var roster := TeamRoster.new()
	roster.add_team(RED, "Red", Color.RED)
	roster.add_team(BLUE, "Blue", Color.BLUE)
	roster.add_member(HOST, RED, false, "P1")
	roster.add_member(GUEST, BLUE, false, "P2")
	roster.add_member(OTHER, BLUE, false, "P3")
	roster.add_member(BOT, RED, true, "Splat")
	return roster


func _options(local_id: int, mode_key: StringName) -> MatchOptions:
	var options := MatchOptions.new()
	options.networked = true
	options.local_id = local_id
	options.is_host = local_id == HOST
	options.mode_key = mode_key
	options.map_key = &"arena"
	options.team_size = 2
	options.seed_value = SEED
	options.roster_data = ctx.roster.to_dict()
	return options


## One body, standing still: it is not ticked, so a test decides everything that happens
## to it. Bodies stand four metres apart along x, in id order.
func _spawn(id: int) -> void:
	var owned: bool = id == ctx.local_id or (ctx.roster.is_bot(id) and ctx.is_host)
	var combatant: Combatant = COMBATANT_SCENE.instantiate() as Combatant
	combatant.setup(ctx, id, ctx.roster.name_of(id), ctx.roster.team_of(id), owned)
	world.add_child(combatant)
	ctx.combatants.add(combatant)
	ctx.stats.register(id, combatant.display_name, combatant.team_id)
	combatant.weapon_mount.set_loadout(ctx.catalog.weapons, &"smg")
	var brain: Brain = Brain.new() if owned else NetBrain.new()
	brain.name = "Brain"
	combatant.set_brain(brain)
	combatant.global_position = Vector3(4.0 * float(ctx.combatants.all().size()), 0.0, 0.0)
	combatant.set_physics_process(false)


func _on_send_dropped(msg: Dictionary) -> void:
	if msg.get(NetworkManager.TYPE) == NetworkManager.MSG_GAME_DATA:
		sent.append(msg[NetworkManager.FIELD_DATA])
	else:
		relay_sent.append(str(msg.get(NetworkManager.TYPE)))


## A Match that only remembers being asked to leave, since there is no scene to change to.
class QuietMatch:
	extends Match
	var left: bool = false

	func leave() -> void:
		left = true
