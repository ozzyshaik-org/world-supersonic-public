import { readFileSync } from 'node:fs';
import { join } from 'node:path';

const RUN_ROOT = '/tmp/supersonic-website-verify/';

export function loadSession() {
  const runDir = process.env.VERIFY_RUN_DIR;
  if (!runDir || !runDir.startsWith(RUN_ROOT)) {
    throw new Error(`VERIFY_RUN_DIR must be a directory under ${RUN_ROOT}. Run scripts/launch.sh and export the path it prints.`);
  }
  const text = readFileSync(join(runDir, 'session.env'), 'utf8');
  const session = {};
  for (const line of text.split('\n')) {
    if (!line || line.startsWith('#')) continue;
    const eq = line.indexOf('=');
    if (eq === -1) continue;
    const key = line.slice(0, eq);
    let value = line.slice(eq + 1);
    if (value.startsWith("'") && value.endsWith("'")) value = value.slice(1, -1);
    session[key] = value;
  }
  if (!session.BASE_URL || !session.CHROME_DEBUG_PORT) {
    throw new Error('session.env is missing BASE_URL or CHROME_DEBUG_PORT. Run launch.sh and browser.sh first.');
  }
  session.RUN_DIR = runDir;
  return session;
}
