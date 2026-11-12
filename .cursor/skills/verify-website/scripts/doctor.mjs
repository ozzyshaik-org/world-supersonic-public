#!/usr/bin/env node
// Read-only: load the local product website and report whether it is worth driving.
// Does not click, type, or change server state.
import { writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { evaluate, foreignHosts, openPage, screenshot, waitFor } from './lib/cdp.mjs';
import { loadSession } from './lib/session.mjs';

const session = loadSession();
const evidencePath = join(session.RUN_DIR, 'evidence', 'doctor.json');
const shotPath = join(session.RUN_DIR, 'evidence', 'doctor.png');
let report;
let page;

try {
  page = await openPage({
    debugPort: session.CHROME_DEBUG_PORT,
    url: `${session.BASE_URL}/`,
    width: 1280,
    height: 900
  });
  await waitFor(
    page.client,
    `document.readyState === 'complete' && document.querySelector('#finding-list [data-finding="A"]') !== null && document.getElementById('trace-title')?.textContent === 'Synthetic transaction A'`,
    'rendered finding A'
  );
  const dom = await evaluate(page.client, `(() => {
    const hero = document.getElementById('hero-title');
    return {
      href: location.href,
      title: document.title,
      heroActually: hero?.querySelector('em')?.textContent || '',
      heroText: hero?.textContent || '',
      workspace: Boolean(document.getElementById('investigation-workspace')),
      findingA: Boolean(document.querySelector('#finding-list [data-finding="A"]')),
      traceTitle: document.getElementById('trace-title')?.textContent || '',
      traceKind: document.getElementById('trace-kind')?.textContent || '',
      evidenceTx: document.getElementById('evidence-tx')?.textContent || '',
      preview: document.querySelector('.preview-badge')?.textContent || '',
      pitchHidden: document.getElementById('pitch-overlay')?.hidden ?? null,
      footer: document.querySelector('.workspace-footer')?.textContent || ''
    };
  })()`);

  const checks = [
    ['document title', dom.title === 'Supersonic — World Chain execution intelligence'],
    ['hero emphasis actually', dom.heroActually === 'actually'],
    ['hero text names the block', dom.heroText.includes('See what the') && dom.heroText.includes('block') && dom.heroText.includes('did.')],
    ['investigation workspace is in the document', dom.workspace === true],
    ['finding A is rendered', dom.findingA === true],
    ['selected lead is Synthetic transaction A', dom.traceTitle === 'Synthetic transaction A'],
    ['selected kind is ARBITRAGE CANDIDATE', dom.traceKind === 'ARBITRAGE CANDIDATE'],
    ['evidence transaction is SYNTHETIC TX A', dom.evidenceTx === 'SYNTHETIC TX A'],
    ['preview badge says SYNTHETIC PRODUCT PREVIEW', dom.preview.includes('SYNTHETIC PRODUCT PREVIEW')],
    ['pitch overlay is closed', dom.pitchHidden === true],
    ['footer says no payment or chain query runs here', dom.footer.includes('No payment, identity check, chain query or settlement is executed here.')],
    ['page requests stay on loopback', foreignHosts(page.requests).length === 0],
    ['no uncaught page exception', page.exceptions.length === 0]
  ];
  const failures = checks.filter(([, ok]) => !ok).map(([name]) => name);

  await screenshot(page.client, shotPath);
  report = {
    ok: failures.length === 0,
    surface: 'supersonic-product-website',
    baseUrl: session.BASE_URL,
    href: dom.href,
    checks: checks.map(([name, ok]) => ({ name, ok })),
    failures,
    dom,
    requestHosts: foreignHosts(page.requests),
    requestCount: page.requests.length,
    requests: page.requests.map((request) => request.url),
    consoleMessages: page.consoleMessages,
    exceptions: page.exceptions,
    screenshot: shotPath,
    boundary: 'Synthetic product preview served by local Vite. Not a live chain, Arc, Circle Gateway, World ID, or SGIP query.'
  };
} catch (error) {
  report = {
    ok: false,
    surface: 'supersonic-product-website',
    baseUrl: session.BASE_URL,
    error: error instanceof Error ? error.message : String(error),
    requests: page ? page.requests.map((request) => request.url) : [],
    consoleMessages: page ? page.consoleMessages : [],
    exceptions: page ? page.exceptions : [],
    boundary: 'Synthetic product preview served by local Vite. Not a live chain, Arc, Circle Gateway, World ID, or SGIP query.'
  };
} finally {
  if (page) await page.close();
}

writeFileSync(evidencePath, `${JSON.stringify(report, null, 2)}\n`);
if (!report.ok) {
  console.error(JSON.stringify({ ok: false, failures: report.failures || [], error: report.error || null }, null, 2));
  process.exit(1);
}
console.log(JSON.stringify({ ok: true, evidence: evidencePath, screenshot: shotPath }));
