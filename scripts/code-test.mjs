// The code test (the CTO, #2453, 2026-12-23): a freshly installed Connect, given a connection ID, shows WhatsApp's QR code
// and stays open. This machine stands in for viggoVet (VIGGOVET_API_URL), so no clinic is needed; the code comes from
// WhatsApp itself and nobody scans it. Usage: node scripts/code-test.mjs <"…/viggoVet Connect.app" or "…\viggoVet Connect.exe">
import { spawn } from "node:child_process";
import { mkdtempSync } from "node:fs";
import { createServer } from "node:http";
import { tmpdir } from "node:os";
import { join } from "node:path";

const app = process.argv[2];
const binary = process.platform === "darwin" ? join(app, "Contents/MacOS/viggoVet Connect") : app;
const pause = (ms) => new Promise((next) => setTimeout(next, ms));
const until = async (what, seconds, ask) => {
  for (const end = Date.now() + seconds * 1000; Date.now() < end; await pause(500)) {
    const got = await ask().catch(() => undefined);
    if (got) return console.log(`${new Date().toISOString()} ${what}`), got;
  }
  throw new Error(`FAIL: not within ${seconds} s: ${what}`);
};

const server = createServer((req, res) => {
  if (req.url.endsWith("/pair")) return res.setHeader("Content-Type", "application/json").end('{"key":"test"}');
  res.writeHead(204).end();
});
await new Promise((ready) => server.listen(0, "127.0.0.1", ready));
const child = spawn(binary, ["--remote-debugging-port=9333", `--user-data-dir=${mkdtempSync(join(tmpdir(), "connect-code-"))}`],
  { env: { ...process.env, VIGGOVET_API_URL: `http://127.0.0.1:${server.address().port}/` }, stdio: "inherit" });
try {
  const page = await until("the window is there", 30, async () =>
    (await (await fetch("http://127.0.0.1:9333/json")).json()).find((t) => t.type === "page"));
  const socket = new WebSocket(page.webSocketDebuggerUrl);
  await new Promise((open, fail) => { socket.onopen = open; socket.onerror = fail; });
  let id = 0;
  const run = (expression) => new Promise((done) => {
    const mine = ++id;
    socket.addEventListener("message", ({ data }) => { const m = JSON.parse(data); if (m.id === mine) done(m.result?.result?.value); });
    socket.send(JSON.stringify({ id: mine, method: "Runtime.evaluate", params: { expression, returnByValue: true } }));
  });
  await until("it asks for the connection ID", 30, () => run("!!document.querySelector('[data-testid=connection]')"));
  await run(`(() => {
    document.querySelector('[data-testid=startup]').checked = false;
    document.querySelector('[data-testid=connection]').value = 'test';
    document.querySelector('[data-testid=phone-number]').value = '+1 555 010 0100';
    document.querySelector('[data-testid=continue]').click(); })()`);
  const code = "(document.querySelector('[data-testid=qr] img')?.naturalWidth ?? 0) > 200";
  await until("the QR code to link a phone is shown", 60, () => run(code));
  await pause(60_000);
  if (child.exitCode !== null || !(await run(code))) throw new Error("FAIL: a minute later the code or the app is gone");
  console.log(`${new Date().toISOString()} PASS: a minute later it's still open and shows a code`);
} finally {
  child.kill("SIGKILL");
  server.close();
}
process.exit(0);
