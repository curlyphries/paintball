// Checks the relay against a real relay on a spare local port: first the routing rules,
// then what one visitor may not do to everybody else.
// Run: npm test   (from server/)   or   node server/test.js
// Exits 0 when every check passes. The relays it starts are always stopped again.
const { test, after, afterEach } = require("node:test");
const assert = require("node:assert/strict");
const { spawnSync } = require("child_process");
const crypto = require("crypto");
const net = require("net");
const path = require("path");
const WebSocket = require("ws");
const guard = require("./index");
const kit = require("./test-kit");

const { sleep, client, room, runTests, closeAll, freePort } = kit;

// The routing checks print their own ok / FAIL lines, as they always have. These count the
// FAILs and remember every relay, so Node's test runner can give the verdict at the end
// and nothing is left running.
let failed = 0;
const started = [];
const visitors = [];
const sockets = [];

function check(ok, what) {
  if (!kit.check(ok, what)) failed++;
  return ok;
}

async function startRelay(env) {
  const relay = await kit.startRelay(env);
  started.push(relay);
  return relay;
}

// The kit catches a check that throws and prints FAIL itself. This lets the count see it too.
function counted(fn) {
  const wrapped = async (relay, address) => {
    try {
      await fn(relay, address);
    } catch (error) {
      failed++;
      throw error;
    }
  };
  return Object.defineProperty(wrapped, "name", { value: fn.name });
}

afterEach(() => {
  closeAll();
  for (const visitor of visitors.splice(0)) visitor.ws.terminate();
  for (const socket of sockets.splice(0)) socket.destroy();
});
after(() => {
  for (const relay of started) relay.stop();
});

const HOST_QUIET_MS = 400;
const LOBBY_HOST_QUIET_MS = 1200;
const JOIN_REFUSED = /^Can't join that room/;

async function testRouting(relay, address) {
  const { host, others } = await room(relay, 2, address);
  const [a, b] = others;
  check(a.joined && a.joined.playerId === 2 && b.joined.playerId === 3, "ids are handed out 1, 2, 3");
  a.send({ type: "game_data", data: { t: "state", id: 99 } });
  const atHost = await host.wait("game_data");
  const atB = await b.wait("game_data");
  check(atHost && atHost.from === 2, "game_data is stamped with the sender's id, whatever it claims");
  check(atB && atB.data.t === "state", "game_data reaches the other guest unchanged");
  await sleep(50);
  check(a.count("game_data") === 0, "game_data is not echoed to its sender");
}

// During a match: the one who asks becomes host, and only once the host has gone quiet.
async function testClaimHost(relay, address) {
  const { host, others } = await room(relay, 2, address);
  const [a, b] = others;
  host.send({ type: "start_game" });
  await b.wait("game_started");
  host.send({ type: "game_data", data: { t: "score" } });
  await sleep(50);
  b.send({ type: "claim_host" });
  const denied = await b.wait("host_claim_denied");
  check(denied && denied.reason === "host_active", "claim_host is refused while the host is talking");
  check(b.count("host_changed") === 0, "a refused claim changes nothing");

  // Player 2 has gone quiet too (both tabs in the background). Player 3 is the one awake.
  await sleep(HOST_QUIET_MS + 150);
  const before = [host.inbox.length, a.inbox.length, b.inbox.length];
  b.send({ type: "claim_host" });
  const told = await b.wait("you_are_host", before[2]);
  const changedA = await a.wait("host_changed", before[1]);
  const changedB = await b.wait("host_changed", before[2]);
  const changedHost = await host.wait("host_changed", before[0]);
  check(told !== null, "whoever asked becomes host, not the lowest id");
  check(a.count("you_are_host") === 0, "a quiet machine with a lower id is not handed the room");
  check(changedA && changedA.hostId === 3 && changedB && changedB.hostId === 3, "host_changed names the new host to everyone");
  check(changedHost && changedHost.hostId === 3, "the old host is told too");
  const flags = changedB ? changedB.players.map((p) => `${p.id}:${p.isHost}`).join(",") : "";
  check(flags === "1:false,2:false,3:true", "the player list carries the new host flag");

  // The new host is talking, so the room does not bounce on to the next one who asks.
  a.send({ type: "claim_host" });
  const second = await a.wait("host_claim_denied");
  check(second && second.reason === "host_active", "a second claim straight after is refused");

  const beforeInfo = host.inbox.length;
  host.send({ type: "room_info" });
  const info = await host.wait("room_info", beforeInfo);
  check(info && info.hostId === 3 && info.players.length === 3, "room_info tells anyone who the host is now");

  const beforeOwn = b.inbox.length;
  b.send({ type: "claim_host" });
  const own = await b.wait("host_claim_denied", beforeOwn);
  check(own && own.reason === "already_host", "the host cannot claim from itself");

  // The old host is still in the room but may not do host-only things any more.
  const beforeError = host.inbox.length;
  host.send({ type: "start_game" });
  const error = await host.wait("error", beforeError);
  check(error !== null, "the replaced host can no longer start the game");
}

// In the lobby the host only speaks now and then, so a claim needs a much longer silence.
async function testClaimHostInTheLobby(relay, address) {
  const { host, others } = await room(relay, 1, address);
  const [a] = others;
  await sleep(HOST_QUIET_MS + 200);
  a.send({ type: "claim_host" });
  const early = await a.wait("host_claim_denied");
  check(early && early.reason === "host_active", "a lobby host quiet for a moment keeps the room");

  // A host that keeps saying something is never replaced, however long it goes on.
  for (let i = 0; i < 5; i++) {
    host.send({ type: "game_data", data: { t: "lobby_state" } });
    await sleep(LOBBY_HOST_QUIET_MS / 3);
  }
  const beforeBusy = a.inbox.length;
  a.send({ type: "claim_host" });
  check((await a.wait("host_claim_denied", beforeBusy)) !== null, "a lobby host that keeps talking is never replaced");

  await sleep(LOBBY_HOST_QUIET_MS + 200);
  const before = a.inbox.length;
  a.send({ type: "claim_host" });
  check((await a.wait("you_are_host", before)) !== null, "a lobby host silent for long enough can be replaced");
}

async function testHostLeaves(relay, address) {
  const { host, others } = await room(relay, 2, address);
  const [a, b] = others;
  host.ws.close();
  const told = await a.wait("you_are_host");
  const changed = await b.wait("host_changed");
  const left = await b.wait("player_left");
  check(told !== null && changed && changed.hostId === 2, "a host who leaves the lobby is replaced by the lowest id");
  check(left && left.playerId === 1, "player_left still goes out when the host leaves");
}

// A host who walks out of a live match hands over at once, to somebody still playing.
async function testResignHost(relay, address) {
  const { host, others } = await room(relay, 2, address);
  const [a, b] = others;
  a.send({ type: "resign_host" });
  await sleep(100);
  check(a.count("host_changed") === 0 && host.count("host_changed") === 0, "only the host can resign");

  host.send({ type: "start_game" });
  await b.wait("game_started");
  // Player 3 is in the match and sending. Player 2 is not (back in the lobby, say).
  b.send({ type: "game_data", data: { t: "state" } });
  await sleep(50);
  const started = Date.now();
  host.send({ type: "resign_host" });
  const told = await b.wait("you_are_host");
  const changed = await host.wait("host_changed");
  check(told !== null && changed && changed.hostId === 3, "the host who resigns is replaced by somebody still playing");
  check(Date.now() - started < HOST_QUIET_MS, "and at once, with no wait for it to be noticed missing");
  check(a.count("you_are_host") === 0, "the room is not handed to a machine that is not in the match");
  check(host.count("player_left") === 0, "the old host stays in the room");

  // The same choice when the host's connection simply drops during a match.
  // Player 2 is playing now and player 1 (the one who resigned) is not.
  a.send({ type: "game_data", data: { t: "state" } });
  await sleep(50);
  const beforeDrop = host.inbox.length;
  b.ws.close();
  const next = await host.wait("host_changed", beforeDrop);
  check(next && next.hostId === 2, "a host who drops mid-match is replaced by somebody still playing");
}

async function testReopen(relay, address) {
  const { host, code, others } = await room(relay, 1, address);
  host.send({ type: "start_game" });
  await others[0].wait("game_started");
  const late = await client(relay, address);
  late.send({ type: "join_room", code, name: "Late" });
  const refused = await late.wait("error");
  check(refused && JOIN_REFUSED.test(refused.message), "nobody joins while a match is running");
  late.send({ type: "join_room", code: "ZZZZZZ", name: "Late" });
  const missing = await late.wait("error", 1);
  check(missing && missing.message === refused.message, "a room that is playing and one that isn't there get the same answer");
  others[0].send({ type: "reopen_room" });
  const notHost = await others[0].wait("error");
  check(notHost !== null, "only the host may reopen the room");
  host.send({ type: "reopen_room" });
  await sleep(50);
  const before = late.inbox.length;
  late.send({ type: "join_room", code, name: "Late" });
  check((await late.wait("room_joined", before)) !== null, "a reopened room takes new players");
}

async function testRoomSize(relay, address) {
  const { code, others } = await room(relay, 9, address);
  check(others.every((g) => g.joined !== null), "ten people fit in one room from one address");
  // From next door: the same address is already at its ten connections.
  const extra = await client(relay, "198.51.100.200");
  extra.send({ type: "join_room", code, name: "Eleven" });
  const full = await extra.wait("error");
  check(full && JOIN_REFUSED.test(full.message), "the eleventh is refused");
}

// Bot ids start at 100 in the game, so a player id must stay small however long a room lives.
async function testIdsAreReused(relay, address) {
  const { code, others } = await room(relay, 2, address);
  others[0].ws.close();
  await sleep(50);
  let highest = 0;
  let firstBack = 0;
  for (let i = 0; i < 14; i++) {
    const visitor = await client(relay, `198.51.100.${10 + i}`);
    visitor.send({ type: "join_room", code, name: "Visitor" });
    const joined = await visitor.wait("room_joined");
    if (!joined) break;
    if (i === 0) firstBack = joined.playerId;
    highest = Math.max(highest, joined.playerId);
    visitor.ws.close();
    await sleep(30);
  }
  check(firstBack === 2, "the lowest free id is handed out again (2 after player 2 left)");
  check(highest > 0 && highest <= 10, `ids stay within the room size after many joins (highest ${highest})`);
}

async function testRateLimit(relay, address) {
  const { host, others } = await room(relay, 1, address);
  await sleep(1100); // a fresh one-second window, so create_room isn't counted in it
  const before = relay.log().length;
  for (let i = 0; i < 100; i++) host.send({ type: "game_data", data: { n: i } });
  await sleep(300);
  const got = others[0].count("game_data");
  check(got === 60, `60 of 100 messages in one second get through (${got} did)`);
  const lines = relay.log().slice(before).split("\n").filter((l) => l.includes("Rate limit"));
  check(lines.length === 1, `the drop is logged, once a second at most (${lines.length} line)`);
  check(lines.length > 0 && /dropped 1 message/.test(lines[0]), "the log line counts what was dropped");
  await sleep(1100);
  for (let i = 0; i < 70; i++) host.send({ type: "game_data", data: { n: i } });
  await sleep(300);
  const again = relay.log().slice(before).split("\n").filter((l) => l.includes("Rate limit"));
  check(again.length === 2 && /dropped 40 message/.test(again[1]), "the next line carries the drops in between");
}

// Guessing codes: the limit follows the address, not the connection.
async function testJoinThrottle(relay, address) {
  let last = null;
  for (let i = 0; i < 11; i++) {
    const guesser = await client(relay, address);
    guesser.send({ type: "join_room", code: "QQQQQQ", name: "Guess" });
    last = await guesser.wait("error");
    guesser.ws.close();
  }
  check(last && /Too many join attempts/.test(last.message), "the eleventh guess from one address is refused, fresh connection or not");
  const neighbour = await client(relay, "198.51.100.77");
  neighbour.send({ type: "join_room", code: "QQQQQQ", name: "Guess" });
  const other = await neighbour.wait("error");
  check(other && JOIN_REFUSED.test(other.message), "another address is not slowed down by it");
}

async function testRoomsPerAddress(relay, address) {
  const holders = [];
  for (let i = 0; i < 4; i++) {
    const holder = await client(relay, address);
    holder.send({ type: "create_room", name: "Holder" });
    holders.push(holder);
  }
  await holders[3].wait("error");
  const made = holders.filter((h) => h.count("room_created") === 1).length;
  check(made === 3, `one address holds three rooms open at most (${made} made)`);
  const refusal = holders[3].inbox.find((m) => m.type === "error");
  check(refusal && /Too many rooms/.test(refusal.message), "the fourth is told why");
  const neighbour = await client(relay, "198.51.100.78");
  neighbour.send({ type: "create_room", name: "Neighbour" });
  check((await neighbour.wait("room_created")) !== null, "another address can still make a room");
}

// A room is aged from the last thing anybody said in it, not from when it was made.
async function testIdleRooms() {
  const relay = await startRelay({ ROOM_IDLE_MS: "700", ROOM_SWEEP_MS: "100" });
  const busy = await room(relay, 1, "203.0.113.201");
  const idle = await room(relay, 1, "203.0.113.202");
  for (let i = 0; i < 12; i++) {
    busy.host.send({ type: "game_data", data: { t: "state" } });
    await sleep(120);
  }
  check(busy.host.count("room_closed") === 0, "a room in use is not closed, however old it is");
  const closedHost = await idle.host.wait("room_closed");
  const closedGuest = await idle.others[0].wait("room_closed");
  check(closedHost !== null && closedGuest !== null, "a room nobody uses is closed and everyone in it is told");
  const before = idle.host.inbox.length;
  idle.host.send({ type: "create_room", name: "Again" });
  const again = await idle.host.wait("room_created", before);
  check(again !== null, "after that the same connection can make a new room");
  relay.stop();
}

function testCounterPruning() {
  const table = new Map([["old", { count: 3, resetAt: 1000 }], ["fresh", { count: 1, resetAt: 9000 }]]);
  guard.pruneExpired(table, 5000);
  check(!table.has("old") && table.has("fresh"), "per-address counters are forgotten once their minute is over");
}

async function main() {
  const relay = await startRelay({
    HOST_QUIET_MS: String(HOST_QUIET_MS),
    LOBBY_HOST_QUIET_MS: String(LOBBY_HOST_QUIET_MS),
  });
  await runTests(relay, [
    testRouting, testClaimHost, testClaimHostInTheLobby, testHostLeaves, testResignHost,
    testReopen, testRoomSize, testIdsAreReused, testRateLimit, testJoinThrottle,
    testRoomsPerAddress,
  ].map(counted));
  console.log("-- testIdleRooms");
  await testIdleRooms();
  console.log("-- testCounterPruning");
  testCounterPruning();
}

test("the routing rules", async () => {
  await main();
  assert.equal(failed, 0, `${failed} of the checks above said FAIL`);
});

// --- Settings, names and addresses ---
// From here on each check is a test of Node's own runner.

let lastAddress = 0;
// A made-up address for each check, so one check's per-address limits don't trip the next.
const anAddress = () => `192.0.2.${++lastAddress}`;

// A relay started the kit's way, stopped when the test ends.
async function relayFor(t, env) {
  const relay = await startRelay(env);
  t.after(() => relay.stop());
  return relay;
}

// A bare connection, for what the kit's client doesn't give: any headers, and the reason
// a connection was closed with.
function visit(relay, headers = {}) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(relay.url, { headers });
    const visitor = { ws, closed: null };
    visitors.push(visitor);
    ws.on("close", (code, reason) => { visitor.closed = { code, reason: String(reason) }; });
    ws.on("error", reject);
    ws.on("open", () => resolve(visitor));
  });
}

// Any connection gets an answer to a type the relay doesn't know, in a room or not. So this
// tells whether a connection still gets through.
async function answers(who) {
  const from = who.inbox.length;
  who.send({ type: "anybody_there" });
  return (await who.wait("error", from)) !== null;
}

test("MAX_ROOMS is the number of rooms that fit", async (t) => {
  const relay = await relayFor(t, { MAX_ROOMS: "2" });
  await room(relay, 1, anAddress());
  const second = await client(relay, anAddress());
  second.send({ type: "create_room", name: "Second" });
  assert.ok(await second.wait("room_created"), "the second room fits");
  const third = await client(relay, anAddress());
  third.send({ type: "create_room", name: "Third" });
  assert.match((await third.wait("error")).message, /^Server is full/, "the third room is past MAX_ROOMS");
  second.ws.close();
  await sleep(50);
  third.send({ type: "create_room", name: "Third" });
  assert.ok(await third.wait("room_created"), "a place that frees up can be taken");
});

test("MAX_CONNECTIONS turns away the connection past it with \"Server is full\"", async (t) => {
  const relay = await relayFor(t, { MAX_CONNECTIONS: "3" });
  const inside = [];
  for (let i = 0; i < 3; i++) inside.push(await visit(relay, { "x-real-ip": anAddress() }));
  const extra = await visit(relay, { "x-real-ip": anAddress() });
  await sleep(150);
  assert.deepEqual(extra.closed, { code: 1013, reason: "Server is full" });
  assert.ok(inside.every((visitor) => visitor.closed === null), "the three inside stay");
  inside[0].ws.close();
  await sleep(100);
  const next = await visit(relay, { "x-real-ip": anAddress() });
  await sleep(150);
  assert.equal(next.closed, null, "a place that frees up can be taken");
});

test("a full room, one that is playing and a wrong code all get the same answer", async (t) => {
  const relay = await relayFor(t, {});
  const { host, code, others } = await room(relay, 9, anAddress());
  const guesser = await client(relay, anAddress());
  guesser.send({ type: "join_room", code: "ZZZZZZ", name: "Guess" });
  const wrong = await guesser.wait("error");
  assert.match(wrong.message, JOIN_REFUSED);
  assert.deepEqual(Object.keys(wrong), ["type", "message"], "and it says nothing more");
  guesser.send({ type: "join_room", code, name: "Guess" });
  assert.deepEqual(await guesser.wait("error", 1), wrong, "a full room");

  others[8].ws.close();
  host.send({ type: "start_game" });
  await others[0].wait("game_started");
  await sleep(50);
  guesser.send({ type: "join_room", code, name: "Guess" });
  assert.deepEqual(await guesser.wait("error", 2), wrong, "a room with a free place that is playing");
  assert.equal(host.count("player_joined"), 9, "nobody came in after the nine guests");
});

test("two addresses in one /64 share a limit and two IPv4 addresses don't", async (t) => {
  assert.equal(guard.networkOf("2001:db8:1:2:aaaa:bbbb:cccc:dddd"), guard.networkOf("2001:db8:1:2::1"));
  assert.equal(guard.networkOf("2001:DB8:0001:0002::9"), guard.networkOf("2001:db8:1:2::1"), "however it is written");
  assert.notEqual(guard.networkOf("2001:db8:1:3::1"), guard.networkOf("2001:db8:1:2::1"), "the next /64 is another network");
  assert.equal(guard.networkOf("2001:db8::1"), "2001:db8:0:0::/64");
  assert.equal(guard.networkOf("203.0.113.7"), "203.0.113.7", "an IPv4 address is counted whole");

  const relay = await relayFor(t, {});
  const home = [];
  for (let i = 1; i <= 11; i++) home.push(await visit(relay, { "x-real-ip": `2001:db8:77:1::${i.toString(16)}` }));
  await sleep(200);
  const refused = home.filter((visitor) => visitor.closed !== null);
  assert.equal(refused.length, 1, "eleven addresses in one /64 are one network: the eleventh is refused");
  assert.deepEqual(home[10].closed, { code: 1008, reason: "Too many connections" });
  const nextDoor = await visit(relay, { "x-real-ip": "2001:db8:77:2::1" });
  await sleep(100);
  assert.equal(nextDoor.closed, null, "the /64 next door has its own count");

  const flat = [];
  for (let i = 0; i < 10; i++) flat.push(await visit(relay, { "x-real-ip": "198.51.100.1" }));
  const neighbour = await visit(relay, { "x-real-ip": "198.51.100.2" });
  await sleep(150);
  assert.ok(flat.every((visitor) => visitor.closed === null) && neighbour.closed === null,
    "ten from one IPv4 address don't use up the address beside it");
});

test("a direction character and a zero-width one are stripped from a name", async (t) => {
  assert.equal(guard.sanitizeName("\u202enimdA"), "nimdA", "the character that flips the reading direction");
  assert.equal(guard.sanitizeName("Ad\u200bmin"), "Admin", "a zero-width space");
  assert.equal(guard.sanitizeName("\u2066Sam\u2069\u200d\ufeff\u00ad"), "Sam", "isolates, joiner, byte order mark, soft hyphen");
  assert.equal(guard.sanitizeName("\u200b\u3164\u2060", "Player 4"), "Player 4", "a name of nothing visible is no name");
  assert.equal(guard.sanitizeName("Zoë 🙂 Ñandú"), "Zoë 🙂 Ñandú", "letters and emoji people really use are kept");

  const relay = await relayFor(t, {});
  const host = await client(relay, anAddress());
  host.send({ type: "create_room", name: "\u202eEve\u200b" });
  const created = await host.wait("room_created");
  assert.equal(created.players[0].name, "Eve");
  const guest = await client(relay, anAddress());
  guest.send({ type: "join_room", code: created.code, name: "\u200b\u200f" });
  assert.equal((await guest.wait("room_joined")).players[1].name, "Player 2", "an unseen name falls back to the usual one");
});

test("an unknown type gets an error", async (t) => {
  const relay = await relayFor(t, {});
  const asker = await client(relay, anAddress());
  asker.send({ type: "no_such_type", on: true, page: 1 });
  assert.deepEqual(await asker.wait("error"), { type: "error", message: "Unknown message type" });
});

// --- What one visitor may not do to everybody else ---

// One text message as a WebSocket frame, the way a client has to send it (masked).
function frame(text, mask = crypto.randomBytes(4)) {
  const body = Buffer.from(text);
  const head = body.length < 126 ? [0x81, 0x80 | body.length] : [0x81, 0x80 | 126, body.length >> 8, body.length & 255];
  return Buffer.concat([Buffer.from(head), mask, body.map((byte, at) => byte ^ mask[at % 4])]);
}

// A game connection made by hand on a bare TCP socket, for what no WebSocket library will
// do: send several messages in one network write, and never say goodbye when told to go.
// `text` collects what the relay sent (its messages are readable in there as they are).
function bare(relay, address, messages = []) {
  return new Promise((resolve) => {
    const socket = net.connect(relay.port, "127.0.0.1");
    const seen = { socket, text: "", closed: false };
    sockets.push(socket);
    socket.on("connect", () => socket.write("GET / HTTP/1.1\r\nHost: localhost\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
      + `Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\nX-Real-IP: ${address}\r\n\r\n`));
    socket.once("data", () => {
      if (messages.length > 0) socket.write(Buffer.concat(messages.map((msg) => frame(JSON.stringify(msg)))));
      resolve(seen);
    });
    socket.on("data", (chunk) => { seen.text += chunk.toString("latin1"); });
    socket.on("close", () => { seen.closed = true; });
    socket.on("error", () => {});
  });
}

// The order in which the named message types first show up in what a bare connection was sent.
const orderOf = (seen, types) => types.map((type) => [seen.text.indexOf(`"type":"${type}"`), type])
  .filter(([at]) => at >= 0).sort((a, b) => a[0] - b[0]).map(([, type]) => type);

test("connections that were turned away don't make the server full", async (t) => {
  const relay = await relayFor(t, { MAX_CONNECTIONS: "12" });
  const before = await visit(relay, { "x-real-ip": anAddress() });
  await sleep(100);
  assert.equal(before.closed, null);
  before.ws.close();

  // One address opens three times what the server holds. Ten are let in (one network's
  // share). The rest are told to go and never answer.
  const pest = "203.0.113.66";
  const opened = [];
  for (let i = 0; i < 36; i++) opened.push(await bare(relay, pest));
  await sleep(150);
  assert.equal(opened.filter((seen) => seen.text.includes("Too many connections")).length, 26, "26 of the 36 were turned away");

  const visitor = await visit(relay, { "x-real-ip": anAddress() });
  await sleep(200);
  assert.equal(visitor.closed, null, "somebody from another address still gets in, at once");
  visitor.ws.send(JSON.stringify({ type: "create_room", name: "Visitor" }));

  await sleep(1300);
  assert.equal(opened.filter((seen) => seen.closed).length, 26, "the relay hung up on every one it turned away, within a second or so");
  const second = await visit(relay, { "x-real-ip": anAddress() });
  const third = await visit(relay, { "x-real-ip": anAddress() });
  await sleep(200);
  assert.equal(second.closed, null, "the twelfth place is still there for somebody");
  assert.deepEqual(third.closed, { code: 1013, reason: "Server is full" }, "and the cap still counts the ones that are in");
});

test("a connection that keeps flooding is closed, and its network waits", async (t) => {
  const relay = await relayFor(t, {});
  const home = anAddress();
  const { host, others } = await room(relay, 1, home);
  const closed = new Promise((resolve) => host.ws.on("close", (code, reason) => resolve({ code, reason: String(reason) })));
  await sleep(1100); // a fresh one-second window, so create_room isn't counted in it

  // 800 messages at once: 60 get through, and the 601st drop is one too many.
  for (let i = 0; i < 800; i++) host.send({ type: "game_data", data: { n: i } });
  assert.deepEqual(await Promise.race([closed, sleep(4000).then(() => "still connected after 4 s")]),
    { code: 1008, reason: "Too many messages" });
  assert.equal(others[0].count("game_data"), 60, "the cap itself is what it always was");
  assert.ok(await others[0].wait("player_left"), "the room is told the flooder left");
  assert.match(relay.log(), /Closed a connection that kept flooding \(player 1 in room [A-Z0-9]{6}, [0-9a-f]{8}, 601 messages dropped\)/);

  const again = await visit(relay, { "x-real-ip": home });
  const neighbour = await visit(relay, { "x-real-ip": anAddress() });
  await sleep(200);
  assert.deepEqual(again.closed, { code: 1008, reason: "Too many messages" }, "a new connection from that network is turned away for now");
  assert.equal(neighbour.closed, null, "anybody else is not");
  assert.equal(others[0].state.closed, false, "and whoever was already connected from that network stays");
});

test("one person can't make the relay pour megabytes at the room", async (t) => {
  const relay = await relayFor(t, {});
  const { host, others } = await room(relay, 2, anAddress());
  let bytes = 0;
  for (const member of [host, others[1]]) member.ws.on("message", (data) => { bytes += data.length; });

  // 40 messages of 60 KB inside a second: under the message cap and under the size cap,
  // and 2.4 MB all the same. Each would go to two people.
  const pad = "x".repeat(60 * 1024);
  for (let i = 0; i < 40; i++) others[0].send({ type: "game_data", data: { pad, i } });
  await sleep(600);
  const megabytes = bytes / (1024 * 1024);
  assert.ok(megabytes > 0.9 && megabytes < 1.6, `about 1.1 MB went out on its say-so, not 4.7 (${megabytes.toFixed(2)} MB did)`);
  assert.match(relay.log(), /Rate limit: dropped/, "the log says messages were dropped");
  assert.equal(others[0].state.closed, false, "the sender is not thrown out for one burst");

  // An ordinary message still fits straight away, because it costs next to nothing.
  const before = host.inbox.length;
  others[0].send({ type: "game_data", data: { t: "state" } });
  assert.ok(await host.wait("game_data", before), "small messages keep flowing");
});

test("a connection that never says anything is hung up on", async (t) => {
  const relay = await relayFor(t, { HANDSHAKE_MS: "300" });
  const silent = { closed: false };
  const socket = net.connect(relay.port, "127.0.0.1");
  sockets.push(socket);
  socket.on("close", () => { silent.closed = true; });
  socket.on("error", () => {});
  const player = await client(relay, anAddress());
  await sleep(150);
  assert.equal(silent.closed, false, "not straight away");
  await sleep(500);
  assert.equal(silent.closed, true, "but once it has said nothing for long enough");
  assert.ok(await answers(player), "a game connection is not on that clock, however quiet it is");

  // And a plain web request to the port is told this is not a web page.
  const answer = await new Promise((resolve) => {
    const web = net.connect(relay.port, "127.0.0.1", () => web.write("GET / HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n"));
    sockets.push(web);
    let text = "";
    web.on("data", (chunk) => { text += chunk; });
    web.on("close", () => resolve(text));
    web.on("error", () => resolve(text));
  });
  assert.match(answer, /^HTTP\/1\.1 426 Upgrade Required/);
});

// A plain connection that writes `text` (or nothing) and remembers what came back. `from`
// is the address of this machine it comes from, for the checks that need several networks.
function knock(relay, text = "", from = "127.0.0.1") {
  return new Promise((resolve) => {
    const socket = net.connect({ port: relay.port, host: "127.0.0.1", localAddress: from }, () => {
      socket.setNoDelay(true);
      if (text) socket.write(text);
      resolve(seen);
    });
    const seen = { socket, text: "", closed: false, answers: () => (seen.text.match(/HTTP\/1\.1 426/g) || []).length };
    sockets.push(socket);
    socket.on("data", (chunk) => { seen.text += chunk.toString("latin1"); });
    socket.on("close", () => { seen.closed = true; });
    socket.on("error", () => {});
  });
}
const WEB_REQUEST = "GET / HTTP/1.1\r\nHost: localhost\r\n\r\n";

// Node reads every web request written ahead on a connection
// before it asks the relay about any of them, and a few megabytes of them made every match
// stand still for a quarter of a second at a time.
test("a pile of web requests written ahead is closed unread", async (t) => {
  const relay = await relayFor(t, {});
  const { host, others } = await room(relay, 1, anAddress());

  const few = await knock(relay, WEB_REQUEST.repeat(8));
  await sleep(300);
  assert.deepEqual([few.answers(), few.closed], [8, false], "eight in one go are answered as ever, and the connection stays");

  // 36,000 of them (1.3 MB) in one write, with a message for the room sent right behind.
  const pile = await knock(relay, WEB_REQUEST.repeat(36000));
  const before = others[0].inbox.length;
  const sent = Date.now();
  host.send({ type: "game_data", data: { t: "state" } });
  assert.ok(await others[0].wait("game_data", before), "the room's own messages keep flowing");
  const took = Date.now() - sent;
  await sleep(400);
  assert.deepEqual([pile.answers(), pile.closed], [0, true], "not one of the pile was worked on, and the connection is gone");
  assert.match(relay.log(), /Closed a connection unread: it wrote a pile of web requests ahead/);
  assert.ok(took < 150, `the room's message was not held up behind the pile (it took ${took} ms. Read whole, the pile takes over 200)`);

  // A pile with a byte of body between its requests is a pile all the same. (Which is why
  // the door counts every blank line and does not try to tell a request's end from its body.)
  const withBodies = "POST / HTTP/1.1\r\nHost: localhost\r\nContent-Length: 1\r\n\r\na";
  const fewBodies = await knock(relay, withBodies.repeat(8));
  const hidden = await knock(relay, withBodies.repeat(20000));
  await sleep(400);
  assert.deepEqual([fewBodies.answers(), fewBodies.closed], [8, false], "eight requests with a body each are answered");
  assert.deepEqual([hidden.answers(), hidden.closed], [0, true], "20,000 of them are closed unread");

  // The same pile in the bytes of a game connection is the game's own business: the door
  // stops watching once a connection is a game connection. (Blank lines between the parts
  // of a message are allowed, and a mask of zeros sends them as they are.)
  const player = await bare(relay, anAddress(), [{ type: "create_room", name: "Blank" }]);
  await sleep(200);
  const guest = await client(relay, anAddress());
  guest.send({ type: "join_room", code: /"code":"([A-Z0-9]{6})"/.exec(player.text)[1], name: "Guest" });
  assert.ok(await guest.wait("room_joined"));
  player.socket.write(frame(`{"type":"game_data",${"\r\n\r\n".repeat(20)}"data":{"t":"state"}}`, Buffer.alloc(4)));
  assert.ok(await guest.wait("game_data"), "a game message with twenty blank lines in it is passed on");
  assert.equal(player.closed, false);
});

test("one network gets so many connections and web requests at the door", async (t) => {
  // By default this machine's own address is a trusted proxy and is not counted as a
  // network at all. Here it is a visitor like any other.
  const relay = await relayFor(t, { TRUSTED_PROXIES: "no-loopback", DOOR_WINDOW_MS: "2500" });
  const quick = [];
  for (let i = 0; i < 80; i++) {
    quick.push(await knock(relay));
    if (i % 20 === 19) await sleep(60); // let the relay see them go, so they are never all open at once
    else quick[i].socket.destroy();
  }
  const kept = quick.filter((seen, i) => i % 20 === 19);
  const late = await knock(relay, WEB_REQUEST);
  await sleep(300);
  assert.equal(kept.filter((seen) => seen.closed).length, 0, "eighty connections in a row are let in");
  assert.deepEqual([late.closed, late.text], [true, ""], "the eighty-first is closed unread");
  await assert.rejects(client(relay), "and so is a game connection from that network, for now");
  assert.match(relay.log(), /Closed a connection unread: too many connections or web requests from [0-9a-f]{8}/);
  for (const seen of kept) seen.socket.destroy();

  await sleep(2600);
  const player = await client(relay);
  assert.ok(await answers(player), "a few seconds later the door is open again");

  // Web requests are counted the same way: 240 are answered, and the next one shuts the door.
  await sleep(2600);
  const askers = [];
  for (let i = 0; i < 30; i++) askers.push(await knock(relay, WEB_REQUEST.repeat(8)));
  await sleep(300);
  assert.equal(askers.reduce((sum, seen) => sum + seen.answers(), 0), 240);
  const over = await knock(relay, WEB_REQUEST);
  const after = await knock(relay, WEB_REQUEST);
  await sleep(300);
  assert.deepEqual([over.answers(), over.closed, after.answers(), after.closed], [0, true, 0, true], "the 241st is closed unread, and so is whatever that network opens next");
  assert.equal(player.state.closed, false, "whoever was already playing from that network stays");
});

// A request whose last byte comes in a read of its own once went uncounted, which let one
// address have 86,947 answered in a minute where 1,440 are allowed.
test("a web request that arrives in pieces is counted like any other", async (t) => {
  // The counting itself, on every way of cutting the same bytes up.
  const stream = Buffer.from(`${WEB_REQUEST.repeat(3)}\r\n\r\n\r\n${WEB_REQUEST}POST / HTTP/1.1\r\n\r\n\r\r\n\r\n`);
  const whole = guard.headsIn({ _doorEnd: 0 }, stream, 1000);
  assert.equal(whole, 7, "three requests, a blank line and a half that no request owns, then three more ends");
  for (let size = 1; size <= 9; size++) {
    for (let first = 1; first <= size; first++) {
      const socket = { _doorEnd: 0 };
      let found = 0;
      for (let at = 0; at < stream.length; at += at === 0 ? first : size) {
        found += guard.headsIn(socket, stream.subarray(at, at + (at === 0 ? first : size)), 1000);
      }
      assert.equal(found, whole, `cut into reads of ${size} bytes after a first of ${first}`);
    }
  }
  assert.equal(guard.headsIn({ _doorEnd: 0 }, Buffer.from(WEB_REQUEST.repeat(50)), 9), 9, "it stops counting where it is told to");

  // And at a real relay: 300 requests on one connection, each one's blank line split a
  // different way, each sent once the one before was answered.
  const relay = await relayFor(t, { TRUSTED_PROXIES: "no-loopback" });
  const slow = await knock(relay);
  for (let i = 0; i < 300 && !slow.closed; i++) {
    const cut = WEB_REQUEST.length - 1 - (i % 3);
    slow.socket.write(WEB_REQUEST.slice(0, cut));
    await sleep(2);
    if (!slow.closed) slow.socket.write(WEB_REQUEST.slice(cut));
    for (let n = 0; n < 200 && slow.answers() <= i && !slow.closed; n++) await sleep(1);
  }
  await sleep(200);
  assert.deepEqual([slow.answers(), slow.closed], [240, true], "240 are answered, and the next one shuts the door");
});

// Connections opened slowly enough and then kept open used to pile up until nobody new could
// connect at all. So the door counts the ones that are kept as well as the new ones.
test("one network can hold only so many connections open that are not game connections", async (t) => {
  const relay = await relayFor(t, { TRUSTED_PROXIES: "no-loopback", HANDSHAKE_MS: "2000" });
  const players = [];
  for (let i = 0; i < 10; i++) players.push(await client(relay));
  const slow = [];
  for (let i = 0; i < 60; i++) slow.push(await knock(relay, "GET / HTTP/1.1\r\nX-Slow: "));
  await sleep(200);
  assert.equal(slow.filter((seen) => !seen.closed).length, 30, "thirty slow connections are kept, with ten people playing from there too");
  assert.deepEqual(slow.map((seen) => seen.closed).indexOf(true), 30, "and it is the later ones that are closed");
  assert.match(relay.log(), /Closed a connection unread: too many connections or web requests from [0-9a-f]{8}/);
  // Room is made the moment one of them goes.
  for (const seen of slow.slice(0, 5)) seen.socket.destroy();
  await sleep(100);
  const next = [];
  for (let i = 0; i < 6; i++) next.push(await knock(relay, "GET / HTTP/1.1\r\nX-Slow: "));
  await sleep(200);
  assert.deepEqual(next.map((seen) => seen.closed), [false, false, false, false, false, true], "five went, so five more fit");

  // Kept open a byte at a time, a request that never ends is hung up on when the handshake
  // time is over (it was 60 seconds for slow headers, and five minutes for a slow body).
  const body = await knock(relay, "POST / HTTP/1.1\r\nHost: localhost\r\nContent-Length: 1000000\r\n\r\n", "127.0.0.2");
  const drip = setInterval(() => {
    for (const seen of [...slow, ...next, body]) if (!seen.closed) seen.socket.write("a");
  }, 200);
  t.after(() => clearInterval(drip));
  await sleep(600);
  assert.deepEqual([body.answers(), body.closed], [1, false], "the request with a long body has its answer, and is still sending");
  await sleep(3200);
  assert.equal([...slow, ...next].filter((seen) => !seen.closed).length, 0, "the slow headers were hung up on");
  assert.equal(body.closed, true, "and so was the body that never ends");
  assert.ok(await answers(players[0]), "a game connection is on neither clock");
});

// One IPv6 customer can hold 65,536 networks, so a block of them (a /48) is counted too.
// Five of them that knock too much must not shut every other home in that block out.
test("a crowded IPv6 block still lets each neighbour's first connections in", { timeout: 60000 }, async (t) => {
  const spare = net.createServer();
  const several = await new Promise((resolve) => spare.once("error", () => resolve(false)).listen(0, "127.7.0.1", () => spare.close(() => resolve(true))));
  if (!several) return t.skip("this machine has one address for itself, and the check needs several");
  const relay = await relayFor(t, { NODE_OPTIONS: `--require "${path.join(__dirname, "test-as-ipv6.js")}"`, DOOR_WINDOW_MS: "45000" });
  // 127.7.B.C is network B*256+C of one block, 127.8.B.C a network of another block.
  const playerFrom = (from) => new Promise((resolve) => {
    const ws = new WebSocket(relay.url, { localAddress: from });
    visitors.push({ ws });
    ws.on("error", () => resolve(false));
    ws.on("message", () => resolve(true));
    ws.on("open", () => ws.send(JSON.stringify({ type: "anybody_there" })));
  });
  // Opens a connection from each address at once, and answers how many the relay closed
  // unread. `shut` is how many of them it is expected to close, which it gets a while for.
  const knocks = async (from, shut = 0) => {
    const all = await Promise.all(from.map((address) => knock(relay, "", address)));
    const closed = () => all.filter((seen) => seen.closed).length;
    for (let waited = 0; waited < 3000 && closed() < shut; waited += 10) await sleep(10);
    await sleep(60);
    const count = closed();
    for (const seen of all) seen.socket.destroy();
    await sleep(20);
    return count;
  };
  const times = (count, address) => Array(count).fill(address);

  // Four networks of one customer use their own allowance up, and with it the block's (4 x 80).
  for (let network = 1; network <= 4; network++) {
    for (let batch = 0; batch < 4; batch++) assert.equal(await knocks(times(20, `127.7.0.${network}`)), 0, "each is inside its own 80");
  }
  assert.equal(await knocks(times(10, "127.7.0.5"), 6), 6, "the block is crowded now: a fifth gets four connections in, like anybody there");
  const neighbour = [];
  for (let i = 0; i < 5; i++) neighbour.push(await playerFrom("127.7.1.1"));
  assert.deepEqual(neighbour, [true, true, true, true, false], "a neighbour in the block gets its first four connections in");
  assert.equal(await playerFrom("127.8.0.1"), true, "and another block never noticed");

  // Somebody with 256 networks (a /56) who stays inside those four on each can't reach
  // the block's last line. And a knock counts for the block once it is let in, not before.
  for (let network = 0; network < 256; network += 16) {
    const sixteen = Array.from({ length: 16 }, (unused, i) => times(4, `127.7.2.${network + i}`)).flat();
    assert.equal(await knocks(sixteen), 0, "four from each of them get in");
  }
  for (let batch = 0; batch < 15; batch++) assert.equal(await knocks(times(100, "127.7.0.5"), 100), 100, "a network that is shut out stays out");
  assert.equal(await playerFrom("127.7.1.2"), true, "after all that knocking, another neighbour still gets in");
});

test("the kit's spare ports are really spare, and a relay that loses its port starts on another", async (t) => {
  // A port that is taken is never handed out, and none comes from the range the system
  // gives to outgoing connections (the tests' own clients among them).
  const first = await freePort();
  const holder = net.createServer();
  await new Promise((resolve) => holder.listen(first + 1, "127.0.0.1", resolve));
  t.after(() => holder.close());
  const next = await freePort();
  assert.notEqual(next, first + 1, "the port somebody is listening on is skipped");
  assert.ok(first >= 20000 && next < 32000, `both are below the system's own range (${first}, ${next})`);

  // The port is taken between the look and the start: the relay can't open it, and the
  // kit starts another on the next port it is given.
  const handed = [first + 1];
  const relay = await kit.startRelay({}, async () => handed.shift() ?? freePort());
  started.push(relay);
  assert.deepEqual(handed, [], "the taken port was tried first");
  assert.notEqual(relay.port, first + 1);
  const asker = await client(relay, anAddress());
  assert.ok(await answers(asker), "and the relay it started answers");
});

test("a setting that makes no sense stops the start with a plain line", () => {
  const entry = path.join(__dirname, "index.js");
  const bad = [
    { MAX_ROOMS: "-5" }, { MAX_ROOMS: "abc" }, { MAX_ROOMS: "Infinity" }, { MAX_ROOMS: "2.5" }, { MAX_ROOMS: "0" },
    { MAX_CONNECTIONS: "-1" }, { MAX_CONNECTIONS: "1e99" }, { PORT: "99999" }, { PORT: "abc" }, { PORT: "0" },
  ];
  for (const setting of bad) {
    const [name] = Object.keys(setting);
    const run = spawnSync(process.execPath, [entry], {
      env: { ...process.env, PORT: "39999", HOST: "127.0.0.1", ...setting }, encoding: "utf8", timeout: 5000,
    });
    assert.equal(run.status, 1, `${name}=${setting[name]} must not start: ${run.stdout}${run.stderr}`);
    assert.match(run.stderr, new RegExp(`Can't start: ${name} must be a whole number from 1 to \\d+\\. It is set to "${setting[name]}"\\.`));
    assert.doesNotMatch(run.stdout + run.stderr, /still serving|relay server running|    at /, "no stack, and no claim to be serving");
  }
});

test("a setting left empty keeps its usual number", async (t) => {
  // docker-compose.yml hands the relay MAX_ROOMS= (empty) when .env doesn't set it.
  const relay = await relayFor(t, { MAX_ROOMS: "", MAX_CONNECTIONS: " " });
  const hosts = [];
  for (let i = 1; i <= 51; i++) {
    const host = await client(relay, `198.18.0.${i}`);
    host.send({ type: "create_room", name: "Host" });
    hosts.push(host);
  }
  assert.match((await hosts[50].wait("error")).message, /^Server is full/, "the 51st room doesn't fit");
  assert.equal(hosts.filter((host) => host.count("room_created") === 1).length, 50, "fifty did");
});

test("what comes behind create_room or join_room in one network write is not lost", async (t) => {
  const relay = await relayFor(t, {});
  const maker = await bare(relay, anAddress(), [{ type: "create_room", name: "Burst" }, { type: "start_game" }, { type: "room_info" }]);
  await sleep(200);
  const made = ["room_created", "game_started", "room_info"];
  assert.deepEqual(orderOf(maker, made), made, "all three were answered, in the order they were sent");

  const { host, code } = await room(relay, 0, anAddress());
  const guest = await bare(relay, anAddress(), [{ type: "join_room", code, name: "Guest" }, { type: "game_data", data: { t: "state" } }, { type: "leave_room" }]);
  await sleep(200);
  assert.deepEqual(host.inbox.slice(1).map((msg) => msg.type), ["player_joined", "game_data", "player_left"]);
  assert.ok(guest.text.includes("room_joined"));
});

test("wrong codes are counted across a whole IPv6 /48, and a lot of them get a line in the log", async (t) => {
  assert.equal(guard.widerNetwork(guard.networkOf("2001:db8:9:77::5")), "2001:db8:9::/48");
  assert.equal(guard.widerNetwork(guard.networkOf("2001:db8:9:78:1:2:3:4")), "2001:db8:9::/48", "the /64 next door is in the same /48");
  assert.equal(guard.widerNetwork(guard.networkOf("203.0.113.9")), null, "an IPv4 address has no wider network");

  const relay = await relayFor(t, {});
  const { code } = await room(relay, 0, anAddress());
  const guess = async (address, tried = "QQQQQQ") => {
    const guesser = await client(relay, address);
    guesser.send({ type: "join_room", code: tried, name: "Guess" });
    const answer = await guesser.wait("error");
    guesser.ws.close();
    return answer && answer.message;
  };
  // Thirty wrong codes, each from another /64 of one /48. No single network is near its ten.
  for (let i = 1; i <= 30; i++) assert.match(await guess(`2001:db8:9:${i.toString(16)}::1`), JOIN_REFUSED, `guess ${i}`);
  assert.match(await guess("2001:db8:9:1f::1"), /^Too many join attempts/, "the 31st, from a fresh /64 of that /48");
  assert.match(await guess("2001:db8:9:20::1", code), /^Too many join attempts/, "a right code doesn't get through either");
  assert.match(await guess("2001:db8:a:1::1"), JOIN_REFUSED, "the /48 next door is not slowed down");
  const friend = await client(relay, "2001:db8:a:2::1");
  friend.send({ type: "join_room", code, name: "Friend" });
  assert.ok(await friend.wait("room_joined"), "and a right code from there works");

  // A slow sweep from many addresses: nobody is over a limit, and the log still says so.
  assert.doesNotMatch(relay.log(), /wrong room codes/);
  for (let i = 1; i <= 27; i++) {
    const guesser = await client(relay, `198.51.100.${i}`);
    for (let n = 0; n < 10; n++) guesser.send({ type: "join_room", code: "QQQQQQ", name: "Guess" });
    await guesser.wait("error");
    guesser.ws.close();
  }
  await sleep(100);
  assert.match(relay.log(), /WARNING: 30\d wrong room codes in the last minute\. Somebody may be guessing codes\./);
});

test("a trusted range that reaches past private addresses gets a warning at the start", async (t) => {
  assert.deepEqual(guard.parseProxies("10.0.0.0/8, 172.16.0.0/12, 192.168.1.0/24, 127.0.0.0/8, 100.64.0.0/10, 203.0.113.7").open, [],
    "private ranges and single addresses are fine");
  assert.deepEqual(guard.parseProxies("0.0.0.0/0, 172.0.0.0/8, 203.0.113.0/24, 10.0.0.0/7").open,
    ["0.0.0.0/0", "172.0.0.0/8", "203.0.113.0/24", "10.0.0.0/7"]);
  const open = await relayFor(t, { TRUSTED_PROXIES: "0.0.0.0/0" });
  assert.match(open.log(), /WARNING: the trusted proxies include 0\.0\.0\.0\/0, which reaches past private addresses/);
  const usual = await relayFor(t, { TRUSTED_PROXIES: "172.16.0.0/12" });
  assert.doesNotMatch(usual.log(), /WARNING/);
});

// --- Names in a room ---

test("stacked accent marks and half an emoji can't make a mess of a name", async (t) => {
  // A letter keeps two marks at most. Ordinary accents stay, and so do Hindi and Thai.
  const names = [
    [`Z${"\u0301\u0302\u0303".repeat(5)}oe`, "Z\u0301\u0302oe"],
    ["caf\u00e9 cafe\u0301 ne\u0303\u0301o", "caf\u00e9 cafe\u0301 ne\u0303\u0301o"],
    ["\u092a\u0939\u093e\u0921\u093c\u094b\u0902 \u0e19\u0e49\u0e33", "\u092a\u0939\u093e\u0921\u093c\u094b\u0902 \u0e19\u0e49\u0e33"],
    ["half \ud83d an \ude00 \ufffd", "half  an"],
    [`${"a".repeat(19)}😀`, `${"a".repeat(19)}😀`], // 20 characters, the last one whole
    ["🎯".repeat(25), "🎯".repeat(20)],
  ];
  const relay = await relayFor(t, {});
  const { code } = await room(relay, 0, anAddress());
  for (const [typed, shown] of names) {
    const guest = await client(relay, anAddress());
    guest.send({ type: "join_room", code, name: typed });
    const joined = await guest.wait("room_joined");
    const given = joined.players.find((p) => p.id === joined.playerId).name;
    assert.equal(given, shown);
    // (Half an emoji is a lone surrogate. isWellFormed() would say the same, but Node 18 has none.)
    assert.doesNotMatch(given, /\p{Cs}/u, "no half of an emoji is left for a game to choke on");
  }
});

test("nobody in a room shares a name, and nobody is called You", async (t) => {
  const relay = await relayFor(t, {});
  const host = await client(relay, anAddress());
  host.send({ type: "create_room", name: "you" });
  const made = await host.wait("room_created");
  assert.equal(made.players[0].name, "Player 1", "the word every game calls its own player is nobody's name");
  const names = ["Sam", "Sam", " s A m ", "YOU", "Y o u", "Sam 2", "W".repeat(20), "W".repeat(20)];
  const given = [];
  for (const name of names) {
    const guest = await client(relay, anAddress());
    guest.send({ type: "join_room", code: made.code, name });
    const joined = await guest.wait("room_joined");
    given.push(joined.players.find((p) => p.id === joined.playerId).name);
  }
  assert.deepEqual(given, ["Sam", "Sam 2", "s A m 3", "Player 5", "Player 6", "Sam 2 2", "W".repeat(20), `${"W".repeat(17)} 2`]);
  assert.ok(given.every((name) => name.length <= 20), "a number never makes a name longer than a name may be");
  assert.deepEqual(host.inbox.filter((msg) => msg.type === "player_joined").map((msg) => msg.name), given,
    "and it is the name everybody else is told");
});

test("the load script runs clean against this relay", { timeout: 60000 }, () => {
  const run = spawnSync(process.execPath, [path.join(__dirname, "bench.js"), "rooms=3", "people=4", "bots=6", "seconds=1"],
    { encoding: "utf8", timeout: 50000 });
  assert.equal(run.status, 0, run.stdout + run.stderr);
  assert.match(run.stdout, /PASS: nothing was dropped/);
});
