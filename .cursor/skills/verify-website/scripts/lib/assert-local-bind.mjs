#!/usr/bin/env node
// Read-only check: every LISTEN socket on PORT must be loopback.
// Prints one JSON object. Exit 1 if the port is closed or bound to any other address.
import { readFileSync } from 'node:fs';

const port = Number(process.argv[2]);
if (!Number.isInteger(port) || port <= 0 || port > 65535) {
  console.error('usage: assert-local-bind.mjs PORT');
  process.exit(2);
}

function scan(path) {
  let text;
  try {
    text = readFileSync(path, 'utf8');
  } catch {
    return [];
  }
  const rows = [];
  for (const line of text.split('\n').slice(1)) {
    const parts = line.trim().split(/\s+/);
    if (parts.length < 4 || parts[3] !== '0A') continue;
    const [addr, portHex] = parts[1].split(':');
    if (parseInt(portHex, 16) !== port) continue;
    rows.push(addr.toUpperCase());
  }
  return rows;
}

const v4 = scan('/proc/net/tcp');
const v6 = scan('/proc/net/tcp6');
const loopV4 = new Set(['0100007F']);
const loopV6 = new Set([
  '00000000000000000000000001000000',
  '0000000000000000FFFF00000100007F'
]);

const unexpected = [
  ...v4.filter((addr) => !loopV4.has(addr)),
  ...v6.filter((addr) => !loopV6.has(addr))
];
const loopBind = v4.some((addr) => loopV4.has(addr)) || v6.some((addr) => loopV6.has(addr));
const report = { port, v4, v6, loopBind, unexpected };

if (!loopBind || unexpected.length) {
  console.error(JSON.stringify(report));
  process.exit(1);
}
console.log(JSON.stringify(report));
