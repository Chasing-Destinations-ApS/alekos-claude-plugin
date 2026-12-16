// Test af Windows-undtagelsen i sikkerhedsreglerne (0.8.3) — rører intet rigtigt. Kør: node test/platform-test.mjs
// Valgfrit argument: sti til en anden regler.mjs (bruges til at bevise, at testen fejler på den gamle kode).
import assert from "node:assert/strict";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const her = path.dirname(fileURLToPath(import.meta.url));
const sti = process.argv[2] ? path.resolve(process.argv[2]) : path.join(her, "../plugins/alekos/sikkerhed/regler.mjs");
const { flet, regler } = await import(pathToFileURL(sti).href);

const SPOERG = ["Bash", "PowerShell", "Monitor"];
let pass = 0, fail = 0;
const ok = (navn, fn) => {
  try { fn(); pass++; } catch (e) { fail++; console.log(`FEJL: ${navn}\n  ${String(e.message).split("\n")[0]}`); }
};

// En realistisk settings.json hos en medarbejder (egne regler, gammel undtagelse, markedsplads, en tidligere fletning).
const rigtig = () => ({
  model: "opus",
  permissions: {
    allow: ["Bash(npm run *)", "Bash", "Read(~/Documents/**)", "mcp__claude_ai_Gmail__*"],
    deny: ["Read(~/hemmelig.txt)"],
    ask: ["Bash(git push *)"],
    defaultMode: "acceptEdits",
  },
  sandbox: { enabled: true, failIfUnavailable: true, excludedCommands: ["docker *"], network: { allowedDomains: ["example.com", "x.supabase.co"] } },
  extraKnownMarketplaces: { "alekos-intern": { source: { source: "github", repo: "Chasing-Destinations-ApS/alekos-claude-plugin" } } },
  hooks: {},
});
const ops = { konfig: undefined, ekstraMapper: ["/tmp/alekos-plugin-test"] };

for (const platform of ["darwin", "linux"]) {
  const ud = flet(rigtig(), { ...ops, platform });
  ok(`${platform}: failIfUnavailable er true`, () => assert.equal(ud.sandbox.failIfUnavailable, true));
  ok(`${platform}: sandkassen er slået til`, () => assert.equal(ud.sandbox.enabled, true));
  ok(`${platform}: ingen ask på hele Bash/PowerShell/Monitor`, () => assert.deepEqual(SPOERG.filter((r) => ud.permissions.ask.includes(r)), []));
  ok(`${platform}: Bash i allow virker uden spørgsmål (som før)`, () => assert.ok(ud.permissions.allow.includes("Bash")));
  ok(`${platform}: idempotent`, () => assert.deepEqual(flet(ud, { ...ops, platform }), ud));
  ok(`${platform}: regler() siger det samme`, () => assert.equal(regler({ platform }).sandbox.failIfUnavailable, true));
  ok(`${platform}: tom fil`, () => assert.equal(flet({}, { platform }).sandbox.failIfUnavailable, true));
}

{
  const ud = flet(rigtig(), { ...ops, platform: "win32" });
  const mac = flet(rigtig(), { ...ops, platform: "darwin" });
  ok("win32: failIfUnavailable er false (Claude Code kan starte)", () => assert.equal(ud.sandbox.failIfUnavailable, false));
  ok("win32: sandkassen forbliver slået til (bruges når Windows får den)", () => assert.equal(ud.sandbox.enabled, true));
  ok("win32: Bash, PowerShell og Monitor spørger", () => assert.deepEqual(SPOERG.filter((r) => ud.permissions.ask.includes(r)), SPOERG));
  ok("win32: egne ask-regler og gem_forslag spørger stadig", () => assert.ok(ud.permissions.ask.includes("Bash(git push *)") && ud.permissions.ask.includes("mcp__plugin_alekos_alekos__gem_forslag")));
  const winLaas = ["~/AppData/Roaming", "~/AppData/LocalLow", "~/AppData/Local/Google", "~/AppData/Local/Microsoft", "~/AppData/Local/Vivaldi", "~/AppData/Local/1Password"];
  ok("win32: alle Mac-deny-regler + AppData-låsene", () => {
    assert.ok(mac.permissions.deny.every((r) => ud.permissions.deny.includes(r)));
    assert.deepEqual(ud.permissions.deny.filter((r) => !mac.permissions.deny.includes(r)).filter((r) => !r.startsWith("Read(~/AppData/")), []);
    for (const m of winLaas) assert.ok(ud.permissions.deny.includes(`Read(${m}/**)`) && ud.sandbox.filesystem.denyRead.includes(m), m);
  });
  ok("darwin/linux: ingen AppData-regler", () => assert.ok(!JSON.stringify(mac).includes("AppData") && !JSON.stringify(flet(rigtig(), { ...ops, platform: "linux" })).includes("AppData")));
  ok("win32: AppData/Local/Temp er ikke låst (Claudes midlertidige filer)", () => assert.ok(!JSON.stringify(ud).includes("AppData/Local/Temp") && !ud.permissions.deny.includes("Read(~/AppData/Local/**)")));
  ok("win32: OneDrive (~/OneDrive*) har samme regler som Mac-stien", () => {
    assert.ok(ud.permissions.allow.includes("Edit(~/OneDrive*/**)") && ud.permissions.allow.includes("Read(~/OneDrive*/**)"));
    assert.ok(ud.sandbox.filesystem.allowWrite.includes("~/OneDrive*/**/*"));
    assert.ok(ud.sandbox.filesystem.denyWrite.includes("~/OneDrive*/**/.claude/**") && ud.sandbox.filesystem.denyWrite.includes("~/OneDrive*/**/.git"));
  });
  ok("darwin/linux: ingen Windows-OneDrive-regler", () => assert.ok(!JSON.stringify(mac).includes("~/OneDrive*")));
  ok("win32: kun ask, failIfUnavailable, AppData- og OneDrive-reglerne adskiller sig fra Mac", () => {
    const w = (r) => r.includes("AppData") || r.includes("~/OneDrive*");
    const uden = (x) => ({ ...x, permissions: { ...x.permissions, ask: 0, deny: x.permissions.deny.filter((r) => !w(r)), allow: x.permissions.allow.filter((r) => !w(r)) },
      sandbox: { ...x.sandbox, failIfUnavailable: 0, filesystem: { denyRead: x.sandbox.filesystem.denyRead.filter((r) => !w(r)),
        denyWrite: x.sandbox.filesystem.denyWrite.filter((r) => !w(r)), allowWrite: x.sandbox.filesystem.allowWrite.filter((r) => !w(r)) } } });
    assert.deepEqual(uden(ud), uden(mac));
  });
  ok("win32: idempotent", () => assert.deepEqual(flet(ud, { ...ops, platform: "win32" }), ud));
  ok("win32: regler() siger det samme", () => {
    const r = regler({ platform: "win32" });
    assert.equal(r.sandbox.failIfUnavailable, false);
    assert.deepEqual(SPOERG.filter((x) => r.permissions.ask.includes(x)), SPOERG);
  });
  ok("win32: tom fil", () => {
    const t = flet({}, { platform: "win32" });
    assert.equal(t.sandbox.failIfUnavailable, false);
    assert.deepEqual(SPOERG.filter((x) => t.permissions.ask.includes(x)), SPOERG);
  });
  ok("win32 → Mac: failIfUnavailable bliver true igen", () => assert.equal(flet(ud, { platform: "darwin" }).sandbox.failIfUnavailable, true));
}

ok("uden platform = denne maskines platform", () => assert.deepEqual(flet(rigtig(), ops), flet(rigtig(), { ...ops, platform: process.platform })));

console.log(`bestået ${pass}, fejl ${fail}`);
process.exit(fail ? 1 : 0);
