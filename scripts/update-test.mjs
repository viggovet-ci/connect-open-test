// The update test (#2453 56575): an installed, unaltered Connect takes a new version from this machine instead of the
// real update address. Electron's own switches send only that address here (--host-resolver-rules) and accept this
// test's certificate; the app, its signature check and its install are the real ones. Run as a user who never had
// Connect: an update left in its cache is not fetched again, and this ends every Connect of the user. Usage: node scripts/update-test.mjs <installed app> <folder with latest*.yml>
// where the app is "…/viggoVet Connect.app" or "…\viggoVet Connect.exe". Needs openssl.
import { execFileSync, spawn } from "node:child_process";
import { createReadStream, existsSync, mkdtempSync, readFileSync } from "node:fs";
import { createServer } from "node:https";
import { homedir, tmpdir } from "node:os";
import { basename, dirname, join } from "node:path";

const [app, feed] = process.argv.slice(2);
const mac = process.platform === "darwin";
const run = (cmd, ...args) => execFileSync(cmd, args, { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] }).trim();
const powershell = (command) => run("powershell", "-NoProfile", "-Command", command);
const binary = mac ? join(app, "Contents/MacOS/viggoVet Connect") : app;
const resources = mac ? join(app, "Contents/Resources") : join(dirname(app), "resources");
const versionOf = (yml) => /^version:\s*['"]?([^'"\s]+)/m.exec(yml)[1];
const installed = () => {
  try {
    return mac ? run("plutil", "-extract", "CFBundleShortVersionString", "raw", join(app, "Contents/Info.plist"))
      : powershell(`(Get-Item '${app}').VersionInfo.ProductVersion`).split(".").slice(0, 3).join(".");
  } catch { return "none, it is being replaced"; }
};
const running = () => {
  try { return !!(mac ? run("pgrep", "-f", `^${binary}`) : powershell(`(Get-Process '${basename(app, ".exe")}').Id`)); } catch { return false; }
};
// What macOS was doing when an install didn't come: its load, Squirrel's processes, its folder and its own log.
const macInstall = () => {
  const own = join(homedir(), "Library/Caches/com.viggovet.connect.ShipIt");
  console.log(execFileSync("sh", ["-c", 'uptime; ps -axo pid,etime,time,command | grep -E "[S]hipIt|[d]itto|[s]yspolicyd|[X]protect"; du -sh "$1"/*; tail -n 40 "$1"/ShipIt_stderr.log; true', "sh", own], { encoding: "utf8" }));
};
const until = async (what, seconds, done) => {
  for (let i = 0; i < seconds; i++) {
    if (done()) return console.log(`${new Date().toISOString()} ${what}`);
    await new Promise((next) => setTimeout(next, 1000));
  }
  if (mac) macInstall();
  throw new Error(`Not within ${seconds} s: ${what} (installed: ${installed()})`);
};
const end = () => { try { mac ? run("pkill", "-KILL", "-f", `^${app}/.*|/viggoVet Connect.app/.*/ShipIt com.viggovet.connect`) : run("taskkill", "/F", "/IM", basename(app)); } catch { /* none runs */ } };

const wanted = versionOf(readFileSync(join(feed, mac ? "latest-mac.yml" : "latest.yml"), "utf8"));
const config = readFileSync(join(resources, "app-update.yml"), "utf8");
const address = new URL(/^url:\s*(\S+)/m.exec(config)[1]);
// electron-updater writes this file once it has checked the download and its signer (DownloadedUpdateHelper.js).
const accepted = join(mac ? join(homedir(), "Library/Caches") : process.env.LOCALAPPDATA, /^updaterCacheDirName:\s*(\S+)/m.exec(config)[1], "pending", "update-info.json");
const before = installed();
if (before === wanted) throw new Error(`${wanted} is installed already.`);
if (running()) throw new Error("Connect is running; quit it first.");

const own = mkdtempSync(join(tmpdir(), "connect-update-"));
run("openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1", "-subj", `/CN=${address.hostname}`,
  "-keyout", join(own, "key.pem"), "-out", join(own, "cert.pem"));
const sent = [];
const server = createServer({ key: readFileSync(join(own, "key.pem")), cert: readFileSync(join(own, "cert.pem")) }, (req, res) => {
  const name = basename(decodeURIComponent(new URL(req.url, address).pathname));
  const file = join(feed, name);
  if (!existsSync(file)) return res.writeHead(404).end();
  createReadStream(file).pipe(res).on("finish", () => { sent.push(name); console.log(`${new Date().toISOString()} sent ${name}`); });
});
await new Promise((ready) => server.listen(0, "127.0.0.1", ready));

try {
  console.log(`installed ${before}, offered ${wanted}`);
  const first = spawn(binary, [`--host-resolver-rules=MAP ${address.hostname}:443 127.0.0.1:${server.address().port}`,
    "--ignore-certificate-errors", `--user-data-dir=${join(own, "profile")}`], { stdio: ["ignore", "inherit", "inherit"] }); // it says there why it refuses an update
  await until("the app took the new version from the test address", 180, () => sent.some((name) => /\.(zip|exe)$/.test(name)));
  await until("the app accepted it: the download is whole and signed by us", 120, () => existsSync(accepted));
  // As a user's Cmd+Q or window close: the app stays in the tray and installs by itself. No SIGTERM: that ends it
  // at once, and an update after a real end doesn't start the app again.
  mac ? run("osascript", "-l", "JavaScript", "-e", `ObjC.import("AppKit"); $.NSRunningApplication.runningApplicationWithProcessIdentifier(${first.pid}).terminate`)
    : run("taskkill", "/PID", String(first.pid));
  await until(`${wanted} is installed`, 180, () => installed() === wanted);
  await until("and it runs again by itself", 60, () => first.exitCode !== null && running());
  console.log(`PASS: ${before} became ${wanted}`);
} finally {
  end();
  server.close();
}
