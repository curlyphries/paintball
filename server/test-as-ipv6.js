// Loaded into a relay under test (NODE_OPTIONS=--require), never shipped. It makes a visitor
// from 127.A.B.C (A not 0) look like the IPv6 address 2001:db8:A:(B*256+C)::1, so this
// machine's own addresses can stand in for homes that share an IPv6 /48 (the same A) and
// for homes that don't. 2001:db8:: is the range kept for documentation.
const net = require("net");

const real = net.Socket.prototype._getpeername;
net.Socket.prototype._getpeername = function () {
  const peer = real.call(this);
  const parts = /^127\.(\d+)\.(\d+)\.(\d+)$/.exec((peer && peer.address) || "");
  if (!parts || parts[1] === "0") return peer;
  const [block, network] = [Number(parts[1]), Number(parts[2]) * 256 + Number(parts[3])];
  return { ...peer, family: "IPv6", address: `2001:db8:${block.toString(16)}:${network.toString(16)}::1` };
};
