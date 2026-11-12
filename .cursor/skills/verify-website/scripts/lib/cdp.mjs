// Chrome DevTools Protocol client for the local product website.
// Uses Node 22 globals (fetch, WebSocket). No extra packages.
import { writeFileSync } from 'node:fs';

function asText(data) {
  if (typeof data === 'string') return data;
  if (data && typeof data.text === 'function') return data.text();
  return String(data);
}

class Cdp {
  constructor(ws) {
    this.ws = ws;
    this.nextId = 0;
    this.pending = new Map();
    this.listeners = new Set();
    ws.addEventListener('message', (event) => {
      void this.#onMessage(event);
    });
  }

  async #onMessage(event) {
    const raw = await asText(event.data);
    const msg = JSON.parse(raw);
    if (msg.id && this.pending.has(msg.id)) {
      const { resolve, reject, timer } = this.pending.get(msg.id);
      clearTimeout(timer);
      this.pending.delete(msg.id);
      if (msg.error) reject(new Error(msg.error.message || JSON.stringify(msg.error)));
      else resolve(msg.result || {});
      return;
    }
    if (msg.method) {
      for (const listener of this.listeners) listener(msg);
    }
  }

  on(listener) {
    this.listeners.add(listener);
  }

  send(method, params = {}, timeoutMs = 20000) {
    const id = ++this.nextId;
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        this.pending.delete(id);
        reject(new Error(`timeout waiting for ${method}`));
      }, timeoutMs);
      this.pending.set(id, { resolve, reject, timer });
      this.ws.send(JSON.stringify({ id, method, params }));
    });
  }

  close() {
    this.ws.close();
  }
}

async function createTarget(debugPort, url) {
  const endpoint = `http://127.0.0.1:${debugPort}/json/new?${encodeURIComponent(url)}`;
  let response = await fetch(endpoint, { method: 'PUT' });
  if (!response.ok) response = await fetch(endpoint, { method: 'GET' });
  if (!response.ok) {
    throw new Error(`DevTools json/new failed with HTTP ${response.status}`);
  }
  return response.json();
}

export async function evaluate(client, expression) {
  const result = await client.send('Runtime.evaluate', {
    expression,
    returnByValue: true,
    awaitPromise: true
  });
  if (result.exceptionDetails) {
    const detail = result.exceptionDetails.exception?.description
      || result.exceptionDetails.text
      || 'page expression failed';
    throw new Error(detail);
  }
  return result.result?.value;
}

export async function openPage({ debugPort, url, width = 1280, height = 900 }) {
  const created = await createTarget(debugPort, 'about:blank');
  const ws = new WebSocket(created.webSocketDebuggerUrl);
  await new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('DevTools socket did not open')), 10000);
    ws.addEventListener('open', () => {
      clearTimeout(timer);
      resolve();
    }, { once: true });
    ws.addEventListener('error', () => {
      clearTimeout(timer);
      reject(new Error('DevTools socket failed'));
    }, { once: true });
  });

  const client = new Cdp(ws);
  const requests = [];
  const consoleMessages = [];
  const exceptions = [];
  client.on((msg) => {
    if (msg.method === 'Network.requestWillBeSent') {
      requests.push({
        url: msg.params.request?.url || '',
        method: msg.params.request?.method || '',
        type: msg.params.type || '',
        initiator: msg.params.initiator?.type || ''
      });
    } else if (msg.method === 'Runtime.consoleAPICalled') {
      const text = (msg.params.args || [])
        .map((arg) => arg.value ?? arg.description ?? arg.type ?? '')
        .join(' ');
      consoleMessages.push({ type: msg.params.type, text });
    } else if (msg.method === 'Runtime.exceptionThrown') {
      exceptions.push(msg.params.exceptionDetails?.exception?.description
        || msg.params.exceptionDetails?.text
        || 'uncaught exception');
    }
  });

  await client.send('Page.enable');
  await client.send('Runtime.enable');
  await client.send('Network.enable');
  await client.send('Emulation.setDeviceMetricsOverride', {
    width,
    height,
    deviceScaleFactor: 1,
    mobile: false
  });
  await client.send('Page.navigate', { url });

  return {
    client,
    targetId: created.id,
    requests,
    consoleMessages,
    exceptions,
    async close() {
      client.close();
      await fetch(`http://127.0.0.1:${debugPort}/json/close/${created.id}`).catch(() => {});
    }
  };
}

export async function waitFor(client, expression, label, timeoutMs = 20000) {
  const started = Date.now();
  let last = null;
  while (Date.now() - started < timeoutMs) {
    last = await evaluate(client, expression);
    if (last) return last;
    await new Promise((resolve) => setTimeout(resolve, 200));
  }
  throw new Error(`timed out waiting for ${label}; last=${JSON.stringify(last)}`);
}

export async function click(client, selector) {
  const result = await evaluate(client, `(() => {
    const el = document.querySelector(${JSON.stringify(selector)});
    if (!el) return { ok: false };
    el.scrollIntoView({ block: 'center', inline: 'nearest' });
    el.click();
    return { ok: true };
  })()`);
  if (!result?.ok) throw new Error(`no element matches ${selector}`);
  await evaluate(client, `new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve)))`);
  return result;
}

export async function screenshot(client, file) {
  const { data } = await client.send('Page.captureScreenshot', { format: 'png' });
  writeFileSync(file, Buffer.from(data, 'base64'));
}

export function foreignHosts(requests) {
  const hosts = new Set();
  for (const request of requests) {
    let parsed;
    try {
      parsed = new URL(request.url);
    } catch {
      continue;
    }
    if (!['http:', 'https:', 'ws:', 'wss:'].includes(parsed.protocol)) continue;
    if (parsed.hostname !== '127.0.0.1' && parsed.hostname !== 'localhost') {
      hosts.add(parsed.hostname);
    }
  }
  return [...hosts].sort();
}
