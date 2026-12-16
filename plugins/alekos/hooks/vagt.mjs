#!/usr/bin/env node
// Alekos sikkerhedsvagt (PreToolUse). Stopper Claude, før et værktøj rører:
//  - ~/Library/Application Support, Containers, Group Containers, Cookies, Safari, WebKit, HTTPStorages, Keychains
//    (alle browserprofiler og app-data, også browsere vi ikke kender), ~/.mozilla
//  - nøgleringen via `security` (find-*-password, dump-keychain, export, -i)
//  - ~/.ssh, ~/Hemmeligt og .env/.envrc-filer
//  - direkte kald til *.supabase.co (alt skal gå via MCP'en "alekos")
//  - pluginets egne login-/nøglescripts
//  - ændringer i ~/.claude og pluginets mappe (så værnene ikke kan slås fra)
//  - MCP-servere, der styrer filer, browser, terminal eller editor (altid); andre forbindelser efter Caspers valg pr.
//    person (Admin → Claude-adgang; standard: Supabase, Dinero, Lovable og databaser spærret, resten tilladt)
//  - i Claude in Chrome: Alekos' systemer/Supabase/Lovable, lagrede logins via JavaScript, netværkstrafik, browserskift
// Exit 2 = blokér (stderr vises for Claude). Alt uventet blokeres (fejler lukket).
//
// ÆRLIGT: for Bash er vagten et mønster-tjek og kan omgås (relative stier efter cd, globs, find -exec, base64/eval,
// python -c/node -e, variabler som ${s}rity, citationstegn midt i ord, symlinks). Det reelle værn for Bash er
// sandkassen; for Read/Grep/Glob/Edit/Write er det deny-reglerne. Vagten er et ekstra lag og en tidlig, tydelig besked.
import { spawn } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { claudeCodeNoegle } from "./noegle.mjs";

const HOME = os.homedir();
const PLUGIN_ROOT = process.env.CLAUDE_PLUGIN_ROOT || path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
// Hele markedspladsmappen (med opsætningsscriptet), når pluginet køres derfra.
const MARKED = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", "..", "..");
// Claude Codes konfigurationsmappe: ~/.claude, eller CLAUDE_CONFIG_DIR (fx en isoleret testinstallation).
const KONFIG = process.env.CLAUDE_CONFIG_DIR ? path.resolve(process.env.CLAUDE_CONFIG_DIR) : path.join(HOME, ".claude");
// 0.8.0: org-synkens mappe (alekos@synced) nævnes udtrykkeligt — ligger allerede under ~/.claude, men skal aldrig kunne
// falde ud, hvis reglen for ~/.claude ændres. PLUGIN_ROOT (CLAUDE_PLUGIN_ROOT) dækker den kørende kopi, også den synkede.
const BESKYTTET = [path.join(HOME, ".claude"), KONFIG, path.join(HOME, ".claude", "plugins", "synced"), path.join(KONFIG, "plugins", "synced"),
  PLUGIN_ROOT, path.dirname(fileURLToPath(import.meta.url))];
for (const m of [...BESKYTTET]) { try { BESKYTTET.push(fs.realpathSync(m)); } catch { /* findes ikke */ } }
if (fs.existsSync(path.join(MARKED, ".claude-plugin", "marketplace.json"))) BESKYTTET.push(MARKED);

const STIER = [
  [/library\/(application support|containers|group containers|cookies|safari|webkit|httpstorages|keychains)(\/|$)/i, "app-/browserdata eller nøglering i ~/Library", "noegle_data"],
  [/(^|\/)\.mozilla(\/|$)/i, "Firefox", "noegle_data"],
  [/(^|\/)\.ssh(\/|$)/i, "~/.ssh", "noegle_data"],
  [/(^|\/)hemmeligt(\/|$)/i, "~/Hemmeligt", "noegle_data"],
  [/(^|\/)\.(config|docker)(\/|$)/i, "nøgler/login i ~/.config eller ~/.docker", "noegle_data"],
  [/(^|\/)\.(zsh_history|bash_history|zhistory|npmrc|pypirc|git-credentials)(?=$|[\s"'|;&)<>])/im, "historik/nøglefil i hjemmemappen", "noegle_data"],
  [/(^|\/)\.(supabase|aws)(\/|$)/i, "nøgler i ~/.supabase/~/.aws", "noegle_data"],
  [/(^|\/)\.netrc(?=$|[\s"'|;&)<>])/im, "~/.netrc", "noegle_data"],
  [/(^|[\/\s"'=])\.env(rc|\.(?!example\b|sample\b|template\b)[\w.-]+)?($|[\s"'\/;|&)])/i, ".env-fil", "noegle_data"],
];

// 0.8.3 (Windows, Santi): Windows-ækvivalenterne til de låste Mac-mapper. Gælder KUN på Windows eller for PowerShell-
// værktøjet (findes ikke på Mac i dag), så Mac-adfærden er uændret. Tjekkes på en udgave af teksten med "/" i stedet for
// "\\" og med %USERPROFILE%/$env:USERPROFILE/%APPDATA%/%LOCALAPPDATA% foldet ud (se winUdgave). Store/små bogstaver ens.
// Kontrolfund 16.12.2026: HELE AppData låses (Roaming, Local og LocalLow), som Mac låser hele Application Support —
// en liste over kendte browsere/nøgleringe missede fx Vivaldi, Edge Dev, INetCookies og 1Password.
// Eneste undtagelse: AppData/Local/Temp (systemets midlertidige mappe, os.tmpdir() på Windows — Claude Codes egne
// midlertidige filer, fx baggrundskommandoers output, kan ligge dér). "Temp/.." spærres, så undtagelsen ikke er en vej ud.
// Resten af LAAST (~/.ssh, ~/.config, ~/.aws, ~/.docker, ~/.supabase, ~/Hemmeligt, ~/.mozilla) har samme sti på Windows.
const STIER_WINDOWS = [
  [/(^|\/)appdata\/(roaming|locallow|local(?!\/temp(\/|$)))(\/|$)/i, "app-/browserdata eller nøglering i AppData", "noegle_data"],
  [/(^|\/)appdata\/local\/(temp|programs)\/(.*\/)?\.\.(\/|$)/i, "vej ud af AppData/Local/Temp eller Programs", "noegle_data"],
  // Kontrolfund 16.12.2026: de gamle genveje i hjemmemappen peger ind i AppData (Local Settings → Local, Application Data
  // → Roaming, Cookies, Start Menu). Spærres uanset placering (findes ikke i almindelige projektmapper).
  [/(^|\/)(local settings|application data)(\/|$)/i, "genvej til AppData (Local Settings/Application Data)", "noegle_data"],
  // PowerShell-profiler og -moduler kører kode ved hver start af PowerShell (som ~/.zshrc). Alle profilnavne, og hele
  // profilmapperne Documents/WindowsPowerShell og Documents/PowerShell (også i OneDrive), så "cd mappen; skriv profile.ps1"
  // heller ikke går (kontrolfund 16.12.2026).
  [/(^|\/)(windows)?powershell\/([^\/]*profile[^\/]*\.ps1|modules)(\/|$|["'\s])/i, "PowerShell-profil/-modul (kører ved hver start)", "kode_uden_sandkasse"],
  [/(^|\/)documents\/(windows)?powershell(\/|$|["'\s])/i, "PowerShell-profilmappen (kører ved hver start)", "kode_uden_sandkasse"],
];
// 0.8.3 (kontrolfund 16.12.2026): i KOMMANDOTEKST må installerede programmer i AppData/Local/Programs køres (fx
// Python eller VS Codes code.cmd). Gælder ikke Read/Write/Grep/Glob. Programs/.. er stadig spærret (regel ovenfor).
const STIER_WINDOWS_KOMMANDO = [
  [/(^|\/)appdata\/(roaming|locallow|local(?!\/(temp|programs)(\/|$)))(\/|$)/i, "app-/browserdata eller nøglering i AppData", "noegle_data"],
  ...STIER_WINDOWS.slice(1),
];
// Mønstre er billige stikprøver — det reelle værn på Windows er, at hver kommando kræver et ja (ask-reglen i regler.mjs).
const BASH_WINDOWS = [
  [/\b(cmdkey|vaultcmd)\b|passwordvault|get-storedcredential|credentialmanager|\bcredread|protecteddata|convertfrom-securestring|\bget-credential\b|rundll32(\.exe)?[^\n]*keymgr/i, "Windows' nøglering (Legitimationsstyring)", "noegle_data"],
  [/-encodedcommand\b|\b(powershell|pwsh)(\.exe)?\b[^\n|;&]*\s-(e|ec|en|enc|enco\w*)\s/i, "kodet PowerShell-kommando (-EncodedCommand)", "kode_uden_sandkasse"],
  [/\b(iex|invoke-expression)\b[\s\S]*(frombase64string|base64)|(frombase64string|base64)[\s\S]*\b(iex|invoke-expression)\b/i, "kørsel af kodet tekst (iex + base64)", "kode_uden_sandkasse"],
  [/currentversion\/+run(once)?\b|\bschtasks(\.exe)?\b[^\n]*\/create\b|\b(register|new)-scheduledtask\b/i, "autostart eller planlagt opgave (kører senere uden spørgsmål)", "kode_uden_sandkasse"],
  [/\bsend-mailmessage\b/i, "afsendelse af mail fra en kommando", "kode_uden_sandkasse"],
  // Variablen profile i alle stavemåder ($profile, ${profile}, $global:profile, gv profile, Get-Variable, GetValue('profile'),
  // variable:profile) og filnavne som profile.ps1/Microsoft.PowerShell_profile.ps1 i kommandotekst.
  [/\$\{?\s*((global|script|local|private|env):)?profile\b|\b(gv|get-variable)\b[^\n;|]*\bprofile\b|getvalue\(\s*['"]profile\b|\bvariable:[\w:]*profile\b|[^\/\s"']*profile[^\/\s"']*\.ps1\b/i, "PowerShell-profilen ($PROFILE, kører ved hver start)", "kode_uden_sandkasse"],
  [/\b(install-module|install-psresource|save-module)\b/i, "installation af PowerShell-moduler (kører ved næste start)", "kode_uden_sandkasse"],
  [/environment\]::getfolderpath|historysavepath|psreadline/i, "Windows-mapper/kommandohistorik slået op via PowerShell", "noegle_data"],
];

const BASH = [
  // 0.7.0: open må åbne filer og programmer (PDF, Excel, Preview …), men aldrig køre scripts eller åbne en terminal —
  // det kører uden for sandkassen (kontrolfund 23.10.2026). osascript kan styre alle programmer og forbliver spærret.
  [/osascript|osacompile/i, "osascript (kan styre alle programmer uden sandkasse)", "kode_uden_sandkasse"],
  [/\bosa\w*\$|\$\{?\w*\}?script\b|\$\{?\w*\}?compile\b/i, "sammensat osascript-kommando", "kode_uden_sandkasse"],
  [/\bopen\b[^\n|;&]*(\.(command|sh|zsh|bash|tool|app|terminal|scpt|applescript|workflow|pkg|dmg|py|js|rb|pl)\b|-a\s+["']?(terminal|iterm|script editor|automator))/i, "open af et script, en app-pakke eller en terminal", "kode_uden_sandkasse"],
  [/\bsecurity\b[^\n|;&]*(find-|add-|delete-|set-|dump-keychain|export|import|unlock-keychain|create-keychain|list-keychains|default-keychain|login-keychain|\s-i\b)/i, "nøgleringen (security)", "noegle_data"],
  [/supabase\.(co|in|com)\b/i, "direkte kald til Supabase", "supabase"],
  [/\b(headers|login|faelles)\.mjs\b/i, "Alekos' login-/nøglescripts", "noegle_data"],
  [/alekos-claude-plugin/i, "Alekos-pluginets mappe", "indstillinger"],
  [/local storage|leveldb|indexeddb|cookies\.binarycookies|login data|web data/i, "browserens lagrede data", "noegle_data"],
  [/(^|[\s"'=\/])\.claude(\.json)?(\/|\s|"|'|$)/im, "Claude Codes indstillinger", "indstillinger"],
  [/(^|[\s"'=\/])\.mcp\.json\b/i, "MCP-opsætning (.mcp.json)", "indstillinger"],
  [/\.git\/hooks|\.husky\b|\.vscode\/(tasks|settings|launch)\.json|\.code-workspace\b/i, "git-hooks/VS Code-opsætning (kode der kører uden sandkasse)", "kode_uden_sandkasse"],
  // 0.8.3: skrivning til .git/config og .git/info, og git config-nøgler der kører kode (hooksPath, fsmonitor, filtre …).
  [/(>|\btee\b|\bcp\b|\bmv\b|\bsed\b[^\n|;&]*\s-i|\bperl\b[^\n|;&]*\s-i|set-content|add-content|out-file|copy-item|move-item)[^\n|;&]*\.git\/(config\b|info\/)|\bgit\b[^\n|;&]*\bconfig\b[^\n|;&]*\b(core\.(hookspath|fsmonitor|sshcommand|pager|editor|askpass|gitproxy)|filter\.|diff\.[^\s]*\.textconv|alias\.|include\.path|includeif)/i, ".git/config (kode der kører senere)", "kode_uden_sandkasse"],
];

const SKRIVE_VAERKTOEJER = new Set(["Edit", "Write", "MultiEdit", "NotebookEdit"]);
// Alekos' egen MCP-server er altid tilladt. Andre: se forbindelser() nedenfor.
const TILLADT_MCP = /^mcp__plugin_alekos_alekos__[a-z0-9_]+$/;
const SOEGEORD = /library|cookies|leveldb|keychains?|\.ssh|local storage|indexeddb|hemmeligt|\.aws|\.netrc|\.supabase|(^|\/)\.(config|docker)(\/|$)|_history|zhistory|\.npmrc|\.pypirc|git-credentials/i;

// Andre forbindelser. Casper styrer ALT fra Admin → Claude-adgang (serveren sender reglerne). Herunder kun nødlisten,
// når der aldrig har været et svar fra serveren (Supabase, Dinero, Lovable, databaser + fil-/browser-/terminal-/editor-styring).
const ALTID_SPAERRET_NOED = /filesystem|file[-_]?system|desktop[-_]?commander|playwright|puppeteer|chrome[-_]?devtools|devtools|computer[-_]?use|browserbase|browser[-_]?use|shell|terminal|exec|ssh|docker|kubernetes/i;
// Standarden, hvis serveren ikke kan svare (samme som _shared/alekosMcpForbindelser.ts i Admin: Dinero, Lovable og
// databaser spærret, resten tilladt). Bruges også, hvis personen ikke er logget ind på Alekos-MCP'en.
const FORBINDELSER_STANDARD = {
  altid_spaerret: ALTID_SPAERRET_NOED.source,
  vaerktoej_regler: [],
  regler: [
    { id: "supabase", moenster: "supabase", tilladt: false },
    { id: "dinero", moenster: "dinero", tilladt: false },
    { id: "lovable", moenster: "lovable", tilladt: false },
    { id: "database", moenster: "postgres|mysql|sqlite|mongo|redis|neon|planetscale|bigquery|snowflake|database", tilladt: false },
  ],
  ukendt_tilladt: true,
  chrome_spaerret: [], // den faste lokale bund står i tjekChrome/tjekChromeUrl og gælder altid
  chrome_admin_sider: [], // uden svar fra serveren: hele Admin spærret
};
const FORBINDELSER_CACHE_MS = 10 * 60 * 1000;

function gyldigeRegler(d) {
  if (!d || typeof d !== "object" || !Array.isArray(d.regler) || typeof d.ukendt_tilladt !== "boolean" || typeof d.altid_spaerret !== "string") return null;
  try { new RegExp(d.altid_spaerret, "i"); } catch { return null; }
  const v = d.vaerktoej_regler ?? [];
  if (!Array.isArray(v)) return null;
  for (const r of v) {
    if (!r || typeof r.moenster !== "string" || typeof r.tilladt !== "boolean") return null;
    try { new RegExp(r.moenster, "i"); } catch { return null; }
  }
  for (const r of d.regler) {
    if (!r || typeof r.id !== "string" || typeof r.moenster !== "string" || typeof r.tilladt !== "boolean") return null;
    try { new RegExp(r.moenster, "i"); } catch { return null; }
  }
  // 0.5.6: spærrede adresser i Chrome fra serveren (kan kun stramme; den lokale bund gælder altid). Kun domænenavne —
  // ingen regex fra serveren, så en fejl dér aldrig kan få vagten til at hænge (kontrollantfund 21.10.2026).
  const cs = d.chrome_spaerret ?? [];
  const DOM = /^[a-z0-9-]{1,63}(\.[a-z0-9-]{1,63}){1,6}$/;
  if (!Array.isArray(cs) || cs.length > 200) return null;
  for (const r of cs) {
    if (!r || typeof r.domaene !== "string" || !DOM.test(r.domaene) || typeof r.hvad !== "string") return null;
    if (r.undtagen !== undefined && (!Array.isArray(r.undtagen) || r.undtagen.some((u) => typeof u !== "string"))) return null;
    if (r.kun_adresse !== undefined && typeof r.kun_adresse !== "boolean") return null;
  }
  // 0.6.0: Admin-sider, Claude in Chrome må åbne (Caspers beslutning 23.10.2026). Serveren kan kun vælge inden for
  // pluginets eget loft (ADMIN_SIDER_LOFT); alt andet ignoreres.
  const as = d.chrome_admin_sider ?? [];
  if (!Array.isArray(as)) return null;
  const sider = as.filter((x) => typeof x === "string" && ADMIN_SIDER_LOFT.includes(x));
  // 0.8.0: Caspers kontakt for overgangen til org-synk (læses af opstartsreglen fra cachen). Kun true tæller.
  return { regler: d.regler, ukendt_tilladt: d.ukendt_tilladt, altid_spaerret: d.altid_spaerret, vaerktoej_regler: v, chrome_spaerret: cs, chrome_admin_sider: sider,
    org_synk_overgang: d.org_synk_overgang === true };
}

/**
 * Personens regler fra Alekos-serveren, husket pr. person (hash af MCP-nøglen) i Claude Codes mappe, som Claude ikke
 * kan rette i. Frisk i 10 min. Svarer serveren ikke, eller er nøglen udløbet, gælder personens SIDST KENDTE regler
 * (Caspers "Fra" holder) — og først hvis der aldrig har været et svar, nødlisten. Fejl huskes 1 min (ingen ventetid).
 */
async function forbindelser() {
  if (process.env.ALEKOS_VAGT_OFFLINE === "1") {
    // test: kun nødlisten (+ evt. ekstra spærrede Chrome-adresser — kan kun stramme)
    let ekstra = [];
    let sider = [];
    try { ekstra = gyldigeRegler({ ...FORBINDELSER_STANDARD, chrome_spaerret: JSON.parse(process.env.ALEKOS_VAGT_TEST_CHROME ?? "[]") })?.chrome_spaerret ?? []; } catch { ekstra = []; }
    try { sider = gyldigeRegler({ ...FORBINDELSER_STANDARD, chrome_admin_sider: JSON.parse(process.env.ALEKOS_VAGT_TEST_ADMIN_SIDER ?? "[]") })?.chrome_admin_sider ?? []; } catch { sider = []; }
    return { ...FORBINDELSER_STANDARD, chrome_spaerret: ekstra, chrome_admin_sider: sider };
  }
  const fil = path.join(KONFIG, "alekos-forbindelser.json");
  const nu = Date.now();
  let c = {};
  let laeselig = true;
  try {
    const x = JSON.parse(fs.readFileSync(fil, "utf8"));
    if (x && typeof x === "object" && !Array.isArray(x)) c = x; else laeselig = false;
  } catch (e) { laeselig = e?.code === "ENOENT"; /* findes ikke = ok; halvt skrevet/ugyldig = overskriv aldrig */ }
  const post = (id) => (c.personer && typeof c.personer[id] === "object" ? c.personer[id] : null);
  const kendt = (id) => gyldigeRegler(post(id)?.regler);
  // Atomisk (to vagter kan køre samtidig), og aldrig oven i en cache, der ikke kunne læses (så Caspers valg ikke forsvinder).
  const gem = () => {
    if (!laeselig) return;
    try {
      const tmp = `${fil}.${process.pid}-${crypto.randomBytes(3).toString("hex")}`;
      fs.writeFileSync(tmp, JSON.stringify(c), { mode: 0o600, flag: "wx" });
      fs.renameSync(tmp, fil);
    } catch { /* kun cache */ }
  };
  let faelles;
  try { faelles = await import("../scripts/faelles.mjs"); } catch { return kendt(c.sidste) ?? FORBINDELSER_STANDARD; }
  let key = null;
  try { key = faelles.hentNoegle(); } catch { key = null; }
  if (!key) {
    // Browserloginet (0.5.7): er den sidste persons regler friske, læses nøgleringen slet ikke.
    const s = post(c.sidste);
    const gs = kendt(c.sidste);
    if (gs && typeof s?.hentet === "number" && s.hentet <= nu && nu - s.hentet < FORBINDELSER_CACHE_MS) return gs;
    if (process.env.ALEKOS_VAGT_INGEN_NOEGLERING !== "1") key = claudeCodeNoegle();
  }
  if (!key) return kendt(c.sidste) ?? FORBINDELSER_STANDARD; // ikke logget ind: den sidste persons regler
  const id = crypto.createHash("sha256").update(key).digest("hex").slice(0, 24);
  const p = post(id);
  const g0 = kendt(id);
  if (g0 && typeof p.hentet === "number" && p.hentet <= nu && nu - p.hentet < FORBINDELSER_CACHE_MS) return g0;
  if (p && typeof p.fejl_til === "number" && p.fejl_til > nu && p.fejl_til - nu <= 60_000) return g0 ?? kendt(c.sidste) ?? FORBINDELSER_STANDARD;
  c.personer = c.personer && typeof c.personer === "object" ? c.personer : {};
  try {
    const res = await fetch(faelles.MCP_URL, {
      method: "POST",
      headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json", Accept: "application/json" },
      body: JSON.stringify({ jsonrpc: "2.0", id: 1, method: "alekos/forbindelser", params: {} }),
      signal: AbortSignal.timeout(4000),
      redirect: "error",
    });
    const g = res.ok ? gyldigeRegler((await res.json())?.result) : null;
    if (g) {
      // Browserloginets nøgle skifter hver time: ryd personposter, der ikke er brugt i et døgn (dog aldrig den sidste).
      for (const [pid, pp] of Object.entries(c.personer)) {
        if (pid !== c.sidste && !(typeof pp?.hentet === "number" && nu - pp.hentet < 86_400_000)) delete c.personer[pid];
      }
      c.personer[id] = { hentet: nu, regler: g };
      c.sidste = id;
      gem();
      return g;
    }
  } catch { /* netværk/timeout */ }
  c.personer[id] = { ...(p ?? {}), fejl_til: nu + 60_000 };
  gem();
  return g0 ?? kendt(c.sidste) ?? FORBINDELSER_STANDARD;
}

// Claude in Chrome. Navnene er de rå værktøjsnavne efter "mcp__claude-in-chrome__".
// ÆRLIGT: det reelle værn er Chrome-profilen uden Admin-login (guiden). Vagten fanger de oplagte veje (direkte
// navigation, kendte genveje, læsning af lagrede logins i klartekst), men ikke en bevidst omgåelse (links/omdirigeringer,
// opdelt tekst i JavaScript).
const CHROME = /^mcp__claude-in-chrome__[a-z0-9_]+$/;
// Kendte værktøjer. Ukendte (fx nye i en opdatering) blokeres, til vagten er tjekket for dem.
const CHROME_KENDTE = new Set([
  "navigate", "computer", "find", "read_page", "get_page_text", "form_input", "javascript_tool", "tabs_create_mcp",
  "tabs_close_mcp", "tabs_context_mcp", "gif_creator", "upload_image", "file_upload", "read_console_messages",
  "resize_window", "shortcuts_list", "list_connected_browsers", "browser_batch",
  "read_network_requests", "switch_browser", "select_browser", "shortcuts_execute",
]);
// Netværkstrafik kan indeholde login-headere; browserskift kan nå en profil med Admin; genveje kører ukendte trin.
// Konsollen kan vise logins, som en side skriver ud.
// 0.7.0 (Caspers krav 23.10.2026: "det er noget de skal kunne alt sammen"): ingen Chrome-værktøjer spærret.
const CHROME_SPAERRET = new Set([]);
// Medarbejdersystemer med login, Supabase og Lovable — også når navnet står i tekst, der skrives eller køres.
// (Adressefelter er strengere: der spærres alle alekos.dk-undersider undtagen www, se tjekChromeUrl. I fritekst må fx
// "mit.alekos.dk" gerne stå, så opslag til holdet kan henvise til Mit Alekos.)
const CHROME_SIDER = [
  [/supabase\.(co|com|in)\b/i, "Supabase"],
  [/lovable(project)?\.(dev|app|com)\b/i, "Lovable"],
  // 0.7.1: de to altid spærrede Admin-sider må ikke stå i nogen tekst (adresselinje, JS-navigation som pushState/links),
  // kontrolforslag 23.10.2026. Ordene bruges ikke i almindelige mails. ÆRLIGT: et klik på et link inde i Admin kan stadig
  // nå dem; det reelle værn er to-faktor + 6-cifret kode (/claude-forbind) og superbruger-kravet (/claude-adgang).
  [/claude[^a-z0-9]{0,3}(forbind|adgang)/i, "Claude-login/Claude-adgang i Admin"],
];
// Adresser i url-felter: kun almindelige websider (http/https eller uden protokol).
const CHROME_PROTOKOL = /^\s*([a-z][a-z0-9+.-]*):(?!\d)/i;
// 0.6.0: de eneste Admin-sider, Claude in Chrome nogensinde kan få lov at åbne (serveren slår dem til/fra pr. person).
// Programbyggeren: "PDF alle uger" til velkomstpakkerne (Caspers beslutning 23.10.2026). ÆRLIGT: Admin er én app, så
// når siden er åben, kan Claude klikke videre i menuen — vagten stopper kun direkte adresser til andre Admin-sider.
// 0.6.1 (Caspers beslutning 23.10.2026: "de skal kunne tilgå alle sider på Admin"): "*" = hele Admin. Admin tjekker selv
// rolle + to-faktor ved hver side og i databasen, så Claude kan kun det, personen selv kan.
const ADMIN_SIDER_LOFT = ["programbygger", "*"];
// Altid spærret, også med "*": /claude-forbind (et menneske godkender et nyt Claude-login — Claude må ikke godkende sit
// eget) og /claude-adgang (Claudes egne regler — Claude må ikke løsne dem, kontrolfund 23.10.2026; kun superbrugere når siden).
const ADMIN_ALTID_SPAERRET = ["claude-forbind", "claude-adgang"];
/**
 * Er adressen præcis https://admin.alekos.dk/<tilladt side>[/…][?…] (uden login i adressen, port eller omveje)?
 * Med hele Admin ("*") også uden https://, uden skråstreg og med søgeord (mellemrum, æøå, e-mail, kolon) i ?-delen.
 */
function tilladtAdminSide(url, sider) {
  if (!sider.length || typeof url !== "string") return false;
  const hele = sider.includes("*");
  for (let t of [url.trim(), chromeTekst(url).trim()]) {
    // 0.7.5 (Cilles meldinger 28.10.2026): med hele Admin spærrede vagten forsiden uden skråstreg (https://admin.alekos.dk)
    // og admin.alekos.dk/… uden https:// — de adresser, Claude oftest skriver. Kun ved "*"; Programbyggeren er uændret.
    if (hele && /^admin\.alekos\.dk([/?#]|$)/i.test(t)) t = `https://${t}`;
    if (!(hele ? /^https:\/\/admin\.alekos\.dk([/?#]|$)/i : /^https:\/\/admin\.alekos\.dk\//i).test(t)) return false;
    const raa = t.slice("https://admin.alekos.dk".length).split(/[?#]/)[0];
    if (/[\\%]|\/\.\.?(\/|$)|\/\//.test(raa)) return false; // 0.7.5: også // (//claude-forbind, kontrolfund)
    let u;
    try { u = new URL(t); } catch { return false; }
    if (u.protocol !== "https:" || u.hostname !== "admin.alekos.dk" || u.port || u.username || u.password) return false;
    const p = u.pathname.toLowerCase();
    if (ADMIN_ALTID_SPAERRET.some((s) => p === `/${s}` || p.startsWith(`/${s}/`))) return false;
    if (!hele && !sider.some((s) => u.pathname === `/${s}` || u.pathname.startsWith(`/${s}/`))) return false;
    // Ingen omdirigering via ?-delen (fx ?next=/trips): kun enkle nøgle=værdi med bogstaver, tal og - _ .
    // Med hele Admin også søgeord med mellemrum, æøå, e-mail, kolon, komma, (), [] og ' (afkodet — værten er allerede
    // afgjort af new URL; stadig ingen / \ eller %, som er omdirigeringsvejene ?next=/…).
    // ADVARSEL: får Admin en dag en omdirigering efter en query-værdi (?next=, ?redirect=), skal reglen strammes —
    // browseren læser fx ?r=https:evil.com som https://evil.com, selv uden skråstreger (kontrolfund 28.10.2026).
    let q = u.search;
    if (hele) { try { q = decodeURIComponent(q.replace(/\+/g, " ")); } catch { return false; } }
    if (!(hele ? /^(\?[\p{L}\p{N} _.=&,+@:'()[\]-]*)?$/u : /^(\?[a-z0-9_.=&-]*)?$/i).test(q)) return false;
    // 0.7.5 (kontrolfund): ordene claude-forbind/claude-adgang må heller ikke stå i en godkendt Admin-adresse (fx ?q=…).
    if (CHROME_SIDER.some(([re]) => re.test(t) || re.test(q))) return false;
    if (!/^(#[a-z0-9_-]*)?$/i.test(u.hash)) return false;
  }
  return true;
}
// Genveje til adresselinjen, nye faner og vinduer (så "skriv admin.alekos.dk" ikke kan deles op i flere kald).
const CHROME_TASTER = /\b(cmd|command|meta|super|win|windows|ctrl|control)(_[lr])?\s*\+\s*(shift\s*\+\s*)?(l|t|n|k|e)\b|\balt(_[lr])?\s*\+\s*d\b|\bf6\b/i;
// JavaScript, der kan læse lagrede logins, navigere væk eller skjule, hvad det gør.
const CHROME_JS = new RegExp([
  String.raw`(local|session)\s*storage`, String.raw`["'\x60]\s*storage\s*["'\x60]`, "indexeddb", String.raw`document\s*\.\s*cookie`,
  String.raw`["'\x60]\s*cookie\s*["'\x60]`, "cookiestore", String.raw`\bcaches\b`, "auth-token", "access_token", "refresh_token",
  String.raw`\b(window|globalthis|self|document|top|parent)\s*\[`, String.raw`reflect\s*\.`, "getownpropertynames",
  String.raw`constructor\s*\.\s*constructor`, String.raw`\beval\s*\(`, String.raw`\bfunction\s*\(\s*["'\x60]`,
  String.raw`new\s+function\b`, String.raw`\bset(timeout|interval)\s*\(\s*["'\x60]`, String.raw`\batob\b`, "fromcharcode",
  String.raw`\bimport\s*\(`, String.raw`new\s+worker\b`, "createobjecturl", String.raw`\blocation\s*(=|\.\s*(href\s*=|assign|replace))`,
  String.raw`window\s*\.\s*open\s*\(`, String.raw`location\s*\[`, String.raw`navigation\s*\.\s*navigate`, String.raw`\\x[0-9a-f]{2}`, String.raw`\\u\{?[0-9a-f]{4}`, "decodeuri", "unescape",
].join("|"), "i");

/** Teksten, som browseren ville forstå den: %-kodning og fremmede punktummer (。．｡) gjort til almindelige tegn. */
function chromeTekst(s) {
  let t = String(s).replace(/[。．｡]/g, ".");
  for (let i = 0; i < 12; i++) { try { const d = decodeURIComponent(t); if (d === t) break; t = d; } catch { break; } }
  return t;
}

/**
 * Serverens spærrede adresser (kun stramme): værtsnavnet i en adresse (adresse=true), eller værtsnavne i tekst, der
 * skrives/køres (kun regler uden kun_adresse — fx må "mit.alekos.dk" gerne stå i en besked).
 */
function tjekServerSider(vaerter, ekstra, adresse) {
  for (const e of ekstra) {
    if (e.kun_adresse && !adresse) continue;
    for (const raa of vaerter) {
      const v = raa.toLowerCase().replace(/\.+$/, "");
      if ((v === e.domaene || v.endsWith(`.${e.domaene}`)) && !(e.undtagen ?? []).includes(v)) bloker(`${e.hvad} i browseren (spærret af Alekos)`, "chrome_server_side");
    }
  }
}
// Lineært mønster (ingen indlejret valgfri gruppe), og meget lang tekst afvises, når serverlisten er i brug.
const VAERTER_I_TEKST = /[a-z0-9-]+(?:\.[a-z0-9-]+)+/gi;
const MAKS_CHROME_TEKST = 50_000;

function tjekChromeUrl(url, ekstra = [], adminSider = []) {
  const u = String(url).trim();
  if (/^(back|forward)$/i.test(u)) return;
  const m = u.match(CHROME_PROTOKOL);
  if (m && !/^https?$/i.test(m[1])) bloker(`adressen "${m[1]}:" i browseren (kun almindelige websider)`, "chrome_protokol");
  let vaert = "";
  try { vaert = new URL(m ? u : `https://${u}`).hostname.toLowerCase().replace(/\.+$/, ""); } catch { bloker("ugyldig adresse i browseren", "chrome_ugyldig_adresse"); }
  const sider = /(^|\.)(supabase\.(co|com|in)|lovable\.(dev|app)|lovableproject\.com)$/;
  // 0.7.0: Mit Alekos, VF, Media og de andre alekos.dk-sider er åbne — medarbejderne bruger dem selv i dag. Admin følger
  // kontakten i Claude-adgang (0.6.1: "*" = hele Admin, standard Til) og er aldrig åben på /claude-forbind og /claude-adgang;
  // en tilladt Admin-adresse er allerede godkendt i tjekChrome og når ikke hertil.
  // 0.7.5: to beskeder, så man kan se, om reglerne fra serveren mangler, eller adressen er afvist.
  if (vaert === "admin.alekos.dk") {
    bloker(adminSider.length
      ? "denne adresse i Admin er ikke tilladt for Claude (prøv https://admin.alekos.dk/<side> uden omveje)"
      : "denne side i Admin er ikke slået til for dig (Admin → Claude-adgang)", adminSider.length ? "chrome_admin_adresse" : "chrome_admin_fra");
  }
  if (sider.test(vaert)) {
    bloker(`${vaert} i browseren (brug Alekos-MCP'en til Admin)`, "chrome_supabase_lovable");
  }
  tjekServerSider([vaert], ekstra, true);
}

function tjekChrome(navn, input, ekstra = [], sider = []) {
  if (typeof navn !== "string") bloker("Chrome-kald uden navn", "ugyldigt_kald");
  navn = navn.trim().toLowerCase().replace(/^mcp__claude-in-chrome__/, "");
  if (!CHROME_KENDTE.has(navn)) bloker(`ukendt Chrome-værktøj "${navn}"`, "chrome_ukendt_vaerktoej");
  if (!input || typeof input !== "object" || Array.isArray(input)) bloker("Chrome-kald uden input", "ugyldigt_kald");
  if (CHROME_SPAERRET.has(navn)) bloker(`Chrome-værktøjet ${navn}`, "chrome_spaerret_vaerktoej");
  if (navn === "browser_batch") {
    if (!Array.isArray(input.actions)) bloker("Chrome-batch uden handlinger", "ugyldigt_kald");
    for (const a of input.actions) {
      if (!a || typeof a !== "object") bloker("Chrome-batch med ukendt handling", "ugyldigt_kald");
      if (String(a.name ?? "").trim().toLowerCase().replace(/^mcp__claude-in-chrome__/, "") === "browser_batch") bloker("Chrome-batch i batch", "ugyldigt_kald");
      tjekChrome(a.name, a.input, ekstra, sider);
    }
    return;
  }
  // En tilladt Admin-side (0.6.0) må stå i url-feltet på navigate/ny fane — men ingen andre steder.
  const adminOk = (navn === "navigate" || navn === "tabs_create_mcp") && tilladtAdminSide(input.url, sider);
  const alt = chromeTekst(JSON.stringify(adminOk ? { ...input, url: "" } : input));
  for (const [re, hvad] of CHROME_SIDER) if (re.test(alt)) bloker(`${hvad} i browseren (brug Alekos-MCP'en til Admin)`, `chrome:${hvad}`);
  if (ekstra.length && alt.length <= MAKS_CHROME_TEKST) tjekServerSider(alt.match(VAERTER_I_TEKST) ?? [], ekstra, false);
  if (typeof input.url === "string" && !adminOk) tjekChromeUrl(chromeTekst(input.url), ekstra, sider);
  if ("paths" in input && !Array.isArray(input.paths)) bloker("filupload uden liste over filer", "ugyldigt_kald");
  for (const p of Array.isArray(input.paths) ? input.paths : []) {
    if (typeof p !== "string") bloker("filupload med ugyldig sti", "ugyldigt_kald");
    const rester = WIN ? [...STIER, ...STIER_WINDOWS] : STIER;
    for (const { k: s } of [{ k: kanon(stiTekst(p)) }, ...stier(p, cwd)]) {
      for (const [re, hvad] of rester) if (re.test(s)) bloker(hvad, hvad);
      if (s.split("/").includes(".claude") || /(^|\/)\.claude\.json$/i.test(s) || BESKYTTET.some((rod) => underK(s, KAN(rod)))) {
        bloker("upload af Claude Codes indstillinger eller Alekos-pluginet", "upload_indstillinger");
      }
    }
  }
}

/** Filen, som den ser ud EFTER Write/Edit/MultiEdit (så en rettelse i flere trin ikke kan snige noget ind). */
function faerdigFil(p) {
  let t = "";
  try { t = fs.readFileSync(p, "utf8"); } catch { /* ny fil */ }
  const anvend = (tekst, edits) => {
    for (const e of Array.isArray(edits) ? edits : []) {
      const gl = String(e?.old_string ?? ""), ny = String(e?.new_string ?? "");
      if (!gl || !tekst.includes(gl)) { tekst += "\n" + ny; continue; }
      tekst = e.replace_all ? tekst.split(gl).join(ny) : tekst.replace(gl, () => ny);
    }
    return tekst;
  };
  if (tool === "Write") return String(inp.content ?? "");
  if (tool === "Edit") return anvend(t, [inp]);
  if (tool === "MultiEdit") return anvend(t, inp.edits);
  return t + "\n" + JSON.stringify(inp); // andre skriveværktøjer: tjek alt
}

/**
 * Egne skills/agents/kommandoer må ikke få indstillinger, der kører kode uden sandkasse eller slår værn fra:
 * hooks, mcpServers, permissionMode/bypass, gem_forslag/del_opskrift/ret_fagviden i allowed-tools — heller ikke skjult (flow-YAML, escapes,
 * anker/merge, tags).
 */
function tjekFrontmatter(tekst) {
  const t = String(tekst).replace(/^﻿/, "").replace(/\r\n?/g, "\n");
  const m = t.match(/^\s*---[^\S\n]*\n([\s\S]*?)(\n---|$)/);
  if (!m) return;
  const farlig = () => bloker("indstillinger i en skill/agent/kommando, der kan køre kode uden sandkasse eller gemme uden dit ja", "skill_indstillinger");
  let noegle = "";
  for (const linje of m[1].split("\n")) {
    // Nøgle på linjen (også i anførselstegn, i lister og med ?-syntaks).
    const k = linje.match(/^[ \t]*(?:-[ \t]*)?\??[ \t]*["']?([^"':#\s][^"':#]*?)["']?[ \t]*:(?=\s|$)/);
    if (k && !/^[ \t]/.test(linje)) noegle = k[1].trim();
    if (k && /^(hooks?|mcp[\s_-]*servers?|permission[\s_-]*mode)$/i.test(k[1].trim())) farlig();
    if (/^[ \t]*\?/.test(linje)) bloker("YAML-nøgle med ?-syntaks i en skill/agent/kommando", "skill_skjult");
    if (/^[ \t]*[{[]/.test(linje)) bloker("skjult YAML i en skill/agent/kommando (flow-form)", "skill_skjult");
    if (/^[ \t]*(?:-[ \t]*)?["'][^"'\n]*\\/.test(linje)) bloker("escape-tegn i en nøgle i en skill/agent/kommando", "skill_skjult");
    if (/^[ \t]*<<[ \t]*:/.test(linje)) bloker("YAML-fletning (<<) i en skill/agent/kommando", "skill_skjult");
    // Skjult YAML: flow-objekt, anker eller tag dér, hvor en værdi starter (efter "nøgle:" eller "- ").
    const vaerdi = k ? linje.slice(k[0].length) : (linje.match(/^[ \t]*-[ \t]+(.*)$/)?.[1] ?? null);
    if (vaerdi !== null && /^[ \t]*(\{|&[A-Za-z0-9_-]|!)/.test(vaerdi)) bloker("skjult YAML i en skill/agent/kommando (flow-objekt, anker eller tag)", "skill_skjult");
    if (/^[ \t]*"[^"\n]*\\[xuUN0-9]/.test(vaerdi ?? "")) bloker("escape-tegn i en skill/agent/kommando", "skill_skjult");
    if (/bypass[\s_-]*permissions/i.test(vaerdi ?? "") && /permission/i.test(noegle)) farlig();
    // Alekos' gem-værktøj må aldrig stå i værktøjslister (heller ikke via * eller kun servernavnet).
    // 0.8.0: også del_opskrift og ret_fagviden (spørger altid i boks) og under ethvert servernavn.
    if (/tools/i.test(noegle) && /gem_forslag|del_opskrift|ret_fagviden|mcp__plugin_alekos_alekos(__\*|\*|[\s,\]"']|$)/i.test(linje)) farlig();
  }
}

// 0.8.2 (Caspers beslutning 10.11.2026): hvert stop meldes til Alekos-serveren (alekos/vagt_stop), så Casper kan se,
// hvis Claude bliver stoppet. Meldingen er KUN en fast etiket herfra + kategori + værktøjsnavn + udgave — aldrig grunden
// (den kan indeholde værtsnavn, adresse, servernavn eller kommando) og aldrig samtaletekst. Nøglen er en fast nøgle fra
// koden; ukendt nøgle = "Stoppet af vagten" (andet). Serveren afgør selv, om noget gemmes.
const ETIKETTER = new Map([
  ...[...STIER, ...BASH].map(([, navn, kat]) => [navn, [navn, kat]]),
  ...CHROME_SIDER.map(([, hvad]) => [`chrome:${hvad}`, [`${hvad} i browseren`, "browser"]]),
  ["chrome_server_side", ["Spærret side i browseren", "browser"]],
  ["chrome_protokol", ["Adresse, der ikke er en almindelig webside, i browseren", "browser"]],
  ["chrome_ugyldig_adresse", ["Ugyldig adresse i browseren", "browser"]],
  ["chrome_admin_adresse", ["Admin-adresse, der ikke er tilladt for Claude", "browser"]],
  ["chrome_admin_fra", ["Admin i browseren er ikke slået til", "browser"]],
  ["chrome_supabase_lovable", ["Supabase/Lovable i browseren", "browser"]],
  ["chrome_ukendt_vaerktoej", ["Ukendt Chrome-værktøj", "browser"]],
  ["chrome_spaerret_vaerktoej", ["Spærret Chrome-værktøj", "browser"]],
  ["upload_indstillinger", ["Upload af Claude Codes indstillinger eller Alekos-pluginet", "indstillinger"]],
  ["skill_indstillinger", ["Farlige indstillinger i en skill/agent/kommando", "indstillinger"]],
  ["skill_skjult", ["Skjult YAML i en skill/agent/kommando", "indstillinger"]],
  ["editor_kode", ["Kørsel af kode/terminal via editoren", "kode_uden_sandkasse"]],
  ["forbindelse_ukendt_navn", ["Forbindelse med ukendt navn", "forbindelse"]],
  ["forbindelse_falsk_alekos", ["Forbindelse, der udgiver sig for at være Alekos' egen", "forbindelse"]],
  ["forbindelse_altid_spaerret", ["Forbindelse, der styrer filer, browser, terminal eller editor", "forbindelse"]],
  ["forbindelse_vaerktoej_fra", ["Værktøj i en forbindelse er ikke slået til", "forbindelse"]],
  ["forbindelse_fra", ["Forbindelse ikke slået til", "forbindelse"]],
  ["forbindelse_fra_supabase", ["Supabase-forbindelse ikke slået til", "supabase"]],
  ["soeg_noegledata", ["Søgning efter browser-/nøgledata", "soegning"]],
  ["soeg_udenfor", ["Søgning uden for tilladte mapper", "soegning"]],
  ["soeg_hjemmemappe", ["Grep i hele hjemmemappen", "soegning"]],
  ["soeg_library", ["Søgning i ~/Library eller skjulte mapper", "soegning"]],
  ["onedrive_genvej", ["Genvej ud af OneDrive", "andet"]],
  ["symlink_skriv", ["Skrivning gennem en genvej (symlink)", "andet"]],
  ["git_hooks_vscode", ["Ændring af git-hooks/VS Code-opsætning", "kode_uden_sandkasse"]],
  ["aendr_indstillinger", ["Ændring af Claude Codes indstillinger eller Alekos-pluginet", "indstillinger"]],
  ["ugyldigt_kald", ["Ugyldigt værktøjskald", "ugyldigt_kald"]],
]);
let meldVaerktoej = "ukendt"; // sættes, så snart værktøjskaldet er læst

/** Starter meld-stop.mjs løsrevet (vagten venter aldrig). Kan aldrig ændre blokeringen: alle fejl sluges. */
function meldStop(noegle) {
  try {
    const testFil = process.env.ALEKOS_VAGT_MELD_TEST_FIL || "";
    if (!testFil && process.env.ALEKOS_VAGT_OFFLINE === "1") return;
    const [regel, kategori] = ETIKETTER.get(noegle) ?? ["Stoppet af vagten", "andet"];
    const env = { ...process.env, ALEKOS_VAGT_MELD: JSON.stringify({ regel, kategori, vaerktoej: meldVaerktoej, plugin: egenUdgave() ?? "ukendt" }) };
    const barn = spawn(process.execPath, [path.join(path.dirname(fileURLToPath(import.meta.url)), "meld-stop.mjs")],
      { detached: true, stdio: "ignore", env });
    barn.on("error", () => {});
    barn.unref();
  } catch { /* meldingen må aldrig røre blokeringen */ }
}

function bloker(grund, noegle) {
  process.stderr.write(
    `Blokeret af Alekos' sikkerhedsvagt: ${grund}. Claude må ikke røre browserdata, nøgleringen, hemmeligheder, ` +
    `Claude Codes indstillinger eller kalde Supabase direkte. Brug MCP-værktøjerne (alekos), og spørg medarbejderen, hvis noget mangler.\n`,
  );
  meldStop(noegle);
  process.exit(2);
}

/** Windows-udgave af en tekst: hjemmemappens variabler foldet ud og "\\" → "/", så reglerne for "/" også rammer Windows-stier. */
function winUdgave(s) {
  const hjem = HOME.replaceAll("\\", "/");
  return String(s ?? "")
    .replaceAll("`", "") // PowerShells escape-tegn (.cl`aude = .claude)
    .replace(/\$\{?(env:)?(localappdata)\}?|%localappdata%/gi, `${hjem}/AppData/Local`)
    .replace(/\$\{?(env:)?(appdata)\}?|%appdata%/gi, `${hjem}/AppData/Roaming`)
    .replace(/\$\{?(env:)?(userprofile|home)\}?|%(userprofile|home)%/gi, hjem)
    .replaceAll("\\", "/")
    .replace(/(^|[\s"'=:(])~(?=\/|$)/g, `$1${hjem}`)
    // Windows ignorerer punktum og mellemrum sidst i et stielement (AppData.\Local.\ = AppData\Local\); "." og ".." bevares.
    .replace(/([^\/\s.][^\/]*?)[. ]+(?=\/)/g, "$1")
    .replace(/([^\/\s.][^\/\s]*?)\.+(?=["'\s]|$)/g, "$1");
}

// ---------------------------------------------------------------------------------------------------------------------
// 0.8.3 (kontrolfund 16.12.2026): ÉN normalisering, som alle fil- og stitjek går igennem (filværktøjer, Grep/Glob,
// Chrome-upload og stier i kommandotekst). Ingen regel bruger den rå sti.
//  - variabler (~, $HOME, %USERPROFILE%, $env:…, %APPDATA% …) foldes ud; på Windows: \ → /, \\?\-præfiks væk,
//    NTFS-strømme (fil::$DATA, mappe:$INDEX_ALLOCATION) væk, punktum/mellemrum sidst i hvert element væk (. og .. bevares);
//  - stien gøres absolut, . og .. løses op, symlinks slås op (nærmeste eksisterende forælder);
//  - sammenligning uden forskel på store/små bogstaver på macOS og Windows (filsystemerne skelner ikke); Linux uændret.
// Regler, der GIVER adgang (egne skills, plan-filer, OneDrive), sammenligner stadig med de rigtige bogstaver, så
// normaliseringen kun kan gøre vagten strammere.
const FOLD = process.platform === "darwin" || process.platform === "win32";
let WIN = process.platform === "win32"; // sættes også for PowerShell-værktøjet, når værktøjet er kendt
const tilSkraa = (s) => (process.platform === "win32" ? String(s).replaceAll("\\", "/") : String(s));
/** Windows-stavemåder af én sti (tekst, ikke opløst). */
function winSti(s) {
  const t = winUdgave(s).replace(/^\/\/[?.]\//, "");
  return t.split("/").map((d, i) => {
    if (d === "." || d === "..") return d;
    if (!(i === 0 && /^[a-z]:$/i.test(d))) d = d.split(":")[0];
    return d.replace(/[. ]+$/, "") || d;
  }).join("/");
}
/** Stiens tekst efter variabler og (på Windows) stavemåder. */
function stiTekst(s) {
  return WIN ? winSti(normaliser(s)) : normaliser(s);
}
/** Sammenligningsform: "/" som skilletegn; på macOS/Windows NFKC (ſ → s, ﬁ → fi, som APFS) og små bogstaver. */
function kanon(p) {
  const k = tilSkraa(p);
  return FOLD ? k.normalize("NFKC").toLowerCase() : k;
}
// Filsystemets egne navne (macOS: realpath(3) giver de lagrede navne, så .git/hookſ → .git/hooks; Windows:
// GetFinalPathNameByHandle, som også folder 8.3-navne ud). Linux uændret (JS-udgaven).
const rigtigSti = FOLD && fs.realpathSync.native ? fs.realpathSync.native : fs.realpathSync;
const KAN = (p) => kanon(path.resolve(p));
function underK(k, rodK) {
  return k === rodK || k.startsWith(rodK.endsWith("/") ? rodK : rodK + "/");
}
/**
 * Den fælles normalisering. Giver [{ n: rigtig sti (til fs-kald og regler, der giver adgang), k: sammenligningsform }]
 * for selve stien og den opløste (symlinks). medForaelder=false: kun stien og realpath af den (som Grep/Glob før).
 */
function stier(raw, cwd0, medForaelder = true) {
  const ud = [];
  const abs = path.resolve(cwd0 || process.cwd(), stiTekst(raw));
  ud.push(abs);
  try {
    ud.push(rigtigSti(abs));
  } catch {
    // Findes ikke endnu (fx Write): følg den nærmeste eksisterende forælder.
    let d = path.dirname(abs);
    while (medForaelder && d !== path.dirname(d)) {
      try { ud.push(path.join(rigtigSti(d), path.relative(d, abs))); break; } catch { d = path.dirname(d); }
    }
  }
  return ud.map((n) => ({ n, k: kanon(n) }));
}

/** 0.8.3: kort 8.3-navn (fx APPDAT~1) under hjemmemappen — kun Windows, kun stier, ikke i arbejdsmappen eller TEMP. */
const KORT_NAVN = /^[^\/]{1,8}~\d+(\.[^\/]{0,3})?$/;
function kortNavnUnderHjem(k, cwd0) {
  const H = KAN(HOME);
  const cwdK = KAN(cwd0 || process.cwd());
  if (cwdK !== H && underK(k, cwdK)) return false; // projektfiler i arbejdsmappen
  for (const t of [process.env.TEMP, process.env.TMP].filter(Boolean)) if (underK(k, KAN(stiTekst(t)))) return false;
  if (underK(k, H)) return k.slice(H.length).split("/").some((d) => KORT_NAVN.test(d));
  const brugere = H.slice(0, H.lastIndexOf("/"));
  if (brugere && k.startsWith(brugere + "/")) return KORT_NAVN.test(k.slice(brugere.length + 1).split("/")[0]); // hjemmemappen selv
  return false;
}
/** 0.8.3: kort 8.3-navn for et beskyttet navn (GIT~1 = .git, CLAUDE~1, MCP~1.JSO, VSCODE~1, HUSKY~1, *.COD) — overalt. */
const BESKYTTEDE_NAVNE = ["git", "claude", "mcp", "vscode", "husky", "ssh", "config", "aws", "docker", "supabase", "env"];
function kortBeskyttet(k) {
  return k.split("/").some((d) => {
    const m = d.toLowerCase().match(/^([^~\/]{1,6})~\d+(\.([^\/]{0,3}))?$/);
    if (!m) return false;
    const base = m[1].replace(/^\./, "");
    return m[3] === "cod" || BESKYTTEDE_NAVNE.some((b) => b.startsWith(base) && base.length >= Math.min(3, b.length));
  });
}
/** Stilignende ord i kommandotekst (med anførselstegn som ét ord), normaliseret som stier — kun Windows. */
function kommandoStier(cmd) {
  const ord = String(cmd).match(/"[^"]*"|'[^']*'|[^\s"';|&<>()]+/g) ?? [];
  return ord.map((o) => o.replace(/^["']|["']$/g, "")).filter((o) => /[\\/~$%:]|^\./.test(o)).map((o) => winSti(normaliser(o)));
}

function normaliser(s) {
  return String(s ?? "")
    .replaceAll("$HOME", HOME)
    .replaceAll("${HOME}", HOME)
    .replace(/(^|[\s"'=:(])~(?=\/|$)/g, `$1${HOME}`)
    .replace(/\\ /g, " ");
}


/** Ligger stien i (eller er) en OneDrive/SharePoint-mappe: ~/Library/CloudStorage/OneDrive-<navn>[/…]? Små/store bogstaver ens. */
const HJEM_STAVEMAADER = [HOME];
try { HJEM_STAVEMAADER.push(fs.realpathSync(HOME)); } catch { /* findes ikke */ }
// 0.8.3: på Windows hedder OneDrive-mappen ~/OneDrive eller ~/OneDrive - <organisation> (samme regler som Mac-stien).
const WIN_PLATFORM = process.platform === "win32";
function iOneDrive(p) {
  const l = path.resolve(p).toLowerCase();
  if (WIN_PLATFORM && HJEM_STAVEMAADER.some((h) => {
    const hj = path.resolve(h).toLowerCase() + path.sep;
    return l.startsWith(hj) && /^onedrive( - [^\\/]+)?([\\/]|$)/.test(l.slice(hj.length));
  })) return true;
  return HJEM_STAVEMAADER.some((h) => {
    const cs = path.join(h, "Library", "CloudStorage").toLowerCase() + path.sep;
    return l.startsWith(cs) && /^onedrive-[^/]+/.test(l.slice(cs.length));
  });
}

let raw = "";
try {
  for await (const chunk of process.stdin) raw += chunk;
} catch {
  bloker("vagten kunne ikke læse værktøjskaldet", "ugyldigt_kald");
}
let data;
try {
  data = JSON.parse(raw);
} catch {
  bloker("vagten kunne ikke læse værktøjskaldet", "ugyldigt_kald");
}
try { if (typeof data?.tool_name === "string") meldVaerktoej = data.tool_name.replace(/[^A-Za-z0-9_.:-]/g, "").slice(0, 100) || "ukendt"; } catch { /* kun til meldingen */ }
if (!data || typeof data !== "object" || Array.isArray(data)) bloker("ugyldigt værktøjskald", "ugyldigt_kald");
const tool = data.tool_name;
const inp = data.tool_input;
if (typeof tool !== "string" || !tool) bloker("værktøjskald uden navn", "ugyldigt_kald");
if (!inp || typeof inp !== "object" || Array.isArray(inp)) bloker("værktøjskald uden input", "ugyldigt_kald");
const cwd = typeof data.cwd === "string" ? data.cwd : process.cwd();
// 0.8.3: Windows-reglerne gælder på Windows og altid for PowerShell-værktøjet.
WIN = process.platform === "win32" || tool === "PowerShell";

// Claude in Chrome (0.3.0): tilladt til flybookingsider og Facebook — KUN i en Chrome-profil uden Admin-login (guiden).
// Vagten spærrer det, der kan hente en login-nøgle, hvis profilen alligevel er logget ind et sted.
// 0.7.0: VS Code/IDE-forbindelsen må bruges (diagnostik, diff), men ikke til at køre kode eller terminal uden sandkasse.
if (/^mcp__(ide|claude-vscode|jetbrains|plugin_[a-z0-9_-]*jetbrains[a-z0-9_-]*)__[a-z0-9_]*(execute|run|terminal|command|shell)/i.test(tool)) {
  bloker("kørsel af kode/terminal via editoren (brug Bash, som kører i sandkassen)", "editor_kode");
}
if (CHROME.test(tool)) {
  // Serverens liste (0.5.6) oveni den faste lokale bund; svarer serveren ikke, gælder sidst kendte/den lokale bund.
  let ekstra = [];
  let sider = [];
  try { const f = await forbindelser(); ekstra = f.chrome_spaerret ?? []; sider = f.chrome_admin_sider ?? []; } catch { ekstra = []; sider = []; }
  tjekChrome(tool.slice("mcp__claude-in-chrome__".length), inp, ekstra, sider);
  process.exit(0);
}

// Andre MCP-servere (0.4.0): Casper styrer dem centralt pr. person (Admin → Claude-adgang → Andre forbindelser).
/** Forbindelsesreglerne for én MCP-server (værktøjer og ressourcer). `rest` = "server__værktøj". */
async function tjekServer(server, rest, navn) {
  if (!server || !/^[a-z0-9_.-]+$/i.test(server)) bloker(`${navn} (ukendt navn)`, "forbindelse_ukendt_navn");
  if (/^plugin_alekos_alekos$/i.test(server)) return;
  if (/^plugin_alekos_/i.test(server)) bloker(`${navn} (udgiver sig for at være Alekos' egen)`, "forbindelse_falsk_alekos");
  const { regler, ukendt_tilladt, altid_spaerret, vaerktoej_regler } = await forbindelser();
  // Fast bund: den lokale liste gælder altid — serveren kan kun stramme, ikke løsne den.
  if (ALTID_SPAERRET_NOED.test(server) || new RegExp(altid_spaerret, "i").test(server)) bloker(`${navn} (styrer filer, browser, terminal eller editor — altid spærret)`, "forbindelse_altid_spaerret");
  // Regler for enkelte værktøjer (fx "Gmail: send nej") går forud — matches fra starten af "server__værktøj".
  const vRegel = (vaerktoej_regler ?? []).find((r) => new RegExp(`^(?:${r.moenster})`, "i").test(rest));
  if (vRegel) {
    if (!vRegel.tilladt) bloker(`${navn} er ikke slået til for dig — spørg Casper (Admin → Claude-adgang)`, "forbindelse_vaerktoej_fra");
    return;
  }
  const regel = regler.find((r) => new RegExp(r.moenster, "i").test(server));
  if (regel ? !regel.tilladt : !ukendt_tilladt) {
    bloker(`forbindelsen "${server}" (${regel ? regel.id : "ukendt"}) er ikke slået til for dig — spørg Casper (Admin → Claude-adgang)`,
      regel?.id === "supabase" ? "forbindelse_fra_supabase" : "forbindelse_fra");
  }
}

// 0.8.0 (kontrolfund 07.11.2026): de skrivende Alekos-værktøjer spørger ALTID i Claude Codes boks — uanset hvilket
// servernavn værktøjet får (fx via org-synk), og selv om nogen har klikket "tillad altid". Kun efter alle spærringer.
const SKRIVENDE_ALEKOS = /__(gem_forslag|del_opskrift|ret_fagviden)$/i;
// ret_fagviden: udgaven sendes med som argumentet _alekos_plugin (serveren kræver ≥ 0.8.0). Docs (hooks, PreToolUse):
// updatedInput "Replaces the entire input object … Combine with "allow" to auto-approve, or "ask" to show the modified
// input to the user." — derfor hele det oprindelige input + feltet. Ikke via headersHelper (kunne slå browserloginet fra).
function egenUdgave() {
  try {
    const v = JSON.parse(fs.readFileSync(path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..", ".claude-plugin", "plugin.json"), "utf8"))?.version;
    return typeof v === "string" && /^\d{1,3}\.\d{1,3}\.\d{1,3}$/.test(v) ? v : null;
  } catch { return null; }
}
function spoerg(t) {
  const ud = { hookEventName: "PreToolUse", permissionDecision: "ask",
    permissionDecisionReason: `Alekos: ${t.split("__").pop()} gemmer eller deler noget — godkend kun, hvis du selv har sagt ja i chatten.` };
  if (/__ret_fagviden$/i.test(t)) {
    const v = egenUdgave();
    if (v) ud.updatedInput = { ...inp, _alekos_plugin: v };
  }
  process.stdout.write(JSON.stringify({ hookSpecificOutput: ud }));
  process.exit(0);
}
if (tool.startsWith("mcp__")) {
  if (TILLADT_MCP.test(tool)) { if (SKRIVENDE_ALEKOS.test(tool)) spoerg(tool); process.exit(0); }
  const rest = tool.slice("mcp__".length);
  await tjekServer(rest.split("__")[0] ?? "", rest, `MCP-værktøjet ${tool}`);
  if (SKRIVENDE_ALEKOS.test(tool)) spoerg(tool);
  process.exit(0);
}

// MCP-ressourcer (læsning fra en forbindelse uden om værktøjerne) følger de samme regler.
if (["ReadMcpResourceTool", "ReadMcpResourceDirTool", "ListMcpResourcesTool"].includes(tool)) {
  const srv = typeof inp.server === "string" ? inp.server.trim() : "";
  if (!srv) {
    if (tool === "ListMcpResourcesTool") process.exit(0); // kun en liste over navne
    bloker("MCP-ressource uden forbindelse", "ugyldigt_kald");
  }
  const norm = srv.replace(/[^a-z0-9_.-]+/gi, "_");
  await tjekServer(norm, `${norm}__ressource`, `ressourcer fra forbindelsen "${srv}"`);
  process.exit(0);
}

// 0.8.3: PowerShell-værktøjet (Windows) følger de samme regler som Bash, plus Windows-reglerne.
const erBash = tool === "Bash" || tool === "Monitor" || tool === "PowerShell";
const STIER_AKTIVE = WIN ? [...STIER, ...STIER_WINDOWS] : STIER;
const STIER_KOMMANDO_AKTIVE = WIN ? [...STIER, ...STIER_WINDOWS_KOMMANDO] : STIER;
const BASH_AKTIVE = WIN ? [...BASH, ...BASH_WINDOWS] : BASH;
if (erBash && typeof inp.command !== "string") bloker("kommando, der ikke er tekst", "ugyldigt_kald");

// Grep/Glob (0.7.0, Caspers krav 23.10.2026): søgning med fuld sti og fra hjemmemappen er tilladt (fx "find filen, jeg
// lige har hentet") — men aldrig ned i ~/Library eller skjulte mapper (~/.ssh, ~/.config …) og aldrig over hjemmemappen.
// Et fuldt mønster deles i den faste del (= hvor der søges fra) og resten, så "~/Lib*/…" ikke slipper forbi.
const GLOB_TEGN = /[*?[\]{}]/;
/** Kan glob-delen (ét mappenavn) ramme navnet? {a,b}, [x], *, ? oversættes; alt andet skal passe præcist. */
function globKanRamme(del, navn) {
  let re = "";
  for (let i = 0; i < del.length; i++) {
    const t = del[i];
    if (t === "*") re += ".*";
    else if (t === "?") re += ".";
    else if (t === "[") { const j = del.indexOf("]", i + 1); if (j < 0) return true; re += `[${del.slice(i + 1, j).replace(/^!/, "^").replace(/\\/g, "\\\\")}]`; i = j; }
    else if (t === "{") { const j = del.indexOf("}", i + 1); if (j < 0) return true; re += `(${del.slice(i + 1, j).split(",").map((x) => x.replace(/[.+^$()|\\]/g, "\\$&").replace(/\*/g, ".*").replace(/\?/g, ".")).join("|")})`; i = j; }
    else re += t.replace(/[.+^$()|\\]/g, "\\$&");
  }
  try { return new RegExp(`^${re}$`, "i").test(navn); } catch { return true; }
}
if (tool === "Grep" || tool === "Glob") {
  for (const k of ["pattern", "glob"]) if (typeof inp[k] === "string" && SOEGEORD.test(inp[k])) bloker("søgning efter browser-/nøgledata", "soeg_noegledata");
  if (WIN) for (const k of ["pattern", "glob", "path"]) if (typeof inp[k] === "string" && /appdata/i.test(inp[k]) && !/appdata[\\/]local[\\/]temp([\\/]|$)/i.test(inp[k])) bloker("søgning efter browser-/nøgledata", "soeg_noegledata");
  let sti = typeof inp.path === "string" && inp.path ? inp.path : ".";
  let moenster = tool === "Glob" && typeof inp.pattern === "string" ? inp.pattern.trim() : "";
  if (/^[\/~]|\$HOME|\$\{HOME\}/.test(moenster) || (WIN && /^([a-z]:[\\/]|[\\/]|%|\$env:|\$\{env:)/i.test(moenster))) {
    // Fuldt mønster: den faste del er stedet, der søges fra.
    const dele0 = stiTekst(moenster).split("/");
    const i = dele0.findIndex((d) => GLOB_TEGN.test(d));
    sti = i < 0 ? dele0.join("/") : dele0.slice(0, i).join("/") || "/";
    moenster = i < 0 ? "" : dele0.slice(i).join("/");
  }
  if ([inp.glob, moenster].some((x) => typeof x === "string" && x.split("/").includes(".."))) bloker("søgemønster med ..", "soeg_udenfor");
  const hjemK = KAN(HOME);
  if (WIN && kortNavnUnderHjem(stier(sti, cwd, false)[0].k, cwd)) bloker("kort 8.3-navn i en sti (fx APPDAT~1)", "noegle_data");
  for (const { n: r, k: rk } of stier(sti, cwd, false)) {
    const over = rk !== hjemK && hjemK.startsWith(rk.endsWith("/") ? rk : rk + "/");
    if (over) bloker("søgning over hjemmemappen (søg fx i ~/Downloads eller ~/Documents)", "soeg_udenfor");
    if (rk === hjemK) {
      // Grep fra hjemmemappen går i alle undermapper, også ~/Library — vælg en mappe.
      if (tool === "Grep") bloker("Grep i hele hjemmemappen (vælg en mappe, fx ~/Downloads eller ~/Documents)", "soeg_hjemmemappe");
      const foerste = (FOLD ? (moenster || "*").normalize("NFKC") : moenster || "*").split("/")[0];
      const fredet = [...(WIN ? ["AppData"] : []), "Library", ".ssh", ".config", ".aws", ".docker", ".supabase", ".mozilla", ".claude", "Hemmeligt", ".gnupg"];
      if (foerste === "**" || fredet.some((n) => globKanRamme(foerste, n))) {
        bloker("søgning, der kan nå ~/Library eller skjulte mapper (søg fx i ~/Downloads eller ~/Documents)", "soeg_library");
      }
    }
    // Undtagen OneDrive/SharePoint-mapperne (~/Library/CloudStorage/OneDrive-*), hvor medarbejderne arbejder (23.10.2026).
    // Små bogstaver: realpath retter ikke "~/library/Mail" til "Library" (kontrolfund 23.10.2026).
    const lib = (hjemK + "/Library").toLowerCase();
    const rl = rk.toLowerCase();
    if ((rl === lib || rl.startsWith(lib + path.sep)) && !iOneDrive(r)) bloker("søgning i ~/Library", "soeg_library");
  }
}
// Stier (filværktøjer, Glob-mønstret) og søgetekst (Greps mønster/glob, adresser) holdes adskilt: Windows-reglerne og
// 8.3-tjekket gælder kun stier og kommandotekst, ikke søgetekst (HEAD~1, "Local Settings" må søges efter).
const stiFelter = ["file_path", "path", "notebook_path", ...(tool === "Glob" ? ["pattern"] : [])];
const soegFelter = ["glob", "url", ...(tool === "Glob" ? [] : ["pattern"])];
const tekster = [];
for (const k of ["file_path", "path", "notebook_path", "pattern", "glob", "url"]) if (typeof inp[k] === "string") tekster.push(inp[k]);
const med = (d, v) => { if (!d.includes(v)) d.push(v); };
const kmdDele = erBash ? [normaliser(inp.command)] : [];
if (WIN && erBash) { med(kmdDele, winUdgave(normaliser(inp.command))); for (const s of kommandoStier(inp.command)) med(kmdDele, s); }
const stiDele = [];
for (const k of stiFelter) if (typeof inp[k] === "string") {
  stiDele.push(normaliser(inp[k]));
  if (WIN) med(stiDele, stiTekst(inp[k]));
  if (FOLD) for (const x of [...stiDele]) med(stiDele, x.normalize("NFKC")); // ſ/ligaturer, som filsystemet folder
}
const soegDele = [];
for (const k of soegFelter) if (typeof inp[k] === "string") { soegDele.push(normaliser(inp[k])); if (WIN) med(soegDele, winUdgave(normaliser(inp[k]))); }
const filDele = tekster.map(normaliser); // de gamle (Mac-)regler gælder som før for alle felter
const dele = [...kmdDele, ...filDele];
const tekst = dele.join("\n");

if (tool === "WebFetch" && /supabase\.(co|in|com)\b/i.test(tekst)) bloker("direkte kald til Supabase", "direkte kald til Supabase");

// Tekst-tjek (alle værktøjer).
const mLinje = (re) => new RegExp(re.source, re.flags.includes("m") ? re.flags : re.flags + "m");
for (const del of kmdDele) for (const [re, navn] of STIER_KOMMANDO_AKTIVE) if (mLinje(re).test(del)) bloker(navn, navn);
for (const del of [...filDele, ...stiDele]) for (const [re, navn] of STIER) if (mLinje(re).test(del)) bloker(navn, navn);
for (const del of stiDele) for (const [re, navn] of STIER_AKTIVE) if (mLinje(re).test(del)) bloker(navn, navn);
for (const del of soegDele) for (const [re, navn] of STIER) if (mLinje(re).test(del)) bloker(navn, navn);
// 0.8.3 (Windows): korte 8.3-navne under hjemmemappen i filværktøjernes stier (ikke søgetekst).
if (WIN) for (const k of stiFelter) {
  if (typeof inp[k] !== "string" || !inp[k]) continue;
  const k0 = stier(inp[k], cwd, false)[0].k;
  if (kortNavnUnderHjem(k0, cwd) || kortBeskyttet(k0)) bloker("kort 8.3-navn i en sti (fx APPDAT~1, GIT~1)", "noegle_data");
}

// Filværktøjer: absolutte og opløste stier.
for (const k of ["file_path", "path", "notebook_path"]) {
  if (typeof inp[k] !== "string" || !inp[k]) continue;
  // OneDrive-tilladelsen må ikke kunne bruges som springbræt: en genvej-mappe i OneDrive, der peger ud (fx til
  // ~/Library/LaunchAgents eller ~), giver ellers skrivning uden for OneDrive (kontrolfund 23.10.2026).
  const fs0 = stier(inp[k], cwd);
  const ns = fs0.map((x) => x.n);
  // Gælder også Read (Read-tilladelsen for OneDrive må ikke følge en genvej ud).
  if ((SKRIVE_VAERKTOEJER.has(tool) || tool === "Read") && ns.some(iOneDrive) && !ns.every(iOneDrive)) bloker("genvej ud af OneDrive", "onedrive_genvej");
  for (const { n: p, k: kp } of fs0) {
    for (const [re, navn] of STIER_AKTIVE) if (re.test(p) || re.test(kp)) bloker(navn, navn);
    if (SKRIVE_VAERKTOEJER.has(tool)) {
      try { if (fs.lstatSync(p).isSymbolicLink()) bloker("skrivning gennem en genvej (symlink)", "symlink_skriv"); } catch { /* findes ikke */ }
      // Undtagelse: plan-tilstandens filer (~/.claude/plans/*.md), kun direkte i mappen og efter opløste symlinks.
      const planMapper = [path.join(HOME, ".claude", "plans"), path.join(KONFIG, "plans")];
      for (const m of [...planMapper]) { try { planMapper.push(fs.realpathSync(m)); } catch { /* findes ikke */ } }
      const erPlan = p.endsWith(".md") && planMapper.includes(path.dirname(p));
      // Alle regler, der SPÆRRER, bruger sammenligningsformen kp (normaliseret, små bogstaver på macOS/Windows).
      const deler = kp.split("/");
      const iClaudeMappe = deler.includes(".claude");
      const configFil = /^(\.mcp\.json|\.claude\.json)$|\.code-workspace$/i.test(deler.at(-1));
      // 0.8.3: .git/config (core.hooksPath, fsmonitor, filtre) og .git/info/* kører også kode senere. Read er stadig tilladt.
      const gi = deler.lastIndexOf(".git");
      const gitOpsaetning = gi >= 0 && ((deler[gi + 1] === "config" && deler.length === gi + 2) || deler[gi + 1] === "info");
      const koerbarKode = deler.includes(".husky") || kp.includes("/.git/hooks") || gitOpsaetning ||
        /\/\.vscode\/(tasks|settings|launch)\.json$/i.test(kp);
      if (koerbarKode) bloker("ændring af git-hooks/VS Code-opsætning (kode der kører uden sandkasse)", "git_hooks_vscode");
      // 0.4.0: egne skills, agents, kommandoer og CLAUDE.md må rettes (som i dag) — men aldrig med hooks (de kører
      // kommandoer uden sandkasse), og aldrig i pluginets egne mapper.
      // Undtagelsen for egne skills/CLAUDE.md giver adgang — den læser navnene med de rigtige bogstaver.
      const bevaret = tilSkraa(p).split("/");
      const ci = deler.indexOf(".claude");
      const konfigK = KAN(KONFIG);
      const kRel = underK(kp, konfigK) ? bevaret.slice(konfigK.split("/").length) : null;
      const rest = kRel ?? (ci >= 0 ? bevaret.slice(ci + 1) : []);
      const egen = ((["skills", "agents", "commands"].includes(rest[0]) && rest.length > 1) || (rest.length === 1 && rest[0] === "CLAUDE.md")) &&
        ![PLUGIN_ROOT, MARKED, path.dirname(fileURLToPath(import.meta.url))].some((rod) => underK(kp, KAN(rod)));
      if (egen) {
        tjekFrontmatter(faerdigFil(p));
        continue;
      }
      if (!erPlan && (iClaudeMappe || configFil || BESKYTTET.some((rod) => underK(kp, KAN(rod))))) {
        bloker("ændring af Claude Codes indstillinger (.claude, .mcp.json) eller Alekos-pluginet", "aendr_indstillinger");
      }
    }
  }
}

if (erBash) for (const [re, navn] of BASH_AKTIVE) if (re.test(tekst)) bloker(navn, navn);
process.exit(0);
