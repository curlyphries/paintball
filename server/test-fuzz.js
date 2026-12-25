// Throws rubbish at a real relay: wrong types in every field, frames that are too big or
// not frames at all, deep nesting, a reader that stops reading, a forged address header.
// After each one the relay must still be running and an unrelated room must still work.
// Run: npm test   (from server/)   or   node server/test-fuzz.js
const net = require("net");
const { check, sleep, startRelay, client, room, keepOpen, runTests, finish } = require("./test-kit");
const guard = require("./index");

let witness = null;
let pings = 0;

// The unrelated room. True if a message still gets from its host to its guest.
async function roomStillWorks(relay) {
  if (!relay.alive()) return false;
  const before = witness.others[0].inbox.length;
  witness.host.send({ type: "game_data", data: { ping: ++pings } });
  const got = await witness.others[0].wait("game_data", before, 1000);
  return got !== null && got.data.ping === pings;
}

function nested(depth, open, close) {
  return open.repeat(depth) + close.repeat(depth);
}

async function testWrongShapes(relay, address) {
  const junk = [
    "null", "7", "true", "\"create_room\"", "[]", "[1,2,3]", "{}", "{\"type\":5}",
    "{\"type\":{}}", "{\"type\":null}", "{\"type\":[\"create_room\"]}", "not json at all", "{",
    "", "{\"type\":\"no_such_type\"}", `{"type":"${"x".repeat(5000)}"}`,
  ];
  const wrong = [7, null, true, {}, { toString: 1 }, [], ["a"], 1.5e300];
  for (const value of wrong) {
    junk.push(JSON.stringify({ type: "create_room", name: value }));
    junk.push(JSON.stringify({ type: "join_room", code: value, name: "x" }));
    junk.push(JSON.stringify({ type: "join_room", code: "ABCDEF", name: value }));
    junk.push(JSON.stringify({ type: "game_data", data: value }));
  }
  junk.push(JSON.stringify({ type: "join_room" }));
  junk.push(JSON.stringify({ type: "game_data" }));
  // Once from a visitor in no room at all, once from inside a room.
  const outsider = await client(relay, address);
  const inside = await room(relay, 1, address);
  for (const text of junk) {
    outsider.raw(text);
    inside.others[0].raw(text);
  }
  await sleep(300);
  check(relay.alive(), `the relay survives ${junk.length * 2} messages of the wrong shape`);
  check(await roomStillWorks(relay), "and another room carries on");
  const passed = inside.host.inbox.filter((m) => m.type === "game_data");
  check(passed.length === 2 && passed.every((m) => guard.isPlainObject(m.data) && m.from === 2),
    `only game_data that carries a table is passed on (${passed.length} of them were)`);
}

async function testDeepNesting(relay, address) {
  const inside = await room(relay, 1, address);
  const deepList = `{"type":"game_data","data":{"a":${nested(30000, "[", "]")}}}`;
  const deepTable = `{"type":"game_data","data":${nested(8000, "{\"a\":", "}").replace(/:\}/, ":1}")}}`;
  const deepTop = nested(30000, "[", "]");
  for (const text of [deepList, deepTable, deepTop]) {
    inside.others[0].raw(text);
    (await client(relay, address)).raw(text);
  }
  await sleep(300);
  check(relay.alive(), "the relay survives game_data nested 30,000 deep");
  check(inside.host.count("game_data") === 0, "and does not pass it on");
  check(await roomStillWorks(relay), "and another room carries on");
  // Brackets inside text are not nesting, and an honest message is still delivered.
  const before = inside.host.inbox.length;
  inside.others[0].send({ type: "game_data", data: { note: "[".repeat(200) + "\\\"{{{" } });
  check((await inside.host.wait("game_data", before)) !== null, "brackets inside text are not counted as nesting");
}

async function testOversizedFrame(relay, address) {
  const big = await client(relay, address);
  big.raw(JSON.stringify({ type: "game_data", data: { pad: "x".repeat(70 * 1024) } }));
  await sleep(300);
  check(relay.alive(), "the relay survives a 70 KB frame");
  check(big.state.closed, "the connection that sent it is closed");
  check(await roomStillWorks(relay), "and another room carries on");
}

// A frame that breaks the WebSocket rules, written straight onto a TCP connection.
async function testMalformedFrame(relay) {
  const frames = [
    Buffer.from([0xf1, 0x85, 1, 2, 3, 4, 5, 6, 7, 8, 9]), // reserved bits set
    Buffer.from([0x81, 0x05, 104, 101, 108, 108, 111]), // not masked, as a client's must be
    Buffer.from([0x83, 0x80, 0, 0, 0, 0]), // an opcode that doesn't exist
    Buffer.from([0x81, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0, 0, 0, 0]), // absurd length
    Buffer.from([0x82, 0x83, 0, 0, 0, 0, 0xff, 0xfe, 0xfd]), // binary that is not text
  ];
  for (const frame of frames) {
    await new Promise((resolve) => {
      const socket = net.connect(relay.port, "127.0.0.1", () => {
        socket.write(
          "GET / HTTP/1.1\r\nHost: localhost\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n" +
          "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n"
        );
      });
      socket.once("data", () => socket.write(frame));
      socket.on("error", () => {});
      setTimeout(() => { socket.destroy(); resolve(); }, 150);
    });
  }
  check(relay.alive(), `the relay survives ${frames.length} frames that break the WebSocket rules`);
  check(await roomStillWorks(relay), "and another room carries on");
}

// Names: no markup, no control characters, nothing that can forge a line in the log.
async function testNamesAndLogs(relay, address) {
  const forged = "Eve\n[Room FAKE99] Deleted (empty)\r\u0000\u001b[31m<b>";
  const host = await client(relay, address);
  host.send({ type: "create_room", name: forged });
  const created = await host.wait("room_created");
  const guest = await client(relay, address);
  guest.send({ type: "join_room", code: created.code, name: "Mallory\nSecretName" });
  const joined = await guest.wait("room_joined");
  const names = joined ? joined.players.map((p) => p.name) : [];
  check(names.length === 2 && names.every((n) => !/[\u0000-\u001f<>]/.test(n)), `names reach other players with no control characters or markup (${JSON.stringify(names)})`);
  guest.ws.close();
  await sleep(100);
  const log = relay.log();
  check(!log.includes("FAKE99"), "a name cannot forge a line in the relay's log");
  check(!/Eve|Mallory|SecretName|Guest1|Holder/.test(log), "the log never holds a player's name");
  check(!log.includes("203.0.113.") && !log.includes("198.51.100."), "the log never holds an address, only a short tag");
}

// A connection that stops reading must be cut, not buffered for without limit.
async function testSlowReader() {
  const relay = await startRelay({ MAX_BUFFERED_BYTES: String(256 * 1024) });
  const { host, others } = await room(relay, 2, "203.0.113.210");
  const [sleeper, listener] = others;
  sleeper.ws._socket.pause();
  const pad = "x".repeat(60 * 1024);
  let left = null;
  const started = Date.now();
  while (left === null && Date.now() - started < 20000) {
    for (let i = 0; i < 50; i++) host.send({ type: "game_data", data: { pad } });
    left = await listener.wait("player_left", 0, 1000);
  }
  check(left !== null && left.playerId === 2, `a connection that stopped reading is cut (after ${Date.now() - started} ms)`);
  check(relay.log().includes("stopped reading"), "and the log says why");
  const before = listener.inbox.length;
  await sleep(1100);
  host.send({ type: "game_data", data: { after: true } });
  const after = await listener.wait("game_data", before);
  check(after !== null, "the rest of the room carries on");
  relay.stop();
}

// The address header is only believed from a proxy the relay trusts.
async function testForgedAddress() {
  const strict = await startRelay({ TRUSTED_PROXIES: "no-loopback" });
  const sockets = [];
  for (let i = 0; i < 11; i++) sockets.push(await client(strict, `198.51.100.${i + 1}`));
  await sleep(200);
  const refused = sockets.filter((s) => s.state.closed && s.state.closeCode === 1008).length;
  check(refused === 1, `eleven connections claiming eleven addresses are counted as one address (${refused} refused)`);
  strict.stop();

  const listed = await startRelay({ TRUSTED_PROXIES: "no-loopback, 127.0.0.0/8" });
  const more = [];
  for (let i = 0; i < 11; i++) more.push(await client(listed, `198.51.100.${i + 1}`));
  await sleep(200);
  check(more.every((s) => !s.state.closed), "from a listed proxy the header is believed");
  listed.stop();

  const none = guard.parseProxies("");
  const some = guard.parseProxies("no-loopback, 192.0.2.7, 198.18.0.0/15, rubbish, 10.0.0.0/99");
  const header = { "x-real-ip": "203.0.113.9" };
  check(guard.clientAddress("::ffff:127.0.0.1", header, none) === "203.0.113.9", "by default only this machine itself is trusted");
  check(guard.clientAddress("192.0.2.50", header, none) === "192.0.2.50", "a stranger's header is ignored");
  check(guard.clientAddress("127.0.0.1", header, some) === "127.0.0.1", "no-loopback stops this machine being trusted");
  check(guard.clientAddress("192.0.2.7", header, some) === "203.0.113.9", "a listed address is trusted");
  check(guard.clientAddress("::ffff:198.19.4.4", header, some) === "203.0.113.9", "so is an address inside a listed range");
  check(guard.clientAddress("198.20.0.1", header, some) === "198.20.0.1", "but not one just outside it");
  check(guard.clientAddress("192.0.2.7", { "x-real-ip": "not-an-address" }, some) === "192.0.2.7", "a header that is not an address is ignored");
  check(some.ignored.length === 2, "entries that are not addresses are set aside");
}

async function main() {
  const relay = await startRelay();
  witness = await room(relay, 1, "203.0.113.250");
  keepOpen(witness.host, witness.others[0]);
  check(await roomStillWorks(relay), "the witness room works before anything is thrown");
  await runTests(relay, [testWrongShapes, testDeepNesting, testOversizedFrame, testMalformedFrame, testNamesAndLogs], 100);
  check(relay.alive(), "one relay process took all of it");
  check(!/Unexpected error|Unexpected rejection/.test(relay.log()), "and nothing reached the last-resort handlers");
  relay.stop();
  console.log("-- testSlowReader");
  await testSlowReader();
  console.log("-- testForgedAddress");
  await testForgedAddress();
}

main()
  .catch((error) => {
    console.error(error);
    check(false, `the test run broke: ${error.message}`);
  })
  .finally(() => finish("relay-fuzz"));
