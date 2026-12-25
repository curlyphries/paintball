// The load script. It starts a real relay on a spare local port, fills it with rooms and
// sends what a match sends, in the game's own message shapes: every player 10 `state` and
// 4 `shoot` a second without a break (far more shooting than real play), and each game
// host 10 `bots` (when the room has bots) and a `score` every 2 seconds.
// It then says how many deliveries a second the relay made (one message handed to one
// connection), how much of one CPU core that took, its memory, and whether anything was
// dropped. Run it before and after any change to the relay and compare.
//
// Run:  node server/bench.js                 three loads: 50 rooms with bots, 50 full rooms, 250 rooms
//       node server/bench.js load=2 runs=3   one of them, three times over (the middle run is shown)
//       node server/bench.js rooms=20 people=6 bots=4 seconds=30
//       node server/bench.js pin=2           keep the relay on CPU 2 (Linux, needs taskset)
// Exits 0 when nothing was dropped. The relays it starts are always stopped again.
const { spawn } = require("child_process");
const net = require("net");
const path = require("path");

const LOADS = [
  { rooms: 50, people: 4, bots: 6 },
  { rooms: 50, people: 10, bots: 0 },
  { rooms: 250, people: 4, bots: 6 },
];
const SLOT_MS = 10; // the schedule's step. A player's 10 a second is one send every 10 steps
const WARM_UP_SECONDS = 2; // sent before the measuring starts, so the relay is up to speed
const MARKERS = ["rifle", "smg", "sniper", "shotgun"];
const running = [];
let nextPort = 20000 + ((process.pid * 7919) % 12000); // where freePort looks next

if (process.env.BENCH_PROBE) {
  // This file is also loaded into the relay's own process (node -r), where it does one
  // thing: answer "how much have you used so far?". The relay itself is not touched.
  process.on("message", () => {
    const cpu = process.cpuUsage();
    process.send({ cpuMs: (cpu.user + cpu.system) / 1000, rss: process.memoryUsage().rss });
  });
} else {
  process.on("exit", stopAll);
  main().then((ok) => process.exit(ok ? 0 : 1), (error) => {
    console.error(error);
    process.exit(1);
  });
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

function stopAll() {
  for (const relay of running.splice(0)) relay.child.kill("SIGKILL");
}

function readArgs() {
  const args = { seconds: 10, runs: 1 };
  for (const word of process.argv.slice(2)) {
    const [key, value] = word.split("=");
    if (!/^(load|rooms|people|bots|seconds|runs|pin)$/.test(key) || !/^\d+$/.test(value || "")) {
      throw new Error(`Don't know "${word}". See the top of server/bench.js.`);
    }
    args[key] = Number(value);
  }
  return args;
}

// A port nothing is listening on, from below the range the system hands out by itself
// (see freePort in test-kit.js for why), tried before it is used.
function freePort(tries = 500) {
  return new Promise((resolve, reject) => {
    const port = nextPort;
    nextPort = port + 1 < 32000 ? port + 1 : 20000;
    const probe = net.createServer();
    probe.once("error", (error) => (error.code === "EADDRINUSE" && tries > 1 ? resolve(freePort(tries - 1)) : reject(error)));
    probe.listen(port, "127.0.0.1", () => probe.close(() => resolve(port)));
  });
}

// Starts the relay with this file loaded beside it as the probe.
async function startRelay(load, pin) {
  const entry = path.join(__dirname, "index.js");
  const port = await freePort();
  const node = [process.execPath, "-r", __filename, entry];
  const command = pin === undefined ? node : ["taskset", "-c", String(pin), ...node];
  const relay = { url: `ws://127.0.0.1:${port}`, log: "", exited: false };
  relay.child = spawn(command[0], command.slice(1), {
    env: {
      ...process.env,
      BENCH_PROBE: "1",
      PORT: String(port),
      HOST: "127.0.0.1",
      MAX_ROOMS: String(load.rooms + 10),
      MAX_CONNECTIONS: String(load.rooms * load.people + 100),
    },
    stdio: ["ignore", "pipe", "pipe", "ipc"],
  });
  running.push(relay);
  relay.child.stdout.on("data", (chunk) => { relay.log += chunk; });
  relay.child.stderr.on("data", (chunk) => { relay.log += chunk; });
  relay.child.on("exit", () => { relay.exited = true; });
  relay.usage = () => new Promise((resolve) => {
    relay.child.once("message", resolve);
    relay.child.send("usage");
  });
  relay.stop = () => {
    running.splice(running.indexOf(relay), 1);
    if (!relay.exited) relay.child.kill("SIGTERM");
  };
  for (let i = 0; i < 50; i++) {
    if (relay.log.includes("relay server running")) return relay;
    await sleep(100);
  }
  throw new Error("the relay did not start:\n" + relay.log);
}

// One connection. `address` is what a reverse proxy would put in the x-real-ip header:
// every room gets one of its own, the way every household has, so the relay's
// per-address limits are met as they are in real use.
function connect(relay, address, totals) {
  const WebSocket = require("ws"); // asked for here, so the probe in the relay's process loads nothing extra
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(relay.url, { headers: { "x-real-ip": address } });
    const client = { ws, waiting: null };
    ws.on("error", reject);
    ws.on("close", () => { totals.closed++; });
    ws.on("message", (data) => {
      // While a room is being set up, the answers are read. After that they are only
      // counted, so this script stays out of the way of what it measures.
      if (client.waiting) {
        const msg = JSON.parse(data);
        if (msg.type === "error") client.waiting.reject(new Error(`the relay said: ${msg.message}`));
        if (msg.type === client.waiting.type) {
          client.waiting.resolve(msg);
          client.waiting = null;
        }
        return;
      }
      totals.received++;
      totals.bytes += data.length + (data.length < 126 ? 2 : 4); // the message and its frame header
    });
    client.ask = (msg, answerType) => new Promise((answer, refuse) => {
      client.waiting = { type: answerType, resolve: answer, reject: refuse };
      ws.send(JSON.stringify(msg));
    });
    ws.on("open", () => resolve(client));
  });
}

async function openRoom(relay, load, index, totals) {
  const address = `10.${1 + (index >> 16)}.${(index >> 8) & 255}.${index & 255}`;
  const members = [];
  for (let seat = 1; seat <= load.people; seat++) members.push(await connect(relay, address, totals));
  const created = await members[0].ask({ type: "create_room", name: "Host" }, "room_created");
  for (let seat = 2; seat <= load.people; seat++) {
    await members[seat - 1].ask({ type: "join_room", code: created.code, name: `Guest${seat}` }, "room_joined");
  }
  members[0].ws.send(JSON.stringify({ type: "start_game" }));
  members.forEach((member, at) => {
    member.id = at + 1;
    member.isHost = at === 0;
    member.x = at * 3;
  });
  return members;
}

const round = (value, step) => Math.round(value / step) * step;
const point = (x, y, z) => [round(x, 0.01), round(y, 0.01), round(z, 0.01)];
const wrap = (data) => JSON.stringify({ type: "game_data", data });

// The game's messages, with numbers that move so no two are the same text.
function stateMessage(member, k) {
  const turn = (k % 628) / 100 - 3.14;
  return wrap({
    t: "state", id: member.id, p: point(member.x + Math.sin(k / 50) * 20, 0.9, Math.cos(k / 70) * 20),
    y: round(turn, 0.001), h: round(Math.sin(k / 30) * 0.6, 0.001), f: k % 4, w: MARKERS[member.id % 4],
  });
}

function shootMessage(member, k) {
  return wrap({
    t: "shoot", id: member.id, w: MARKERS[member.id % 4],
    o: point(member.x + Math.sin(k / 50) * 20, 1.5, Math.cos(k / 70) * 20),
    d: point(Math.sin(k / 9), 0.02, Math.cos(k / 9)),
  });
}

function botsMessage(load, k) {
  const rows = [];
  for (let bot = 0; bot < load.bots; bot++) {
    rows.push([100 + bot, ...point(Math.sin(k / 40 + bot) * 25, 0.9, Math.cos(k / 60 + bot) * 25),
      round(Math.sin(k / 20 + bot) * 3, 0.001), round(Math.cos(k / 33) * 0.4, 0.001), k % 2]);
  }
  const message = { t: "bots", b: rows };
  // Every other one carries a bot's shot, as a busy match does.
  if (k % 20 < 10) message.s = [[100, "rifle", ...point(k % 30, 1.5, 4), point(Math.sin(k), 0.01, Math.cos(k))]];
  return wrap(message);
}

function scoreMessage(load, k) {
  const personal = {};
  for (let id = 1; id <= load.people; id++) personal[id] = k % 9;
  return wrap({
    t: "score", s: { teams: { 0: k % 40, 1: (k + 7) % 40 }, personal },
    c: round(600 - k / 100, 0.01), ph: 2, n: 1, rr: -1, mr: -1, q: Math.floor(k / 200), tc: k % 50, br: [],
  });
}

// Sends `seconds` of traffic on a fixed schedule: the same messages in the same order
// every time, so two runs ask the relay for exactly the same work.
// Returns how late the schedule ran at its worst.
function play(rooms, load, seconds, totals) {
  const slots = seconds * (1000 / SLOT_MS);
  const members = rooms.flat();
  const startedAt = Date.now();
  let k = 0;
  let pushedBack = 0;
  let worstLateMs = 0;
  const send = (member, text) => {
    member.ws.send(text);
    totals.sent++;
  };
  const slot = (at) => {
    members.forEach((member, index) => {
      if (index % 10 === at % 10) send(member, stateMessage(member, at));
      if (index % 25 === at % 25) send(member, shootMessage(member, at));
      if (!member.isHost) return;
      if (load.bots > 0 && (index + 5) % 10 === at % 10) send(member, botsMessage(load, at));
      if ((index + 7) % 200 === at % 200) send(member, scoreMessage(load, at));
    });
  };
  return new Promise((resolve) => {
    const pump = () => {
      let due = Math.floor((Date.now() - startedAt - pushedBack) / SLOT_MS);
      worstLateMs = Math.max(worstLateMs, (due - k) * SLOT_MS);
      // This script fell behind (a busy machine). Catching up all at once would be a
      // burst no game sends, so the rest of the schedule moves back instead.
      if (due - k > 50) {
        pushedBack += (due - k - 50) * SLOT_MS;
        due = k + 50;
      }
      while (k <= due && k < slots) slot(k++);
      if (k < slots) setTimeout(pump, 2);
      else resolve(worstLateMs);
    };
    pump();
  });
}

// Waits until everything that was sent has come out the other side, or 5 seconds.
async function drained(totals, fanOut) {
  for (let i = 0; i < 250 && totals.received < totals.sent * fanOut; i++) await sleep(20);
}

async function runLoad(load, seconds, pin) {
  const relay = await startRelay(load, pin);
  const totals = { sent: 0, received: 0, bytes: 0, closed: 0 };
  const fanOut = load.people - 1; // each message goes to everybody else in the room
  try {
    const rooms = [];
    for (let first = 0; first < load.rooms; first += 10) {
      const batch = [];
      for (let index = first; index < Math.min(first + 10, load.rooms); index++) {
        batch.push(openRoom(relay, load, index, totals));
      }
      rooms.push(...await Promise.all(batch));
    }
    await sleep(300); // lets the last game_started notices arrive before the counting starts
    Object.assign(totals, { sent: 0, received: 0, bytes: 0 });
    await play(rooms, load, WARM_UP_SECONDS, totals);
    await drained(totals, fanOut);
    Object.assign(totals, { sent: 0, received: 0, bytes: 0 });

    const before = await relay.usage();
    const startedAt = Date.now();
    const lateMs = await play(rooms, load, seconds, totals);
    await drained(totals, fanOut);
    const tookSeconds = (Date.now() - startedAt) / 1000;
    const after = await relay.usage();

    const expected = totals.sent * fanOut;
    const refused = (relay.log.match(/Rate limit|stopped reading/g) || []).length;
    for (const member of rooms.flat()) member.ws.terminate();
    return {
      ...load,
      connections: load.rooms * load.people,
      deliveries: Math.round(totals.received / tookSeconds),
      cpu: (after.cpuMs - before.cpuMs) / (tookSeconds * 10), // percent of one core
      cpuPerMillion: ((after.cpuMs - before.cpuMs) / 1000) / (totals.received / 1e6),
      memoryMb: after.rss / (1024 * 1024),
      mbit: (totals.bytes * 8) / tookSeconds / 1e6,
      dropped: expected - totals.received,
      refused,
      closed: totals.closed,
      lateMs,
    };
  } finally {
    relay.stop();
  }
}

function row(cells) {
  return `| ${cells.join(" | ")} |`;
}

async function main() {
  const args = readArgs();
  let loads = LOADS;
  if (args.rooms || args.people) {
    loads = [{ rooms: args.rooms || 50, people: args.people || 4, bots: args.bots === undefined ? 6 : args.bots }];
  } else if (args.load) {
    loads = LOADS.slice(args.load - 1, args.load);
  }
  if (loads.length === 0 || loads.some((load) => load.people < 2 || load.people > 10)) {
    throw new Error("load= is 1, 2 or 3, and a room holds 2 to 10 people.");
  }

  console.log(`[bench] ${args.seconds} s a run after ${WARM_UP_SECONDS} s of warm-up, ${args.runs} run(s) a load,` +
    ` node ${process.version}`);
  console.log(row(["Rooms", "Each room", "Connections", "Deliveries a second", "Relay CPU (one core)",
    "CPU s per million deliveries", "Memory", "Out of the server", "Dropped"]));
  console.log(row(Array(9).fill("---")));
  let clean = true;
  for (const load of loads) {
    const results = [];
    for (let run = 0; run < args.runs; run++) results.push(await runLoad(load, args.seconds, args.pin));
    // Of several runs, the one in the middle by CPU is shown. Every run still has to be clean.
    const shown = [...results].sort((a, b) => a.cpu - b.cpu)[Math.floor(results.length / 2)];
    const bad = results.filter((r) => r.dropped !== 0 || r.refused !== 0 || r.closed !== 0);
    clean = clean && bad.length === 0;
    console.log(row([
      shown.rooms,
      `${shown.people} people${shown.bots ? `, ${shown.bots} bots` : ""}`,
      shown.connections,
      shown.deliveries.toLocaleString("en-US"),
      `${shown.cpu.toFixed(1)}%`,
      shown.cpuPerMillion.toFixed(2),
      `${Math.round(shown.memoryMb)} MB`,
      `${shown.mbit.toFixed(1)} Mbit/s`,
      bad.length === 0 ? "nothing" : `${bad[0].dropped} messages, ${bad[0].refused} log lines, ${bad[0].closed} connections`,
    ]));
    if (results.length > 1) {
      console.log(`[bench]   every run's CPU: ${results.map((r) => `${r.cpu.toFixed(1)}%`).join(", ")}`);
    }
    const late = Math.max(...results.map((r) => r.lateMs));
    if (late > 100) {
      console.log(`[bench]   this script ran up to ${late} ms late: the machine is busy, so read these numbers with care`);
    }
  }
  console.log(clean ? "[bench] PASS: nothing was dropped" : "[bench] FAILED: something was dropped (see the last column)");
  return clean;
}
