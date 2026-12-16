# Alekos i Claude Code

Plugin til Alekos Rejsers kontor. Claude får adgang til Admin via Alekos' egen forbindelse **"alekos"**, med **dit eget
Admin-login og to-faktor** (koden fra appen på din telefon). Claude kan kun det, du selv kan i Admin, og Casper kan stramme det yderligere.
Alle kald logges, og Casper kan fortryde rettelser.

Pluginet opdaterer sig selv. Nye regler, værktøjer og ændret adgang kommer automatisk — du installerer kun én gang.

## 0. Før du starter

- **Casper giver dig adgang** i Admin → Claude-adgang. Uden det får du ingen værktøjer.
- **VS Code med udvidelsen Claude Code**, opdateret (Udvidelser → Claude Code → Opdater).
- **Åbn den mappe, du plejer at arbejde i**, i VS Code (Fil → Åbn mappe), fx `VS Code` i din hjemmemappe — aldrig hele
  hjemmemappen.

"Genstart" betyder i denne vejledning: i VS Code tryk **⌘ + Shift + P**, skriv **Developer: Reload Window** i feltet,
der åbner øverst, og tryk Enter.

## Org-synk (fra 0.8.0)

Når Casper har slået org-synk til i claude.ai, får du pluginet automatisk, når du er logget ind i Claude Code med din
Alekos-konto på claude.ai (Claude Code 2.1.273 eller nyere). Har du den gamle installation (afsnit 1), siger Claude til
dig, når skiftet er klar: skriv `/plugin uninstall alekos@alekos-intern` og genstart. Efter genstarten skal du se
"Alekos-pluginet kører nu via org-synk". Ser du den ikke, så skriv `/plugin install alekos@alekos-intern` og ring til Casper.

## 1. Installation (én gang) — kun indtil org-synk er slået til

1. Skriv i skrivefeltet nederst i Claude Code (der hvor du skriver til Claude), og tryk Enter efter hver linje:
   ```
   /plugin marketplace add Chasing-Destinations-ApS/alekos-claude-plugin
   /plugin install alekos@alekos-intern
   ```
   Den første svarer, at markedspladsen er tilføjet, den anden, at pluginet er installeret. Spørger den om lov, så
   klik ja/installér. Virker kommandoerne ikke: skriv `/plugin`, vælg fanen **Marketplaces**, tilføj
   `Chasing-Destinations-ApS/alekos-claude-plugin`, find **alekos**, og vælg Installér. Ser det anderledes ud: ring til Casper.
2. **Genstart.** Nu får du beskeden "Alekos: sikkerhedsreglerne er sat …" (eller Claude siger det til dig).
3. **Genstart én gang til**, så sikkerhedsbeskyttelsen er slået til. Pluginet sætter selv reglerne — du skal ikke gøre
   noget i Terminal.

## 2. Log ind

1. Skriv `/mcp` i Claude Code og tryk Enter. Vælg **alekos** med piletasterne og Enter (der står måske
   "needs authentication"), og vælg **Authenticate** (log ind).
2. Browseren åbner Admin-siden **"Forbind Claude"**. Er du ikke logget ind i Admin, logger du ind som altid først.
3. Skriv den 6-cifrede kode fra appen på din telefon (den samme som ved Admin-login), og klik **Forbind**.
4. Browseren skriver "Authentication successful". Luk fanen, og gå tilbage til VS Code.

Claude Code fornyer selv loginet. Du skal kun logge ind igen efter 30 dage uden brug, eller hvis Casper logger dig ud.
Claude får aldrig dit Admin-login — kun en Alekos-nøgle, der virker én time ad gangen.

## 3. Test

Skriv til Claude: **"Kald værktøjet hvem_er_jeg"** (en test, der viser, at du er logget ind). Spørger Claude om lov,
så godkend. Svaret viser din e-mail, og hvad Claude må pr. område.
Prøv derefter fx: "Vis flyplanen for 131026".

## 4. Chrome

Claude in Chrome bruges i Chrome-profilen **Alekos arbejde**. Log ind dér på det, du selv bruger (Admin, VF, Media,
Facebook, flyselskaberne). Claude kan bruge de samme sider som dig — undtagen Supabase og Lovable, som vagten spærrer.
Gem i Admin går helst via Alekos-MCP'en, så det bliver logget og kan fortrydes (Caspers beslutning 23.10.2026, plugin 0.7.0).

## 5. Rettelser i Admin

Claude laver først et **forslag** og viser før → efter. Intet gemmes, før du skriver "ja, gem" i chatten.
Derefter viser Claude Code sin egen godkendelsesboks — én boks pr. "ja", også når ja'et gælder flere forslag.
**Klik aldrig "altid tillad" ved gem** — godkend hver gang.
Casper kan fortryde enhver gemt rettelse.

## 6. Når det driller

- **"needs authentication" / ikke logget ind:** log ind igen (afsnit 2).
- **Casper har ændret din adgang:** `/mcp` → alekos → Reconnect, eller start en ny chat.
- **Ingen værktøjer:** Casper har slået Claude fra (nødstop), eller du har ikke fået adgang. Spørg ham.
- **"Blokeret af Alekos' sikkerhedsvagt":** Claude prøvede at røre noget, den ikke må. Det er meningen.
- **"Alekos: sikkerhedsreglerne er opdateret":** genstart VS Code-vinduet.
- **"Alekos: sikkerhedsreglerne kunne ikke sættes":** ring til Casper. Vagten virker stadig.
- **Claude Code vil ikke starte** ("sandbox required but unavailable"): sandkassen kan ikke starte på din Mac. Ring til Casper.
  På Windows sker det ikke fra 0.8.3: Claude Code starter uden sandkasse, men spørger dig før hver kommando.
- **Windows: Claude Code vil ikke starte** ("Sandbox required but unavailable … Set sandbox.failIfUnavailable=false"):
  du har en ældre udgave af Alekos-pluginet. Sådan kommer du videre (du skal ikke bruge Terminal):
  1. Tryk Windows-tasten + R, skriv `notepad %USERPROFILE%\.claude\settings.json` og tryk Enter.
  2. Find linjen `"failIfUnavailable": true,` (den står under `"sandbox"`). Ret `true` til `false`. Gem (Ctrl + S).
  3. Start Claude Code i VS Code igen.
  4. Skriv i chatten: `/plugin marketplace update alekos-intern` og tryk Enter (det henter kun listen). Skriv derefter
     `/plugin manage`, vælg alekos og "Update now" (i VS Code kan det også hedde `/plugins`). Tjek med `/plugin list`,
     at der står alekos 0.8.3 eller nyere.
  5. Den gamle udgave har nu sat linjen tilbage til `true`. Gentag trin 1 og 2 én gang til.
  6. Genstart VS Code-vinduet (Ctrl + Shift + P → Developer: Reload Window). Fra nu af holder pluginet selv linjen på
     `false`, og Claude spørger dig før hver kommando.
  Har du Claude Code i Terminal/PowerShell (kommandoen `claude`), kan trin 3-4 klares sådan i stedet:
  `claude plugin marketplace update alekos-intern` og `claude plugin update alekos@alekos-intern`.
  Viser `/plugin list` pluginet som `alekos@synced` (det kommer via Alekos' Claude-organisation), kan du ikke selv
  opdatere det: det sker af sig selv, når Casper har udgivet den nye udgave. Gør trin 1-2 efter hver genstart, og ring
  til Casper, hvis det ikke er løst samme dag.
- **Internet i kommandoer:** første gang en kommando vil på et nyt domæne, spørger Claude Code dig. Kun Supabase er spærret.
- **En fil fra en mail:** gem vedhæftningen i Overførsler først, eller træk filen direkte ind i chatten. Skal filen op i
  Admin (fx en togbillet), lægger Claude den selv op via Claude in Chrome efter dit ja — du skal bare være logget ind
  i Admin i Chrome-profilen.
- **Outlook i Chrome** ("Permission denied for this action on this domain"): det er Chrome-udvidelsen, ikke Alekos.
  Tillad outlook.office.com i Claude-udvidelsens tilladelser i Chrome. Mails kan også læses og markeres via
  Microsoft 365-forbindelsen i Claude.
- **Andre forbindelser** (Gmail, Outlook, Slack …) virker som i dag. Supabase, Dinero og Lovable slår Casper til/fra
  for dig i Admin. Værktøjer, der styrer filer, browser, terminal eller VS Code, er altid spærret.

## 7. Hvilken udgave har jeg?

`/plugin` → fanen **Installed** → **alekos** viser versionen (med org-synk står der `alekos@synced`). Nye udgaver hentes af
sig selv og bruges fra næste genstart.

## 8. Log ud

`/mcp` → alekos → **Clear authentication**. Casper kan også logge dig ud alle steder fra Admin (Claude-adgang).

---

## Til Casper

**Test isoleret** (din egen `~/.claude` røres aldrig): `bash opsaetning/test-isoleret.sh --toerk` viser, hvad der
sker; uden `--toerk` installeres pluginet i `~/Alekos-plugintest` og Claude Code startes dér. Ryd op med `--slet`.
Opstartsreglen og `opsaetning/sikkerhed.mjs` nægter begge at ændre din `~/.claude` (også via link eller store bogstaver).

**Tests uden Claude Code:** `bash test/vagt-test.sh` (vagten) og `bash test/opstart-test.sh` (opstartsreglen). Begge
bruger falske mapper.

**Ny udgave ud:** ret, kør begge tests og `bash test/versionstjek.sh`, hæv `version` i `plugins/alekos/.claude-plugin/plugin.json`, commit og push til
`main`. Opstartsreglen henter den selv i baggrunden (højst én gang i timen, med Claude Codes egen `plugin update`), og
den bruges fra næste genstart. Claude Codes egen `autoUpdate` slås også til (den venter op til 10 min efter start). Fjerner du en sikkerhedsregel, skal den også i `FJERNEDE_REGLER` i `plugins/alekos/sikkerhed/regler.mjs`
(fletningen tilføjer ellers kun). Arbejdsregler, fagviden og adgang ligger på serveren og kræver ingen ny udgave.

**Org-synk (0.8.0):** synkede plugins ligger i `~/.claude/plugins/synced/<org>_<spand>/<mappe>/` (manifest.json +
`.in_use`) og indlæses som `alekos@synced`, men en installeret `alekos@alekos-intern` vinder over dem — så den synkede
kopis hooks kører ikke, før markedsplads-kopien er væk. Derfor afinstallerer pluginet ALDRIG sig selv (det kunne efterlade
en Mac uden vagt). Når kontakten `org_synk_overgang` er tændt på serveren (standard fra) og en gyldig synket kopi er i brug
(nyeste spand, i manifestet, `.in_use`, name "alekos", udgave ≥ den kørende og ≥ 0.8.0, med Alekos' vagt), får
medarbejderen højst én gang i døgnet besked om at skrive `/plugin uninstall alekos@alekos-intern` og genstarte. Den synkede
kopi bekræfter selv ("kører nu via org-synk"), henter ingen opdatering fra GitHub og beder Claude melde værktøjsnavnet.
Org-synk kræver et PRIVAT repo: udgiv 0.8.0, mens repoet stadig er offentligt, og flyt det først bagefter. Ny ejer
(0.8.1): GitHub-organisationen `Chasing-Destinations-ApS` står i `GITHUB_REPOS` i `plugins/alekos/sikkerhed/regler.mjs`
sammen med den gamle adresse (repo-navnet må ikke ændres). `gem_forslag`, `del_opskrift` og `ret_fagviden` spørger altid — også via vagten under ethvert
servernavn. Ved `ret_fagviden` lægger vagten udgaven i argumentet `_alekos_plugin` (hookens `updatedInput` sammen med
"ask"); serveren kræver ≥ 0.8.0. headersHelper er uændret (sender `{}` uden nødnøgle, så browserloginet bruges).

**Stop meldes (0.8.2):** hvert stop fra vagten sendes til serveren (`alekos/vagt_stop`) fra en løsrevet proces
(`plugins/alekos/hooks/meld-stop.mjs`), så vagten aldrig venter. Kun en fast etiket fra koden, en kategori, værktøjsnavnet
og udgaven — aldrig adresser, kommandoer eller samtaletekst. Serveren afgør, om det gemmes.

**Windows (0.8.3, Caspers beslutning 16.12.2026):** Claude Codes sandkasse findes ikke på almindelig Windows (kun i WSL2),
så `failIfUnavailable=true` stoppede Claude Code helt. Kun på Windows sætter fletningen nu `failIfUnavailable=false` og
lægger `Bash`, `PowerShell` og `Monitor` i `permissions.ask`, så hver kommando kræver et ja (ask vinder over allow og gælder
også i bypass-tilstand). `sandbox.enabled` er stadig true, så sandkassen tages i brug af sig selv, når Windows får den.
Ask-reglerne bliver bevidst stående, også når Windows-sandkassen kommer: Claude spørger før hver kommando, indtil Casper
selv fjerner reglerne (fjern dem da både i `WINDOWS_SPOERG` og i `FJERNEDE_REGLER`, ellers bliver de stående hos alle).
Vagten (`hooks/vagt.mjs`) dækker også PowerShell-værktøjet med Bash-reglerne, og på Windows læser den stier med `\`,
`%USERPROFILE%`/`$env:USERPROFILE`/`%APPDATA%`/`%LOCALAPPDATA%` og spærrer AppData-mapperne (Windows' svar på
~/Library: Roaming, Local/Packages, browserprofilerne og Legitimationsstyringen) samt `cmdkey`/`vaultcmd`/PasswordVault.
Hele AppData er spærret for vagten (Roaming, Local, LocalLow) undtagen `AppData/Local/Temp` (Claude Codes midlertidige
filer); permission-reglerne kan ikke lave den undtagelse (deny vinder), så `LAAST_WINDOWS` har Roaming, LocalLow og de
kendte mapper i Local, og vagten er den fulde lås. OneDrive på Windows (`~/OneDrive*`) har samme regler som Mac-stien.
Selvopdateringen springes over på Windows (den bruger `/bin/ps` og `/bin/sh`); i stedet minder pluginet højst én gang om
ugen om `/plugin marketplace update alekos-intern` og derefter `/plugin manage` → alekos → "Update now" (marketplace update
opdaterer kun listen). **Vagten er mønsterbaseret**: den kan narres (fx med jokertegn i stier,
8.3-korte navne som `APPDAT~1` eller variabler, der samles under kørslen). Det reelle værn på Windows er, at hver kommando
kræver et ja. Vagten spærrer desuden PowerShell-profiler og -moduler (`*/PowerShell/*profile*.ps1`,
`*/WindowsPowerShell/…`, `$PROFILE`), de gamle genveje `Local Settings`/`Application Data`, korte 8.3-navne (`APPDAT~1`)
i filværktøjernes stier og fjerner punktum/mellemrum sidst i stielementer, som Windows gør. I kommandotekst må
programmer i `AppData/Local/Programs` køres (fx Python), men aldrig `Programs/..`.
**Én normalisering af stier (0.8.3):** alle fil- og stitjek i vagten (filværktøjer, Grep/Glob, Chrome-upload og stier i
kommandotekst på Windows) går gennem samme funktion (`stier()` i `hooks/vagt.mjs`): variabler foldes ud, og på Windows
fjernes `\\?\`-præfiks, NTFS-strømme (`::$DATA`) og punktum/mellemrum sidst i hvert stielement; `.`/`..` løses op og
symlinks slås op. Sammenligningen skelner ikke store/små bogstaver på macOS og Windows (filsystemerne gør det heller ikke),
så fx `~/.CLAUDE/settings.json` nu også er spærret på Mac. Stier opløses med filsystemets egne navne
(`realpath.native`) og sammenlignes efter NFKC, fordi APFS også folder fx `ſ` → `s` og `ﬁ` → `fi` (`.git/hookſ` = `.git/hooks`);
på Windows folder samme kald 8.3-navne ud, og 8.3-navne for beskyttede navne (`GIT~1`, `CLAUDE~1`, `MCP~1.JSO` …) spærres
overalt. Skrivning til `.git/config` og `.git/info/*` er spærret (også `git config` med nøgler, der kører kode, fx
`core.hooksPath`, `core.fsmonitor`, `filter.*`, `alias.*`); læsning er tilladt. `.gitattributes` er ikke spærret, fordi
filtre kræver en nøgle i `.git/config`. Regler, der giver adgang (egne skills, plan-filer, OneDrive),
bruger stadig de rigtige bogstaver, så det kun gør vagten strammere. Profilmapperne `Documents/WindowsPowerShell` og
`Documents/PowerShell`, variablen profile i alle stavemåder og `Install-Module` er spærret på Windows.
Mac og Linux er ellers uændret. Test: `node test/platform-test.mjs` (og Windows-afsnittene i vagt- og opstart-testen).

**Nødveje:** `node plugins/alekos/scripts/login.mjs` (login i Terminal, hvis browserloginet ikke virker) og
`node opsaetning/sikkerhed.mjs` (sætter reglerne efter et "ja").

## Sikkerhed (hvad og hvorfor, ærligt)

Browseren har din Admin-session liggende. Kunne Claude læse den, kunne den gøre alt, du kan i Admin, uden om
MCP'ens grænser og log. Derfor er der flere værn, og hvert værn dækker noget forskelligt:

| Værn | Dækker | Hvor |
|---|---|---|
| **Deny-regler** | Claudes egne værktøjer (Read, Grep, Glob, Edit/Write, WebFetch): browser- og appdata i `~/Library`, nøglering, `~/.ssh`, `~/Hemmeligt`, `~/.config`, `~/.supabase`, `~/.aws`, `~/.docker`, nøglefiler og shell-historik, `.env`-filer, `*.supabase.co`, Claude Codes indstillinger, `.mcp.json`, pluginmappen, git-hooks og VS Code-opsætning (kode, der senere kører uden sandkasse), `open`/`osascript`. Gem i Admin, deling af opskrifter og rettelser i fagviden kræver altid din godkendelse. | `settings.json`, sat af opstartsreglen (`plugins/alekos/hooks/opstart.mjs`, regler i `plugins/alekos/sikkerhed/regler.mjs`) |
| **Sandkasse** | Alt, Claude kører i Bash (også scripts): styresystemet nægter læsning af de samme mapper og skrivning i Claude Codes indstillinger og pluginmappen; `*.supabase.co` er nægtet. | samme |
| **Sikkerhedsvagt** | Andre forbindelser efter Caspers valg pr. person (hentet fra Alekos-serveren); værktøjer, der styrer filer/browser/terminal/editor, er altid spærret; Chrome-regler; stier og mønstre i alle filværktøjer og Bash. Fejler vagten, blokeres kaldet. | `plugins/alekos/hooks/vagt.mjs` |

Ærligt om grænserne:
- **For Bash er vagten kun et mønster-tjek og kan omgås.** Det reelle værn for Bash er sandkassen, og den er først
  aktiv efter genstart (derfor beskeden ved første start).
- Claude Code logger selv ind og fornyer; Claude får aldrig et Supabase-token, kun en kortlivet nøgle til de faste
  MCP-værktøjer. Serveren tjekker kontorrolle, to-faktor, adgang og nødstop ved hvert kald.
- **Chrome-værnet er profilen, ikke vagten.** Vagten kan ikke se alt, hvad JavaScript på en side gør.
- Plan-tilstand må skrive `*.md` direkte i `~/.claude/plans/`; resten af `~/.claude` er spærret.
- Har du brug for internet i Bash til noget bestemt, kan Casper tilføje domænet i `sandbox.network.allowedDomains`.
