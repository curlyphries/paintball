// Shared by the relay's tests: starts a real relay on a spare local port, opens clients
// that remember what they were sent, and counts the checks. Nothing here is shipped.
const { spawn } = require("child_process");
const net = require("net");
const path = require("path");
const WebSocket = require("ws");

// The relay under test.
const ENTRY = path.join(__dirname, "index.js");
const relays = [];
const open = [];
let failures = 0;

function check(ok, what) {
  console.log(`${ok ? "ok  " : "FAIL"} ${what}`);
  if (!ok) failures++;
  return ok;
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

// A port on this machine that nothing is listening on. It used to ask the system for one
// (listen on port 0), and the system hands its spare ports out from 32768 up: to the next
// program that asks, and to every outgoing connection, the tests' own clients included. So
// a port found here was now and then gone again before the server under test opened it
// ("EADDRINUSE"). These come from below that range instead, each test process starting at
// a place of its own, and each one is tried before it is handed over.
const PORTS = { from: 20000, to: 32000 };
let nextPort = PORTS.from + ((process.pid * 7919) % (PORTS.to - PORTS.from));
function freePort(tries = 500) {
  return new Promise((resolve, reject) => {
    const port = nextPort;
    nextPort = port + 1 < PORTS.to ? port + 1 : PORTS.from;
    const probe = net.createServer();
    probe.once("error", (error) => (error.code === "EADDRINUSE" && tries > 1 ? resolve(freePort(tries - 1)) : reject(error)));
    probe.listen(port, "127.0.0.1", () => probe.close(() => resolve(port)));
  });
}

// Starts a relay with extra environment settings. Returns { url, port, log(), alive(), stop() }.
// If something else took the port between the look and the start, it starts again on
// another one, three times at most. `pick` is where the port comes from (a test of this
// very thing hands in its own).
async function startRelay(env = {}, pick = freePort, tries = 3) {
  const port = await pick();
  const relay = { url: `ws://127.0.0.1:${port}`, port, text: "", exited: false };
  relay.child = spawn(process.execPath, [ENTRY], {
    env: { ...process.env, PORT: String(port), HOST: "127.0.0.1", ...env },
    stdio: ["ignore", "pipe", "pipe"],
  });
  relay.child.stdout.on("data", (chunk) => { relay.text += chunk; });
  relay.child.stderr.on("data", (chunk) => { relay.text += chunk; });
  relay.child.on("exit", () => { relay.exited = true; });
  relay.log = () => relay.text;
  relay.alive = () => !relay.exited;
  relay.stop = () => { if (!relay.exited) relay.child.kill("SIGTERM"); };
  relays.push(relay);
  for (let i = 0; i < 50; i++) {
    if (relay.text.includes("relay server running")) return relay;
    if (relay.exited && tries > 1 && !("PORT" in env) && relay.text.includes("EADDRINUSE")) {
      relays.splice(relays.indexOf(relay), 1);
      return startRelay(env, pick, tries - 1);
    }
    await sleep(100);
  }
  throw new Error("relay did not start:\n" + relay.text);
}

// A client that remembers everything it was sent. `address` is what a reverse proxy
// would put in the x-real-ip header (addresses from the ranges kept for documentation).
function client(relay, address) {
  return new Promise((resolve, reject) => {
    const headers = address ? { "x-real-ip": address } : {};
    const ws = new WebSocket(relay.url, { headers });
    const inbox = [];
    const state = { closed: false, closeCode: 0 };
    ws.on("message", (data) => inbox.push(JSON.parse(data)));
    ws.on("close", (code) => { state.closed = true; state.closeCode = code; });
    ws.on("error", (error) => { if (!state.opened) reject(error); });
    ws.on("open", () => {
      state.opened = true;
      open.push(ws);
      resolve({
        ws,
        inbox,
        state,
        send: (msg) => ws.send(JSON.stringify(msg)),
        raw: (text) => ws.send(text),
        // The first message of a type that arrived after `from` messages, or null on timeout.
        wait: async (type, from = 0, ms = 1500) => {
          const deadline = Date.now() + ms;
          while (Date.now() < deadline) {
            const found = inbox.slice(from).find((m) => m.type === type);
            if (found) return found;
            await sleep(10);
          }
          return null;
        },
        count: (type) => inbox.filter((m) => m.type === type).length,
      });
    });
  });
}

async function room(relay, guests, address) {
  const host = await client(relay, address);
  host.send({ type: "create_room", name: "Host" });
  const created = await host.wait("room_created");
  if (!created) throw new Error("no room was made: " + JSON.stringify(host.inbox));
  const others = [];
  for (let i = 0; i < guests; i++) {
    const guest = await client(relay, address);
    guest.send({ type: "join_room", code: created.code, name: `Guest${i + 1}` });
    guest.joined = await guest.wait("room_joined");
    others.push(guest);
  }
  return { host, code: created.code, others };
}

// Keeps these clients open when a test ends (for a room that has to outlive several tests).
function keepOpen(...clients) {
  for (const kept of clients) {
    const index = open.indexOf(kept.ws);
    if (index >= 0) open.splice(index, 1);
  }
}

function closeAll() {
  for (const ws of open.splice(0)) ws.terminate();
}

// Runs each test with its own made-up address, so one test's per-address limits don't
// trip the next. Each test gets (relay, address).
async function runTests(relay, tests, firstAddress = 1) {
  let index = firstAddress;
  for (const test of tests) {
    console.log(`-- ${test.name}`);
    try {
      await test(relay, `203.0.113.${index++}`);
    } catch (error) {
      check(false, `${test.name} threw: ${error.message}`);
    }
    closeAll();
    await sleep(100);
  }
}

function finish(label) {
  closeAll();
  for (const relay of relays) relay.stop();
  console.log(failures === 0 ? `[${label}] PASS` : `[${label}] FAILED (${failures})`);
  process.exit(failures === 0 ? 0 : 1);
}

module.exports = { check, sleep, startRelay, client, room, keepOpen, closeAll, runTests, finish, freePort };
