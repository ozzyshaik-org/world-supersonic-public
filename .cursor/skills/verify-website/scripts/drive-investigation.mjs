#!/usr/bin/env node
// Drive the investigation workspace on the local product website.
// Oracle strings are the visible copy from website/src/investigation.js and website/index.html.
// This script does not import those modules.
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { click, evaluate, foreignHosts, openPage, screenshot, waitFor } from './lib/cdp.mjs';
import { loadSession } from './lib/session.mjs';

const session = loadSession();
const page = await openPage({
  debugPort: session.CHROME_DEBUG_PORT,
  url: `${session.BASE_URL}/#product`,
  width: 1280,
  height: 1400
});

const evidencePath = join(session.RUN_DIR, 'evidence', 'investigation.json');
const shotPath = join(session.RUN_DIR, 'evidence', 'investigation.png');

const snapshotExpression = `(() => {
  const derivedText = document.getElementById('derived-response-json')?.textContent || '';
  const sgipText = document.getElementById('sgip-response-json')?.textContent || '';
  let derived = null;
  let sgip = null;
  try { derived = JSON.parse(derivedText); } catch { derived = null; }
  try { sgip = JSON.parse(sgipText); } catch { sgip = null; }
  return {
    href: location.href,
    traceTitle: document.getElementById('trace-title')?.textContent || '',
    traceKind: document.getElementById('trace-kind')?.textContent || '',
    evidenceTx: document.getElementById('evidence-tx')?.textContent || '',
    evidenceBlock: document.getElementById('evidence-block')?.textContent || '',
    step: document.getElementById('trace-output')?.textContent || '',
    explanation: document.getElementById('step-explanation')?.textContent || '',
    filter: document.querySelector('[data-filter][aria-pressed="true"]')?.dataset.filter || '',
    findings: [...document.querySelectorAll('#finding-list [data-finding]')].map((button) => button.dataset.finding),
    activeFinding: document.querySelector('#finding-list [data-finding][aria-pressed="true"]')?.dataset.finding || '',
    graphHidden: document.getElementById('trace-graph')?.hidden ?? null,
    responseHidden: document.getElementById('trace-response')?.hidden ?? null,
    derivedText,
    sgipText,
    derived,
    sgip,
    preview: document.querySelector('.preview-badge')?.textContent || '',
    receipt: document.querySelector('.evidence-list')?.textContent || ''
  };
})()`;

function sameJson(actual, expected) {
  return JSON.stringify(actual) === JSON.stringify(expected);
}

const expectedDerived = [{
  block_number: 4,
  tx_hash: 'SYNTHETIC TX D',
  tx_index: 19,
  mev_type: 'sandwich_candidate',
  extracted_value_wei: 'SYNTHETIC ESTIMATE — NOT REALIZED PROFIT',
  sandwich_victim_tx: 'SYNTHETIC VICTIM CONTEXT',
  ingested_at: 'SYNTHETIC TIMESTAMP'
}];
const expectedSgip = {
  tx_hash: 'SYNTHETIC TX D',
  total_traces: 6,
  unique_addresses: 6
};

let report;
try {
  await waitFor(
    page.client,
    `document.getElementById('trace-title')?.textContent === 'Synthetic transaction A' && document.querySelector('#finding-list [data-finding="D"]') !== null`,
    'workspace initial lead'
  );
  const before = await evaluate(page.client, snapshotExpression);
  const actions = [];

  await click(page.client, '[data-filter="sandwich"]');
  const afterFilter = await evaluate(page.client, snapshotExpression);
  actions.push({ action: 'click [data-filter="sandwich"]', result: {
    filter: afterFilter.filter,
    findings: afterFilter.findings,
    traceTitle: afterFilter.traceTitle,
    evidenceTx: afterFilter.evidenceTx,
    evidenceBlock: afterFilter.evidenceBlock
  } });

  await click(page.client, '[data-finding="D"]');
  const afterSelect = await evaluate(page.client, snapshotExpression);
  actions.push({ action: 'click [data-finding="D"]', result: {
    activeFinding: afterSelect.activeFinding,
    traceTitle: afterSelect.traceTitle,
    traceKind: afterSelect.traceKind,
    evidenceTx: afterSelect.evidenceTx,
    evidenceBlock: afterSelect.evidenceBlock,
    step: afterSelect.step
  } });

  const scrub = await evaluate(page.client, `(() => {
    const el = document.getElementById('trace-scrubber');
    if (!el) return { ok: false };
    el.focus();
    el.value = '3';
    el.dispatchEvent(new Event('input', { bubbles: true }));
    return { ok: true, value: el.value };
  })()`);
  if (!scrub?.ok) throw new Error('trace scrubber is missing');
  const afterScrub = await evaluate(page.client, snapshotExpression);
  actions.push({ action: 'set #trace-scrubber to 3 and dispatch input', result: {
    step: afterScrub.step,
    explanation: afterScrub.explanation
  } });

  await click(page.client, '#trace-tab-response');
  const after = await evaluate(page.client, snapshotExpression);
  actions.push({ action: 'click #trace-tab-response', result: {
    responseHidden: after.responseHidden,
    graphHidden: after.graphHidden,
    derived: after.derived,
    sgip: after.sgip
  } });

  await evaluate(page.client, `document.getElementById('investigation-workspace')?.scrollIntoView({ block: 'start' })`);
  await screenshot(page.client, shotPath);

  const checks = [
    ['initial lead is Synthetic transaction A', before.traceTitle === 'Synthetic transaction A' && before.evidenceTx === 'SYNTHETIC TX A' && before.filter === 'all' && sameJson(before.findings, ['A', 'B', 'C', 'D']) && before.step === '1 / 6'],
    ['sandwich filter keeps B and D and moves the lead to B', afterFilter.filter === 'sandwich' && sameJson(afterFilter.findings, ['B', 'D']) && afterFilter.traceTitle === 'Synthetic transaction B' && afterFilter.evidenceTx === 'SYNTHETIC TX B' && afterFilter.evidenceBlock === 'SAMPLE BLOCK 002' && afterFilter.traceKind === 'SANDWICH CANDIDATE'],
    ['selecting D shows Synthetic transaction D', afterSelect.activeFinding === 'D' && afterSelect.traceTitle === 'Synthetic transaction D' && afterSelect.evidenceTx === 'SYNTHETIC TX D' && afterSelect.evidenceBlock === 'SAMPLE BLOCK 004' && afterSelect.step === '1 / 6' && afterSelect.explanation === 'The synthetic lead begins with an entry call.'],
    ['scrubber step 4 names the pool interaction', afterScrub.step === '4 / 6' && afterScrub.explanation === 'A pool interaction supplies the next execution context.'],
    ['response tab shows the derived array and SGIP meta for D', after.responseHidden === false && after.graphHidden === true && sameJson(after.derived, expectedDerived) && sameJson(after.sgip, expectedSgip) && after.derivedText.includes('"tx_hash": "SYNTHETIC TX D"') && after.sgipText.includes('"total_traces": 6')],
    ['preview badge stays synthetic', after.preview.includes('SYNTHETIC PRODUCT PREVIEW')],
    ['payment receipt is not issued', after.receipt.includes('Not issued in preview')],
    ['page requests stay on loopback', foreignHosts(page.requests).length === 0],
    ['no uncaught page exception', page.exceptions.length === 0]
  ];
  const failures = checks.filter(([, ok]) => !ok).map(([name]) => name);

  report = {
    ok: failures.length === 0,
    surface: 'supersonic-product-website',
    feature: 'investigation-workspace',
    baseUrl: session.BASE_URL,
    checks: checks.map(([name, ok]) => ({ name, ok })),
    failures,
    actions,
    before,
    after,
    requestHosts: foreignHosts(page.requests),
    requests: page.requests.map((request) => request.url),
    consoleMessages: page.consoleMessages,
    exceptions: page.exceptions,
    screenshot: shotPath,
    sideEffects: 'No server write. The Vite process only served the existing page. No chain, payment, identity, or SGIP request was made.',
    boundary: 'Synthetic product preview. Identifiers such as SYNTHETIC TX D are page copy, not World Chain transactions, Arc payments, or Circle Gateway transfers.'
  };
} catch (error) {
  try { await screenshot(page.client, shotPath); } catch { /* page may already be gone */ }
  report = {
    ok: false,
    surface: 'supersonic-product-website',
    feature: 'investigation-workspace',
    baseUrl: session.BASE_URL,
    error: error instanceof Error ? error.message : String(error),
    requests: page.requests.map((request) => request.url),
    consoleMessages: page.consoleMessages,
    exceptions: page.exceptions,
    screenshot: shotPath,
    boundary: 'Synthetic product preview. Not live chain, Arc, or Circle Gateway evidence.'
  };
} finally {
  await page.close();
}

writeFileSync(evidencePath, `${JSON.stringify(report, null, 2)}\n`);
if (!report.ok) {
  console.error(JSON.stringify({ ok: false, failures: report.failures || [], error: report.error || null }, null, 2));
  process.exit(1);
}
console.log(JSON.stringify({ ok: true, evidence: evidencePath, screenshot: shotPath }));
