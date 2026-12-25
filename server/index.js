// The relay: rooms, room codes, and passing each player's messages to the others in the
// room. It has no game logic. Everything a stranger can send is checked before it is
// used (the guard functions at the end of this file), and nothing a stranger sends may
// stop the process.
// It is one file on purpose: both Dockerfiles copy index.js and nothing else.
// Run it (node index.js) and it serves. Require it and it only hands over the guard
// functions, which is how the tests reach them.
const { WebSocketServer } = require("ws");
const crypto = require("crypto");
const http = require("http");
const net = require("net");

// Only this machine, unless told otherwise: run by itself, the relay sits behind a web
// server. In Docker HOST is 0.0.0.0, or the port mapping would reach nobody.
const HOST = process.env.HOST || "127.0.0.1";
const MAX_PLAYERS_PER_ROOM = 10; // a 5v5 with ten people
const MAX_CONNECTIONS_PER_IP = MAX_PLAYERS_PER_ROOM; // one household fills a room from one address
const MAX_ROOM_CREATIONS_PER_MINUTE = 3;
// Rooms one address may hold open at once. A household plays in one room.
const MAX_OPEN_ROOMS_PER_IP = 3;
const MAX_MESSAGES_PER_SECOND = 60; // state sync (10/s) + shots, with headroom
const MAX_JOIN_ATTEMPTS_PER_MINUTE = 10; // per address, so reconnecting doesn't reset it
// One IPv6 customer can hold 65,536 networks (a /48). Wrong codes are counted across all of them too.
const MAX_WRONG_CODES_PER_MINUTE = 30;
const WRONG_CODE_ALARM = 300; // wrong codes a minute, from everybody together, that get a line in the log
// Past the message cap a message is dropped. This many drops inside ten seconds is no game any
// more: the connection is closed, and its network can't open a new one for a minute.
const FLOOD_DROPS = 600;
const FLOOD_WINDOW_MS = 10000;
const FLOOD_BAN_MS = 60000;
// What the relay will send out on one connection's say-so: its game_data, times the people it
// goes to. In a full room that is 64 KB a second from each player, where a busy game host
// sends about 15 (server/bench.js). Two seconds' worth can be saved up for a burst. The rest
// is dropped, so one person can't make the relay pour megabits at everybody else in the room.
const GAME_OUT_BYTES_PER_SECOND = 9 * 64 * 1024;
const GAME_OUT_BYTES_BURST = 2 * GAME_OUT_BYTES_PER_SECOND;
// A connection that has not even asked to be a game connection after this long is hung up on.
const HANDSHAKE_MS = Number(process.env.HANDSHAKE_MS) || 10000;
// The door: what one network may do before it is a game connection at all (see watchDoor).
const DOOR_WINDOW_MS = Number(process.env.DOOR_WINDOW_MS) || 10000;
// New connections ("opens") and web requests ("asks") from one network in that time, and how
// many connections that are not game connections it may hold open at once ("held"). A full
// room at one address that all reconnect is 10 opens and 10 asks, and holds each for a moment.
// Past any of them, what that network opens is closed unread.
const DOOR = { opens: 80, asks: 240, held: 30 };
const DOOR_AHEAD = 8; // web requests one connection may have written ahead in one read. Browsers and proxies write one
// An IPv6 network (a /64) sits in a wider block (its /48), and nobody can tell from outside
// whether that block is one customer or a few hundred homes. So the block has two lines.
// Past DOOR_WIDER times the door it is crowded, and each network in it gets only its first
// DOOR_FEW: a neighbour's first connections still get in. Past DOOR_WIDEST times, nothing
// from it does. A home that was handed 256 networks (a /56) can't reach that second line
// from inside DOOR_FEW (256 x 4 is under 32 x 80), so it can't shut its neighbours out.
const DOOR_WIDER = 4;
const DOOR_FEW = { opens: 4, asks: 8, held: 3 };
const DOOR_WIDEST = 32;
const DOOR_NETWORKS = 20000; // networks counted at the door at once
const HEAD_END = Buffer.from("\r\n\r\n"); // every web request has one of these
const JOIN_REFUSED = "Can't join that room. Check the code. It may be full or already playing.";

// A host that has sent nothing for this long may be replaced (claim_host). A browser tab
// in the background keeps its socket open but stops sending, so the room would freeze.
const HOST_QUIET_MS = Number(process.env.HOST_QUIET_MS) || 4000;
// In the lobby the host only speaks every couple of seconds, so it gets longer.
const LOBBY_HOST_QUIET_MS = Number(process.env.LOBBY_HOST_QUIET_MS) || 8000;
// Somebody who relayed game data this recently is taking part in the match.
const ACTIVE_MS = 3000;
const DROP_LOG_INTERVAL_MS = 1000;
// A connection that has stopped reading is cut once this much is waiting for it.
const MAX_BUFFERED_BYTES = Number(process.env.MAX_BUFFERED_BYTES) || 1024 * 1024;
// A room nobody has said anything in for this long is closed.
const ROOM_IDLE_MS = Number(process.env.ROOM_IDLE_MS) || 2 * 60 * 60 * 1000;
const ROOM_SWEEP_MS = Number(process.env.ROOM_SWEEP_MS) || 5 * 60 * 1000;
// Game messages nest five deep at most. Anything far past that is not a game message.
const MAX_MESSAGE_DEPTH = 16;
const MAX_PAYLOAD_BYTES = 64 * 1024;

let cfg = null; // the settings, read when the relay starts
const addressTag = makeAddressTagger();

// Room storage: code -> { players: Map<ws, playerInfo>, host: ws, state, ... }
const rooms = new Map();
const ipConnections = new Map(); // address -> open connections
const ipRoomCreations = new Map(); // address -> { count, resetAt }
const ipJoinAttempts = new Map(); // address -> { count, resetAt }
const wrongCodes = new Map(); // IPv6 /48 (and "*" for everybody) -> { count, resetAt }
const floodBans = new Map(); // address -> { resetAt }: no new connections until then
const doors = new Map(); // network -> { opens, asks, resetAt }: what it has done at the door lately
const heldOpen = new Map(); // network -> connections it has open right now that are not game connections
const loggedProblems = new Map(); // what -> last time it was logged

// The settings, from the environment. Whatever is left out keeps its usual number.
function readSettings() {
  return {
    port: wholeSetting("PORT", process.env.PORT, 9090, 65535),
    maxRooms: wholeSetting("MAX_ROOMS", process.env.MAX_ROOMS, 50, 10000),
    maxConnections: wholeSetting("MAX_CONNECTIONS", process.env.MAX_CONNECTIONS, 1000, 100000),
    proxies: parseProxies(process.env.TRUSTED_PROXIES),
  };
}

// A setting that has to be a whole number from 1 to `most`. Left out or empty, it is `usual`.
// Anything else stops the start with a plain sentence: a limit of -5 or "abc" is a typing
// mistake, and guessing what was meant would leave a server with no limit, or with no room.
function wholeSetting(name, given, usual, most) {
  if (given === undefined || given.trim() === "") return usual;
  const value = Number(given.trim());
  if (Number.isInteger(value) && value >= 1 && value <= most) return value;
  throw new Error(`${name} must be a whole number from 1 to ${most}. It is set to "${given}".`);
}

// Opens the port and starts serving.
function serve() {
  cfg = readSettings(); // throws a plain sentence for a setting that makes no sense
  let admitted = 0; // connections that were let in. One that was turned away never counts

  // The port is opened here and handed to the ws library, so two things can be said about a
  // connection before it is a game connection at all. One that sends nothing is hung up on
  // after ten seconds (ws switches that clock off once the connection is a game connection).
  // And there is a ceiling on how many may be open, game connections or not.
  // This relay has no use for a web request that takes long to arrive, or for its body, so
  // one that is not whole after those ten seconds is hung up on as well (Node's own patience
  // is five minutes, and a body sent a byte at a time kept a connection for all of them).
  const patience = { headersTimeout: HANDSHAKE_MS, requestTimeout: HANDSHAKE_MS, connectionsCheckingInterval: Math.ceil(HANDSHAKE_MS / 4) };
  const web = http.createServer(patience, (request, response) => {
    const body = http.STATUS_CODES[426]; // "Upgrade Required": this port only speaks WebSocket
    response.writeHead(426, { "Content-Length": body.length, "Content-Type": "text/plain" });
    response.end(body);
  });
  web.on("connection", (socket) => {
    socket.setTimeout(HANDSHAKE_MS, () => socket.destroy());
    watchDoor(socket);
  });
  // A game connection is nobody's web request any more. It is watched by its own rules from here.
  web.on("upgrade", (request, socket) => letGo(socket));
  web.maxConnections = cfg.maxConnections * 3 + 100;
  const wss = new WebSocketServer({ server: web, maxPayload: MAX_PAYLOAD_BYTES });
  let listening = false;

  wss.on("listening", () => {
    listening = true;
    // Nothing a visitor does should stop the relay. If something slips past every check,
    // say so and keep serving the rooms that are open. (Only once the port is open: a
    // relay that can't start should stop, not "keep serving".)
    process.on("uncaughtException", (error) => {
      console.error("[Relay] Unexpected error (still serving):", (error && error.stack) || error);
    });
    process.on("unhandledRejection", (reason) => {
      console.error("[Relay] Unexpected rejection (still serving):", reason);
    });
    console.log(`[Relay] Paintball Arena relay server running on ws://${HOST}:${cfg.port}`);
    if (cfg.proxies.ignored.length > 0) {
      console.log(`[Relay] TRUSTED_PROXIES: ignored ${cfg.proxies.ignored.length} entry(ies) that are not addresses`);
    }
    if (cfg.proxies.open.length > 0) {
      console.log(`[Relay] WARNING: the trusted proxies include ${cfg.proxies.open.join(", ")}, which reaches past private addresses.`
        + " Anybody in there can choose the address they are counted under, and so dodge every limit. List your proxy's own address.");
    }
  });

  wss.on("error", (error) => {
    console.error("[Relay] Server error:", error.message);
    // Not being able to open the port at all is the one error worth stopping for.
    if (!listening) process.exit(1);
  });
  web.listen(cfg.port, HOST);

  wss.on("connection", (ws, req) => {
    const ip = networkOf(clientAddress(req.socket.remoteAddress, req.headers, cfg.proxies));
    // A socket without this listener takes the whole process down on its first bad frame.
    ws.on("error", (error) => logLimited(`socket:${error.code || error.message}`, () =>
      `[Relay] Dropped a bad frame from ${addressTag(ip)}: ${error.code || error.message}`));

    const conns = ipConnections.get(ip) || 0;
    const full = admitted >= cfg.maxConnections;
    const flooded = (floodBans.get(ip)?.resetAt || 0) > Date.now();
    if (full || flooded || conns >= MAX_CONNECTIONS_PER_IP) {
      turnAway(ws, full ? 1013 : 1008, full ? "Server is full" : flooded ? "Too many messages" : "Too many connections");
      logLimited(full ? "full" : flooded ? "flooded" : "too-many", () => `[Relay] Rejected a connection from ${addressTag(ip)} (${
        full ? "server full" : flooded ? "it flooded a moment ago" : `limit: ${MAX_CONNECTIONS_PER_IP}`})`);
      return;
    }
    admitted++;
    ipConnections.set(ip, conns + 1);

    ws.isAlive = true;
    ws.roomCode = null;
    ws.playerId = null;
    ws._ip = ip;
    ws._msgCount = 0;
    ws._msgWindowStart = Date.now();
    ws._lastMessageAt = Date.now();
    ws._lastDataAt = 0; // the last game_data, as opposed to any message at all
    ws._dropped = 0; // messages dropped by the rate cap since the last log line
    ws._droppedTotal = 0;
    ws._dropLoggedAt = 0;
    ws._floodStart = 0; // when the ten seconds its drops are counted over began
    ws._floodDrops = 0;
    ws._gameBytes = GAME_OUT_BYTES_BURST; // what may still go out on its say-so right now
    ws._gameBytesAt = Date.now();
    ws._doomed = false;

    ws.on("pong", () => { ws.isAlive = true; });
    ws.on("message", (data) => onMessage(ws, data));

    ws.on("close", () => {
      handleLeaveRoom(ws);
      admitted--;
      const c = (ipConnections.get(ip) || 1) - 1;
      if (c <= 0) ipConnections.delete(ip);
      else ipConnections.set(ip, c);
    });
  });

  // Heartbeat to clean dead connections
  setInterval(() => {
    wss.clients.forEach((ws) => {
      if (!ws.isAlive) {
        handleLeaveRoom(ws);
        return ws.terminate();
      }
      ws.isAlive = false;
      try {
        ws.ping();
      } catch {
        ws.terminate();
      }
    });
  }, 30000);

  // Closes rooms nobody has used for a long time and forgets old per-address counters.
  setInterval(() => {
    const now = Date.now();
    for (const [code, room] of rooms) {
      if (now - room.lastActivityAt > ROOM_IDLE_MS) closeRoom(code, room, "idle");
    }
    for (const table of [ipRoomCreations, ipJoinAttempts, wrongCodes, floodBans, doors]) pruneExpired(table, now);
    for (const [what, at] of loggedProblems) {
      if (now - at > 60000) loggedProblems.delete(what);
    }
  }, ROOM_SWEEP_MS);
}

// The door. Node reads every web request a connection has written ahead before it asks
// anybody what to do with them, and a few megabytes of those made every match on the
// server stand still for a quarter of a second at a time. So they are counted here, in the
// bytes as they come off the wire, before Node reads them: how many one connection writes
// ahead, and for a network (see networkOf) how many it asks, how many connections it
// opens, and how many it keeps open without ever making them game connections. One over
// the line is closed unread. A proxy we trust is not counted as a network: its connections
// are its visitors', and it never passes a pile on.
function watchDoor(socket) {
  const peer = normalizeAddress(socket.remoteAddress);
  const network = isTrustedProxy(peer, cfg.proxies) ? null : networkOf(peer);
  if (network && !(atDoor(network, "opens", 1) && hold(socket, network))) return shutDoor(socket, network);
  socket._doorEnd = 0; // how much of a blank line its last read ended in (see headsIn)
  socket._doorWatch = (chunk) => {
    const asks = headsIn(socket, chunk, DOOR_AHEAD + 1);
    if (asks <= DOOR_AHEAD && (asks === 0 || !network || atDoor(network, "asks", asks))) return;
    // Node's own reader is handed these same bytes next, whatever is done to the connection.
    // Blanked, it stops at the first one. Left alone it reads them all: forty connections
    // closed here with one read's worth each still held every match up for 0.4 seconds.
    chunk.fill(0);
    shutDoor(socket, network);
  };
  return socket.prependListener("data", socket._doorWatch); // ahead of Node's reader
}

function shutDoor(socket, network) {
  socket.destroy();
  logLimited("door", () => `[Relay] Closed a connection unread: ${
    network ? `too many connections or web requests from ${addressTag(network)}` : "it wrote a pile of web requests ahead"}`);
}

// How many web requests end in these bytes. Every one ends in a blank line, and one whose
// blank line is split over two reads counts too: `_doorEnd` is how much of one the read
// before ended in. (A blank line inside a request's body counts as well, on purpose. Told
// apart by what follows it, a pile would hide behind one byte of body between requests.)
// It stops counting at `most`.
function headsIn(socket, chunk, most) {
  let found = 0;
  let end = 0; // where the last blank line that was counted ends
  const begun = socket._doorEnd;
  const rest = Math.min(HEAD_END.length - begun, chunk.length);
  if (begun > 0 && chunk.compare(HEAD_END, begun, begun + rest, 0, rest) === 0) {
    if (begun + rest < HEAD_END.length) {
      socket._doorEnd = begun + rest; // still not a whole one
      return 0;
    }
    found = 1;
    end = rest;
  }
  for (let at = chunk.indexOf(HEAD_END, end); at !== -1 && found < most; at = chunk.indexOf(HEAD_END, end)) {
    found++;
    end = at + HEAD_END.length;
  }
  socket._doorEnd = 0;
  for (let size = Math.min(HEAD_END.length - 1, chunk.length - end); size > 0 && socket._doorEnd === 0; size--) {
    if (chunk.compare(HEAD_END, 0, size, chunk.length - size) === 0) socket._doorEnd = size;
  }
  return found;
}

// Counts `more` connections ("opens") or web requests ("asks") for a network. False once
// the network is past what the door allows. An IPv6 network is held to its wider block's
// two lines as well (see DOOR_WIDER). Only what a network's own line let through is counted
// for its block, so no one network can use the whole block up by knocking.
function atDoor(network, what, more) {
  const own = countAtDoor(network, what, more);
  if (pastDoor(own, DOOR, 1)) return false;
  const wider = widerNetwork(network);
  if (!wider) return true;
  const block = countAtDoor(wider, what, 0);
  if (pastDoor(block, DOOR, DOOR_WIDER) && pastDoor(own, DOOR_FEW, 1)) return false;
  block[what] += more;
  return !pastDoor(block, DOOR, DOOR_WIDEST);
}

function countAtDoor(key, what, more) {
  const now = Date.now();
  let entry = doors.get(key);
  if (!entry || now > entry.resetAt) {
    if (doors.size >= DOOR_NETWORKS) doors.clear(); // a flood from everywhere: count afresh sooner than grow for ever
    doors.set(key, (entry = { opens: 0, asks: 0, resetAt: now + DOOR_WINDOW_MS }));
  }
  entry[what] += more;
  return entry;
}

function pastDoor(entry, most, times) {
  return entry.opens > most.opens * times || entry.asks > most.asks * times;
}

// Counts a new connection among the ones its network has open that are not game connections,
// until it closes or becomes one (see letGo). False when the network has its fill of them
// already. Without this, connections opened slowly enough and then kept open (a request
// whose body never ends will do) pile up until nobody new can connect at all.
function hold(socket, network) {
  const keys = [network, widerNetwork(network)].filter(Boolean);
  const [own, block = 0] = keys.map((key) => (heldOpen.get(key) || 0) + 1);
  const crowded = block > DOOR.held * DOOR_WIDER;
  if (own > DOOR.held || (crowded && own > DOOR_FEW.held) || block > DOOR.held * DOOR_WIDEST) return false;
  for (const key of keys) heldOpen.set(key, (heldOpen.get(key) || 0) + 1);
  socket._doorHeld = keys;
  socket.once("close", () => letGo(socket));
  return true;
}

// A connection that closed, or that is a game connection now, is nobody's business at the door.
function letGo(socket) {
  socket.removeListener("data", socket._doorWatch);
  for (const key of socket._doorHeld || []) {
    const left = heldOpen.get(key) - 1;
    if (left > 0) heldOpen.set(key, left);
    else heldOpen.delete(key);
  }
  socket._doorHeld = null;
}

// A message from a connection: counted against its limits first, then handled. Nothing in
// here may throw, whatever was sent.
function onMessage(ws, data) {
  if (ws._doomed) return; // already being shown the door
  // A cap on each connection's messages: one player must not be able to flood the room
  // (every game_data goes out to as many as 9 others).
  const now = Date.now();
  ws._lastMessageAt = now;
  if (now - ws._msgWindowStart >= 1000) {
    ws._msgWindowStart = now;
    ws._msgCount = 0;
  }
  if (++ws._msgCount > MAX_MESSAGES_PER_SECOND) {
    // Dropped. Well-behaved clients never get near this, so say so in the log:
    // a dropped message could have been somebody's tag or the end of the match.
    noteDroppedMessage(ws, now);
    return;
  }
  try {
    handle(ws, data, now);
  } catch (error) {
    // A message that got past the checks and still broke a handler: drop it, keep going.
    logLimited(`handler:${error.message}`, () =>
      `[Relay] Dropped a message that broke a handler: ${error.message}`);
  }
}

function handle(ws, data, now) {
  const room = ws.roomCode ? rooms.get(ws.roomCode) : null;
  if (room) room.lastActivityAt = now;

  const text = data.toString();
  if (tooDeep(text, MAX_MESSAGE_DEPTH)) {
    sendError(ws, "Invalid message");
    return;
  }
  let msg;
  try {
    msg = JSON.parse(text);
  } catch {
    sendError(ws, "Invalid JSON");
    return;
  }
  if (!isPlainObject(msg) || typeof msg.type !== "string") {
    sendError(ws, "Invalid message");
    return;
  }

  switch (msg.type) {
    case "create_room":
      if (!isOptionalText(msg.name)) return sendError(ws, "Invalid message");
      return handleCreateRoom(ws, msg);
    case "join_room":
      if (typeof msg.code !== "string" || !isOptionalText(msg.name)) {
        return sendError(ws, "Invalid message");
      }
      return handleJoinRoom(ws, msg);
    case "leave_room":
      return handleLeaveRoom(ws);
    case "game_data":
      // Clients only read tables, so anything else is dropped here without an answer.
      if (!isPlainObject(msg.data)) return undefined;
      return handleGameData(ws, msg, data.length, now);
    case "start_game":
      return handleStartGame(ws);
    case "claim_host":
      return handleClaimHost(ws);
    case "resign_host":
      return handleResignHost(ws);
    case "reopen_room":
      return handleReopenRoom(ws);
    case "room_info":
      return handleRoomInfo(ws);
    default:
      return sendError(ws, "Unknown message type");
  }
}

// --- Handlers ---

// Counts one more try in a per-address table. False once the address is over its limit.
function underLimit(table, ip, limit) {
  const now = Date.now();
  const entry = table.get(ip);
  if (!entry || now > entry.resetAt) {
    table.set(ip, { count: 1, resetAt: now + 60000 }); // 1 min window
    return true;
  }
  if (entry.count >= limit) return false;
  entry.count++;
  return true;
}

function openRoomsOf(ip) {
  let count = 0;
  for (const room of rooms.values()) {
    if (room.creatorIp === ip) count++;
  }
  return count;
}

function handleCreateRoom(ws, msg) {
  if (ws.roomCode) return sendError(ws, "Already in a room");
  if (rooms.size >= cfg.maxRooms) return sendError(ws, "Server is full. Try again later.");
  if (openRoomsOf(ws._ip) >= MAX_OPEN_ROOMS_PER_IP) {
    return sendError(ws, "Too many rooms open from your network. Close one first.");
  }
  if (!underLimit(ipRoomCreations, ws._ip, MAX_ROOM_CREATIONS_PER_MINUTE)) {
    return sendError(ws, "Too many rooms created. Wait a minute.");
  }

  const code = generateRoomCode();
  const room = {
    players: new Map(),
    host: ws,
    state: "lobby", // lobby | playing
    creatorIp: ws._ip,
    lastActivityAt: Date.now(),
  };

  const playerName = freeName(room, sanitizeName(msg.name, "Host"), 1);
  ws.roomCode = code;
  ws.playerId = 1;
  room.players.set(ws, { id: 1, name: playerName, isHost: true });
  rooms.set(code, room);

  deliver(ws, JSON.stringify({ type: "room_created", code, playerId: 1, players: getPlayerList(room) }));
  console.log(`[Room ${code}] Created by player 1 (${addressTag(ws._ip)})`);
  return undefined;
}

function handleJoinRoom(ws, msg) {
  if (ws.roomCode) return sendError(ws, "Already in a room");

  // Throttled per address so room codes can't be guessed by reconnecting over and over.
  const wide = widerNetwork(ws._ip);
  const guessing = wide && (wrongCodes.get(wide)?.count || 0) >= MAX_WRONG_CODES_PER_MINUTE && Date.now() <= wrongCodes.get(wide).resetAt;
  if (!underLimit(ipJoinAttempts, ws._ip, MAX_JOIN_ATTEMPTS_PER_MINUTE) || guessing) {
    return sendError(ws, "Too many join attempts. Wait a minute.");
  }

  const code = msg.code.toUpperCase();
  const room = rooms.get(code);
  if (!room || room.state !== "lobby" || room.players.size >= MAX_PLAYERS_PER_ROOM) {
    // One answer whether the room is missing, playing or full, so a guess learns nothing.
    if (!room) noteWrongCode(ws);
    return sendError(ws, JOIN_REFUSED);
  }
  const playerId = lowestFreeId(room);
  const playerName = freeName(room, sanitizeName(msg.name, `Player ${playerId}`), playerId);
  ws.roomCode = code;
  ws.playerId = playerId;
  room.players.set(ws, { id: playerId, name: playerName, isHost: false });
  room.lastActivityAt = Date.now();

  deliver(ws, JSON.stringify({ type: "room_joined", code, playerId, players: getPlayerList(room) }));
  broadcastToRoom(room, {
    type: "player_joined",
    playerId,
    name: playerName,
    players: getPlayerList(room),
  }, ws);

  console.log(`[Room ${code}] Player ${playerId} joined (${room.players.size} players, ${addressTag(ws._ip)})`);
  return undefined;
}

// A code with no room behind it. Counted for the sender's wider network, and for everybody
// together, so a slow sweep through the codes from many addresses still shows in the log.
function noteWrongCode(ws) {
  const wide = widerNetwork(ws._ip);
  if (wide) underLimit(wrongCodes, wide, Infinity);
  underLimit(wrongCodes, "*", Infinity);
  const all = wrongCodes.get("*").count;
  if (all >= WRONG_CODE_ALARM) {
    logLimited("guessing", () => `[Relay] WARNING: ${all} wrong room codes in the last minute. Somebody may be guessing codes.`);
  }
}

function handleLeaveRoom(ws) {
  const code = ws.roomCode;
  if (!code) return;

  const room = rooms.get(code);
  ws.roomCode = null;
  if (!room) return;

  const playerInfo = room.players.get(ws);
  room.players.delete(ws);
  if (room.players.size === 0) {
    rooms.delete(code);
    console.log(`[Room ${code}] Deleted (empty)`);
    return;
  }

  if (room.host === ws) {
    setHost(code, room, successor(room, null), "host left");
  }
  broadcastToRoom(room, {
    type: "player_left",
    playerId: playerInfo?.id,
    name: playerInfo?.name,
    players: getPlayerList(room),
  });
  console.log(`[Room ${code}] Player ${playerInfo?.id} left (${room.players.size} remaining)`);
}

function handleGameData(ws, msg, size, now) {
  const room = ws.roomCode ? rooms.get(ws.roomCode) : null;
  if (!room) return;
  ws._lastDataAt = now;
  // Its budget fills up at so many bytes a second, up to a burst's worth. This message costs
  // its size once for each person it goes to. If it doesn't fit, it is dropped and counted
  // like a message over the cap.
  const cost = size * (room.players.size - 1);
  ws._gameBytes = Math.min(GAME_OUT_BYTES_BURST, ws._gameBytes + ((now - ws._gameBytesAt) * GAME_OUT_BYTES_PER_SECOND) / 1000);
  ws._gameBytesAt = now;
  if (cost > ws._gameBytes) return noteDroppedMessage(ws, now);
  ws._gameBytes -= cost;

  // Re-encoded with the sender's id stamped on by the relay, never taken from the sender.
  const relay = JSON.stringify({ type: "game_data", from: ws.playerId, data: msg.data });
  for (const [client] of room.players) {
    if (client !== ws) deliver(client, relay);
  }
}

function handleStartGame(ws) {
  const room = ws.roomCode ? rooms.get(ws.roomCode) : null;
  if (!room) return;
  if (room.host !== ws) {
    sendError(ws, "Only host can start");
    return;
  }

  room.state = "playing";
  broadcastToRoom(room, { type: "game_started", players: getPlayerList(room) });
  console.log(`[Room ${ws.roomCode}] Game started with ${room.players.size} players`);
}

// The host can be replaced while it is still connected, if it has gone quiet. Any room
// member may ask, and the one who asks gets the job: asking proves that machine is awake.
// The relay does not judge the game: it only looks at its own clock.
function handleClaimHost(ws) {
  const code = ws.roomCode;
  const room = code ? rooms.get(code) : null;
  if (!room) return;

  if (room.host === ws) {
    deliver(ws, JSON.stringify({ type: "host_claim_denied", reason: "already_host", quietMs: 0 }));
    return;
  }

  // A host in the lobby says something every couple of seconds, a host in a match many
  // times a second. Each gets a limit to suit, so a healthy host is never pushed out.
  const limit = room.state === "playing" ? HOST_QUIET_MS : LOBBY_HOST_QUIET_MS;
  const quietMs = Date.now() - (room.host ? room.host._lastMessageAt : 0);
  if (room.host && room.host.readyState === 1 && quietMs < limit) {
    deliver(ws, JSON.stringify({ type: "host_claim_denied", reason: "host_active", quietMs }));
    return;
  }
  setHost(code, room, ws, `host quiet for ${quietMs} ms`);
}

// The host is walking out of a match that the others are still playing. Somebody who is
// still in it takes over at once, with no wait for the host to be noticed missing.
function handleResignHost(ws) {
  const code = ws.roomCode;
  const room = code ? rooms.get(code) : null;
  if (!room || room.host !== ws) return;
  // Alone in the room: there is nobody to hand over to, so nothing changes.
  setHost(code, room, successor(room, ws), "host resigned");
}

// Lets people join again after a match, when the host is back in the lobby.
function handleReopenRoom(ws) {
  const code = ws.roomCode;
  const room = code ? rooms.get(code) : null;
  if (!room) return;
  if (room.host !== ws) {
    sendError(ws, "Only host can reopen the room");
    return;
  }
  if (room.state !== "lobby") {
    room.state = "lobby";
    console.log(`[Room ${code}] Reopened`);
  }
}

// Who is in the room and who hosts it, for a client that may have missed a notice
// (a browser tab that sat in the background, say).
function handleRoomInfo(ws) {
  const room = ws.roomCode ? rooms.get(ws.roomCode) : null;
  if (!room) return;
  const hostInfo = room.players.get(room.host);
  deliver(ws, JSON.stringify({
    type: "room_info", hostId: hostInfo ? hostInfo.id : 0, state: room.state, players: getPlayerList(room),
  }));
}

// --- Utilities ---

// Ids stay inside 1..MAX_PLAYERS_PER_ROOM for the life of the room: the lowest one
// nobody holds. (The game numbers its bots from 100, so a player id must never get there.)
function lowestFreeId(room) {
  const used = new Set();
  for (const info of room.players.values()) used.add(info.id);
  for (let id = 1; id <= MAX_PLAYERS_PER_ROOM; id++) {
    if (!used.has(id)) return id;
  }
  return 0;
}

// Who takes over when the host goes. During a match, somebody who is sending game data
// right now, so the job never lands on a machine that is sitting in the lobby or asleep.
function successor(room, exclude) {
  const now = Date.now();
  let best = null;
  let bestActive = false;
  for (const [client, info] of room.players) {
    if (client === exclude || client.readyState !== 1 || client._doomed) continue;
    const active = room.state === "playing" && now - client._lastDataAt < ACTIVE_MS;
    const better = best === null || (active && !bestActive)
      || (active === bestActive && info.id < room.players.get(best).id);
    if (better) {
      best = client;
      bestActive = active;
    }
  }
  return best;
}

function setHost(code, room, newHost, why) {
  if (!newHost) return;
  for (const [, info] of room.players) info.isHost = false;
  room.host = newHost;
  const hostInfo = room.players.get(newHost);
  hostInfo.isHost = true;
  newHost._lastMessageAt = Date.now();

  deliver(newHost, JSON.stringify({ type: "you_are_host" }));
  broadcastToRoom(room, { type: "host_changed", hostId: hostInfo.id, players: getPlayerList(room) });
  console.log(`[Room ${code}] Host is now player ${hostInfo.id} (${why})`);
}

function closeRoom(code, room, reason) {
  broadcastToRoom(room, { type: "room_closed", reason });
  // The sockets stay open. They are simply no longer in a room, so they can make another.
  for (const [client] of room.players) {
    client.roomCode = null;
    client.playerId = null;
  }
  rooms.delete(code);
  console.log(`[Room ${code}] Closed (${reason})`);
}

// Shows a connection the door: tells it why, and hangs up a second later whether or not the
// other side says goodbye. A connection that was told to go and stays is not kept.
function turnAway(ws, code, why) {
  ws._doomed = true;
  ws.close(code, why);
  setTimeout(() => ws.terminate(), 1000).unref();
}

function noteDroppedMessage(ws, now) {
  ws._dropped++;
  ws._droppedTotal++;
  if (now - ws._floodStart > FLOOD_WINDOW_MS) Object.assign(ws, { _floodStart: now, _floodDrops: 0 });
  if (++ws._floodDrops > FLOOD_DROPS) {
    // A flood. It is cut off now (not read any further), and its network waits a minute.
    console.log(`[Relay] Closed a connection that kept flooding (player ${ws.playerId ?? "?"} in room ${ws.roomCode ?? "-"},`
      + ` ${addressTag(ws._ip)}, ${ws._droppedTotal} messages dropped)`);
    floodBans.set(ws._ip, { resetAt: now + FLOOD_BAN_MS });
    turnAway(ws, 1008, "Too many messages");
    ws.pause();
    return handleLeaveRoom(ws);
  }
  if (now - ws._dropLoggedAt < DROP_LOG_INTERVAL_MS) return;
  console.log(
    `[Relay] Rate limit: dropped ${ws._dropped} message(s) from player ${ws.playerId ?? "?"}` +
    ` in room ${ws.roomCode ?? "-"} (${ws._droppedTotal} total, cap ${MAX_MESSAGES_PER_SECOND}/s)`
  );
  ws._dropLoggedAt = now;
  ws._dropped = 0;
}

// Logs one kind of problem at most once every ten seconds, however often it happens.
function logLimited(what, line) {
  const now = Date.now();
  if (now - (loggedProblems.get(what) || 0) < 10000) return;
  if (loggedProblems.size > 200) loggedProblems.clear();
  loggedProblems.set(what, now);
  console.log(line());
}

function generateRoomCode() {
  const chars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // No I/O/0/1 to avoid confusion
  let code;
  do {
    code = "";
    for (let i = 0; i < 6; i++) {
      code += chars[crypto.randomInt(chars.length)];
    }
  } while (rooms.has(code));
  return code;
}

function getPlayerList(room) {
  const list = [];
  for (const [, info] of room.players) {
    list.push({ id: info.id, name: info.name, isHost: info.isHost });
  }
  return list;
}

function sendError(ws, message) {
  deliver(ws, JSON.stringify({ type: "error", message }));
  return undefined;
}

// The one place anything is written to a socket. A connection that has stopped reading
// would otherwise have everything meant for it pile up in this process's memory.
function deliver(client, payload) {
  if (client.readyState !== 1 || client._doomed) return;
  if (client.bufferedAmount > MAX_BUFFERED_BYTES) {
    client._doomed = true;
    console.log(
      `[Relay] Cut a connection that stopped reading (player ${client.playerId ?? "?"} in room` +
      ` ${client.roomCode ?? "-"}, ${client.bufferedAmount} bytes waiting)`
    );
    // Not from inside the loop that is sending to the room right now.
    setImmediate(() => {
      handleLeaveRoom(client);
      client.terminate();
    });
    return;
  }
  try {
    client.send(payload);
  } catch (error) {
    logLimited(`send:${error.message}`, () => `[Relay] A send failed: ${error.message}`);
  }
}

function broadcastToRoom(room, msg, exclude = null) {
  const payload = JSON.stringify(msg);
  for (const [client] of room.players) {
    if (client !== exclude) deliver(client, payload);
  }
}

// --- Guard functions: checks on what strangers send ---

// Anything a display name must not carry: markup characters, and control characters
// (a newline in a name could otherwise forge a line in a log or break a client's list).
// Also characters nobody can see and the ones that flip the direction text reads in: a
// name could use them to look like somebody else's, or to pass for an empty one.
const MARKUP = /[<>&"'`]/g;
// Half an emoji (a lone surrogate) goes too: a game can't read a message that holds one.
const CONTROL = /[\u0000-\u001f\u007f-\u009f\u00ad\u034f\u061c\u115f\u1160\u17b4\u17b5\u180b-\u180f\u200b-\u200f\u2028-\u202e\u2060-\u206f\u3164\p{Cs}\ufeff\uffa0\ufff9-\ufffd\u{e0000}-\u{e0fff}]/gu;
// A letter keeps two accent marks at most. A hundred stacked on one letter draw a tower
// over every line above it. Marks that take a place of their own in the line are not counted.
const STACKED = /([\p{Mn}\p{Me}]{2})[\p{Mn}\p{Me}]+/gu;

function isPlainObject(value) {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

// True when a field is absent or is text. Every optional text field goes through this.
function isOptionalText(value) {
  return value === undefined || typeof value === "string";
}

function cleanText(value, maxLength) {
  if (typeof value !== "string") return "";
  return cutTo(value.replace(CONTROL, "").replace(STACKED, "$1").replace(MARKUP, "").trim(), maxLength);
}

// The first `length` whole characters. An emoji counts as one, so none is cut in half.
function cutTo(text, length) {
  return [...text.trim()].slice(0, length).join("").trim();
}

function sanitizeName(name, fallback = "Player") {
  return cleanText(name, 20) || fallback;
}

// A name nobody else in the room has. A second "Sam" becomes "Sam 2", so nobody can pass
// for somebody else. Nobody is called "You" either: that is what every game calls the
// player at its own keyboard.
function freeName(room, wanted, id) {
  const key = (name) => name.toLowerCase().replace(/\s/g, "");
  const taken = new Set(Array.from(room.players.values(), (info) => key(info.name)));
  let name = key(wanted) === "you" ? `Player ${id}` : wanted;
  const base = cutTo(name, 17);
  for (let n = 2; taken.has(key(name)); n++) name = `${base} ${n}`;
  return name;
}

// How deeply the brackets in a piece of JSON text nest, without parsing it. Parsing or
// re-encoding something nested tens of thousands deep overflows the stack, so the relay
// measures first. Returns true as soon as the limit is passed.
function tooDeep(text, limit) {
  let depth = 0;
  let inString = false;
  for (let i = 0; i < text.length; i++) {
    const c = text.charCodeAt(i);
    if (inString) {
      if (c === 92) i++; // a backslash: skip whatever it escapes
      else if (c === 34) inString = false;
    } else if (c === 34) {
      inString = true;
    } else if (c === 123 || c === 91) {
      if (++depth > limit) return true;
    } else if (c === 125 || c === 93) {
      depth--;
    }
  }
  return false;
}

// "::ffff:10.0.0.1" and "10.0.0.1" are the same machine.
function normalizeAddress(address) {
  const text = String(address || "");
  return text.startsWith("::ffff:") && net.isIPv4(text.slice(7)) ? text.slice(7) : text;
}

function ipv4ToNumber(address) {
  const parts = address.split(".");
  return ((Number(parts[0]) << 24) | (Number(parts[1]) << 16) | (Number(parts[2]) << 8) | Number(parts[3])) >>> 0;
}

function isLoopback(address) {
  const normal = normalizeAddress(address);
  return normal === "::1" || (net.isIPv4(normal) && normal.startsWith("127."));
}

// Reads TRUSTED_PROXIES: addresses or IPv4 ranges (a.b.c.d/n) separated by commas.
// The word "no-loopback" stops this machine's own address from being trusted.
// Entries that are not an address are ignored, with a note in `ignored`.
function parseProxies(text) {
  const proxies = { loopback: true, exact: new Set(), ranges: [], ignored: [], open: [] };
  for (const raw of String(text || "").split(",")) {
    const entry = raw.trim();
    if (!entry) continue;
    if (entry === "no-loopback") {
      proxies.loopback = false;
      continue;
    }
    const [base, bits] = entry.split("/");
    if (bits !== undefined) {
      const size = Number(bits);
      if (net.isIPv4(base) && Number.isInteger(size) && size >= 0 && size <= 32) {
        const mask = size === 0 ? 0 : (0xffffffff << (32 - size)) >>> 0;
        proxies.ranges.push({ network: (ipv4ToNumber(base) & mask) >>> 0, mask });
        if (!isHomeRange(base, size)) proxies.open.push(entry);
      } else {
        proxies.ignored.push(entry);
      }
    } else if (net.isIP(entry)) {
      proxies.exact.add(normalizeAddress(entry));
    } else {
      proxies.ignored.push(entry);
    }
  }
  return proxies;
}

// The IPv4 ranges the internet can't reach: this machine, private networks, link-local, and
// the shared range phone companies use (RFC 6598).
const HOME_RANGES = [["127.0.0.0", 8], ["10.0.0.0", 8], ["172.16.0.0", 12], ["192.168.0.0", 16], ["169.254.0.0", 16], ["100.64.0.0", 10]];

// True when every address in a.b.c.d/n lies inside one of those ranges.
function isHomeRange(base, size) {
  return HOME_RANGES.some(([home, bits]) => size >= bits
    && ((ipv4ToNumber(base) ^ ipv4ToNumber(home)) >>> (32 - bits)) === 0);
}

function isTrustedProxy(address, proxies) {
  const normal = normalizeAddress(address);
  if (proxies.loopback && isLoopback(normal)) return true;
  if (proxies.exact.has(normal)) return true;
  if (!net.isIPv4(normal)) return false;
  const value = ipv4ToNumber(normal);
  return proxies.ranges.some((range) => ((value & range.mask) >>> 0) === range.network);
}

// The address a connection is counted under. The x-real-ip header is only believed when the
// connection itself comes from a proxy we trust. From anyone else it is ignored, or a visitor
// could pick a new address for every connection, or borrow somebody else's.
function clientAddress(peerAddress, headers, proxies) {
  const peer = normalizeAddress(peerAddress);
  if (!isTrustedProxy(peer, proxies)) return peer;
  const claimed = normalizeAddress(String(headers["x-real-ip"] || "").trim());
  return net.isIP(claimed) ? claimed : peer;
}

// The network an address is counted under: an IPv4 address whole, an IPv6 address cut to its
// first half (/64). One home has billions of IPv6 addresses, so counting whole ones counts nothing.
function networkOf(address) {
  if (!net.isIPv6(address)) return address;
  const [left, right] = address.split("%")[0].split("::").map((half) => (half ? half.split(":") : []));
  // "::" stands for as many zero groups as it takes to make eight (a dotted ending counts as two).
  const missing = right ? 8 - left.length - right.length - (address.includes(".") ? 1 : 0) : 0;
  const groups = [...left, ...Array(missing).fill("0"), ...(right || [])].slice(0, 4);
  return `${groups.map((group) => parseInt(group, 16).toString(16)).join(":")}::/64`;
}

// The wider network an IPv6 network sits in (its /48), or null for IPv4. One customer can be
// handed a whole /48, which is 65,536 of the /64 networks the limits count.
function widerNetwork(network) {
  return String(network).endsWith("::/64") ? `${network.split(":").slice(0, 3).join(":")}::/48` : null;
}

// A short tag that stands in for an address in the log. The salt is made up when the
// relay starts and never stored, so a log line can't be turned back into an address.
function makeAddressTagger() {
  const salt = crypto.randomBytes(16);
  return (address) =>
    crypto.createHash("sha256").update(salt).update(String(address)).digest("hex").slice(0, 8);
}

// Forgets the per-address counters whose minute is over, so the tables can't grow for ever.
function pruneExpired(table, now) {
  for (const [key, entry] of table) {
    if (now > entry.resetAt) table.delete(key);
  }
}

module.exports = {
  networkOf,
  widerNetwork,
  pruneExpired,
  isPlainObject,
  sanitizeName,
  parseProxies,
  clientAddress,
  headsIn,
};

// Run as a program. A setting that makes no sense is one plain line and exit code 1.
if (require.main === module) {
  try {
    serve();
  } catch (error) {
    console.error(`[Relay] Can't start: ${error.message}`);
    process.exit(1);
  }
}
