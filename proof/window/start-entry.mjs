// Ticks "Open viggoVet Connect when I sign in" in an installed Connect through the app's own call, as linking does. The app reaches no network here. Usage: node start-entry.mjs <viggoVet Connect.exe>
import { spawn, execFileSync } from "node:child_process";
import { mkdtempSync } from "node:fs";
import { tmpdir } from "node:os";
import { basename, join } from "node:path";
const app = process.argv[2], port = 9333, wait = (ms) => new Promise((done) => setTimeout(done, ms));
spawn(app, [`--remote-debugging-port=${port}`, "--host-resolver-rules=MAP * 127.0.0.1:1", `--user-data-dir=${mkdtempSync(join(tmpdir(), "connect-start-"))}`], { stdio: "ignore" });
try {
  let page;
  for (let i = 0; i < 60 && !page; i++) {
    await wait(1000);
    page = await fetch(`http://localhost:${port}/json`).then((r) => r.json()).then((l) => l.find((t) => t.type === "page" && t.url.startsWith("file:"))).catch(() => undefined);
  }
  if (!page) throw new Error("the window didn't open for the test");
  const ws = new WebSocket(page.webSocketDebuggerUrl);
  await new Promise((ok, no) => { ws.onopen = ok; ws.onerror = () => no(new Error("no connection to the window")); });
  await wait(3000);
  const answer = new Promise((ok) => { ws.onmessage = (m) => ok(JSON.parse(m.data)); });
  ws.send(JSON.stringify({ id: 1, method: "Runtime.evaluate", params: { expression: "connect.setAtLogin('true').then(() => connect.atLogin()).then((r) => JSON.stringify(r))", awaitPromise: true, returnByValue: true } }));
  const r = await answer; ws.close();
  console.log(`start switched on in the old version, the app answers ${r.result?.result?.value ?? JSON.stringify(r.result?.exceptionDetails?.text)}`);
  if (!/true/.test(r.result?.result?.value ?? "")) throw new Error("the switch didn't take");
} finally { try { execFileSync("taskkill", ["/F", "/T", "/IM", basename(app)], { stdio: "ignore" }); } catch { /* none runs */ } await wait(3000); }
