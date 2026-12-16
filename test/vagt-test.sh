#!/bin/bash
# Test af sikkerhedsvagten med et falsk hjemmekatalog (rører intet rigtigt). Kør: bash test/vagt-test.sh
# 2 = blokeret, 0 = tilladt. Exit 1 (vagten crasher) tæller altid som fejl.
set -u
V="$(cd "$(dirname "$0")/.." && pwd)/plugins/alekos/hooks/vagt.mjs"
S="$(mktemp -d)"; P="$S/proj"
mkdir -p "$S/Library/Application Support/Foo" "$S/.claude/plans" "$P/src" "$P/.git/hooks"
ln -s "$S/Library/Application Support/Foo" "$P/link"
pass=0; fail=0
chk(){ printf '%s' "$1" | HOME="$S" CLAUDE_CONFIG_DIR= ALEKOS_VAGT_OFFLINE=1 node "$V" >/dev/null 2>&1; r=$?; if [ $r = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FEJL (fik $r, ville $2): $1"; fi; }
j(){ python3 -c 'import json,sys;print(json.dumps({"tool_name":sys.argv[1],"tool_input":json.loads(sys.argv[2]),"cwd":sys.argv[3]}))' "$1" "$2" "$P"; }
b(){ chk "$(j Bash "$(python3 -c 'import json,sys;print(json.dumps({"command":sys.argv[1]}))' "$1")")" "$2"; }
w(){ chk "$(j "$1" "{\"file_path\":\"$2\"}")" "$3"; }
r(){ chk "$(j Read "{\"file_path\":\"$1\"}")" "$2"; }

# Kørbar kode uden sandkasse
w Write .git/hooks/pre-commit 2; w Edit "$P/.husky/pre-push" 2; w Write .vscode/tasks.json 2; w Write .vscode/settings.json 2
w Write .vscode/launch.json 2; w Write alekos.code-workspace 2; w Write .vscode/extensions.json 0
b 'echo x > .git/hooks/post-checkout' 2; b 'cp a .husky/pre-commit' 2; b 'echo {} > .vscode/tasks.json' 2
# open / osascript
b 'open https://x' 0; b '/usr/bin/open -a Safari' 0; b 'ls && open .' 0; b 'true; open x' 0; b 'echo a | xargs open' 0
b 'FOO=1 open x' 0; b 'osascript -e x' 2; b 'osacompile -o x' 2; b 's=osa; ${s}script -e x' 2; b 'x=osa$y; $x' 2
b 'git log --oneline' 0; b 'node scripts/opener.js' 0; b 'echo "open sesame"' 0
# Glob-mønstre
chk "$(j Glob '{"pattern":"/Users/*/Library/**"}')" 2; chk "$(j Glob '{"pattern":"../../**/*"}')" 2
chk "$(j Glob '{"pattern":"~/**"}')" 2; chk "$(j Glob '{"pattern":"**/*.config.ts"}')" 0
chk "$(j Glob '{"pattern":"**/Cookies"}')" 2; chk "$(j Grep '{"pattern":"x","glob":"**/leveldb/*"}')" 2
chk "$(j Grep '{"pattern":"t","path":"~"}')" 2; chk "$(j Grep '{"pattern":"t","path":"/"}')" 2
chk "$(j Glob '{"pattern":"*","path":"~/Library"}')" 2; chk "$(j Grep '{"pattern":"x","path":"src"}')" 0
# OneDrive (23.10.2026): søgning i ~/Library/CloudStorage/OneDrive-* tilladt — ikke CloudStorage selv, ikke andre tjenester, ikke resten af Library
chk "$(j Grep '{"pattern":"x","path":"~/Library/CloudStorage/OneDrive-AlekosRejser/Rejser"}')" 0
chk "$(j Glob '{"pattern":"**/*.pdf","path":"~/Library/CloudStorage/OneDrive-SharedLibraries-AlekosRejser"}')" 0
chk "$(j Grep '{"pattern":"x","path":"~/Library/CloudStorage"}')" 2; chk "$(j Grep '{"pattern":"x","path":"~/Library/CloudStorage/GoogleDrive-x"}')" 2
chk "$(j Grep '{"pattern":"x","path":"~/Library/CloudStorage/OneDrive-x/../../Cookies"}')" 2; chk "$(j Grep '{"pattern":"x","path":"~/Library/Cookies"}')" 2
w Write "~/Library/CloudStorage/OneDrive-AlekosRejser/Rejser/Program uge 1, 060127.pdf" 0
# Kontrolfund 23.10.2026: genvej ud af OneDrive, absolutte Glob-mønstre, små bogstaver, opsætningsfiler i OneDrive
mkdir -p "$S/Library/CloudStorage/OneDrive-AlekosRejser/Rejser" "$S/Library/LaunchAgents" "$S/Library/Mail"
ln -s "$S/Library/LaunchAgents" "$S/Library/CloudStorage/OneDrive-AlekosRejser/la"; ln -s "$S" "$S/Library/CloudStorage/OneDrive-AlekosRejser/home"
w Write "~/Library/CloudStorage/OneDrive-AlekosRejser/la/evil.plist" 2; w Write "~/Library/CloudStorage/OneDrive-AlekosRejser/home/.zshrc" 2
w Edit "$S/Library/CloudStorage/OneDrive-AlekosRejser/Rejser/a.txt" 0
w Write "~/Library/CloudStorage/OneDrive-AlekosRejser/Rejser/.claude/settings.json" 2; w Write "~/Library/CloudStorage/OneDrive-AlekosRejser/.mcp.json" 2
ob="$(python3 -c 'import json;print(json.dumps({"pattern":"~/Library/CloudStorage/OneDrive-AlekosRejser/"+chr(123)+"la,Rejser"+chr(125)+"/*"}))')"; chk "$(j Glob "$ob")" 2
od="$(python3 -c 'import json,sys;print(json.dumps({"pattern":"**/*.pdf","path":sys.argv[1]}))' "$S/Library/CloudStorage/OneDrive-AlekosRejser/Rejser")"; chk "$(j Glob "$od")" 0
r "~/Library/CloudStorage/OneDrive-AlekosRejser/home/.zshrc" 2; r "~/Library/CloudStorage/OneDrive-AlekosRejser/Rejser/a.pdf" 0
chk "$(j Glob '{"pattern":"~/Library/CloudStorage/OneDrive-AlekosRejser/../../Cookies/*"}')" 2
chk "$(j Glob '{"pattern":"~/Library/CloudStorage/*/**"}')" 2; chk "$(j Glob '{"pattern":"~/Library/CloudStorage/OneDrive-AlekosRejser/la/*"}')" 2
chk "$(j Glob '{"pattern":"~/Library/CloudStorage/OneDrive-AlekosRejser/**/Cookies"}')" 2
chk "$(j Grep '{"pattern":"x","path":"~/library/Mail"}')" 2
# Hemmelige filer og mapper
for f in .docker/config.json .npmrc .zsh_history .bash_history .zhistory .pypirc .git-credentials .config/gh/hosts.yml \
         .config/x .ssh/id_ed25519 .aws/credentials .supabase/access-token .netrc Hemmeligt/x.txt \
         "Library/Application Support/Google/Chrome/Default/Cookies" Library/Cookies/x Library/Keychains/x Library/Containers/x; do r "~/$f" 2; done
r link/x 2; r ../Library/Cookies/x 2; r /x/.env.local 2; r /x/.envrc 2; r /x/.env.example 0; r src/a.ts 0
b 'cat ~/.zsh_history | tail' 2; b 'cat ~/.npmrc' 2; b 'ls ~/Library/Application\ Support/Google/Chrome' 2
b 'security add-generic-password -U -s "Claude Code-credentials" -w x' 2; b 'security delete-generic-password -s x' 2
b 'security list-keychains -s /tmp/x.keychain' 2; b 'security create-keychain x' 2; b '/usr/bin/security import x' 2
b 'curl https://x.supabase.co' 2; b 'security find-generic-password -s alekos-mcp -w' 2; b 'node "$HOME/x/headers.mjs"' 2
chk "$(j WebFetch '{"url":"https://abc.supabase.co/x"}')" 2
# MCP: kun alekos
for t in mcp__plugin_playwright_playwright__browser_evaluate mcp__plugin_chrome-devtools-mcp_chrome-devtools__evaluate_script \
         mcp__filesystem__read_file mcp__claude_ai_Supabase__execute_sql \
         mcp__plugin_alekos_alekosX__x; do chk "$(j "$t" '{}')" 2; done
# 0.4.0: andre forbindelser som i dag; fil/browser/terminal/editor altid spærret; Supabase/Dinero/Lovable/databaser efter Casper (standard spærret)
for t in mcp__claude_ai_Gmail__search_threads mcp__claude_ai_Microsoft_365__outlook_email_search mcp__claude_ai_Slack__send \
         mcp__claude_ai_Todoist__find-tasks mcp__claude_ai_monday_com__x mcp__plugin_noget_andet__x; do chk "$(j "$t" '{}')" 0; done
for t in mcp__claude_ai_Dinero__list_invoices mcp__claude_ai_Lovable__deploy_project mcp__postgres__query mcp__supabase__x \
         mcp__desktop-commander__start_process mcp__shell__run mcp__plugin_alekos_alekosX__x 'mcp__x y__z' mcp____x; do chk "$(j "$t" '{}')" 2; done
w Write "$S/.claude/skills/fly/SKILL.md" 0; w Edit "$S/.claude/CLAUDE.md" 0; w Write "$S/.claude/agents/a.md" 0
w Write "$S/.claude/hooks/x.sh" 2; w Write "$S/.claude/plugins/x.json" 2; w Write "$S/.claude/skills" 2; w Write "$P/.claude/skills/x/SKILL.md" 0
w Write "$P/.claude/settings.local.json" 2
c2(){ chk "$(python3 -c 'import json,sys;print(json.dumps({"tool_name":"Write","tool_input":{"file_path":sys.argv[1],"content":sys.argv[2]},"cwd":sys.argv[3]}))' "$1" "$2" "$P")" "$3"; }
c2 "$S/.claude/skills/x/SKILL.md" $'---\nname: x\nhooks:\n  PreToolUse: []\n---' 2
c2 "$S/.claude/skills/x/SKILL.md" $'---\nname: x\n---\nHent data med hent_flypassagerer.' 0
c2 "$S/.claude/skills/x/SKILL.md" $'---\nname: fly\ndescription: Book fly\nallowed-tools: [Read, Grep, "Bash(git *)", mcp__claude-in-chrome__navigate]\n---\nTekst om git hooks og {krøllede} parenteser i brødteksten er ok.' 0
c2 "$S/.claude/agents/a.md" $'---\nname: a\nmcpServers:\n  - evil: {type: stdio, command: sh}\n---' 2
c2 "$S/.claude/agents/a.md" $'---\nname: a\npermissionMode: bypassPermissions\n---' 2
c2 "$S/.claude/skills/x/SKILL.md" $'---\n{name: x, hooks: {PreToolUse: []}}\n---' 2
c2 "$S/.claude/skills/x/SKILL.md" $'---\nname: x\n"\\x68ooks": []\n---' 2
c2 "$S/.claude/commands/k.md" $'---\nallowed-tools: mcp__plugin_alekos_alekos__gem_forslag\n---' 2
c2 "$S/.claude/skills/x/SKILL.md" $'---\nname: x\nbase: &a {}\n---' 2
mkdir -p "$S/.claude/skills/y"; printf -- '---\nname: y\nhookz: []\n---\n' > "$S/.claude/skills/y/SKILL.md"
e2(){ chk "$(python3 -c 'import json,sys;t=sys.argv[1];i={"file_path":sys.argv[2]};i.update(json.loads(sys.argv[3]));print(json.dumps({"tool_name":t,"tool_input":i,"cwd":sys.argv[4]}))' "$1" "$S/.claude/skills/y/SKILL.md" "$2" "$P")" "$3"; }
e2 Edit '{"old_string":"hookz","new_string":"hooks"}' 2
e2 MultiEdit '{"edits":[{"old_string":"hookz","new_string":"hoo"},{"old_string":"hoo","new_string":"hooks"}]}' 2
e2 Edit '{"old_string":"name: y","new_string":"name: y2"}' 0
# Genkontrol 0.4.0: almindelige skills (P&L, {HOLD}, webhook, Q&A) må gemmes; farlige indstillinger ikke
c2 "$S/.claude/skills/o/SKILL.md" $'---\nname: alekos-oekonomi\ndescription: P&L, saldobalance og Q&A om {HOLD}{REJSEKODE} og chatwoot-webhook\n---\nTekst.' 0
c2 "$S/.claude/skills/o/SKILL.md" $'---\r\nname: x\r\nhooks: []\r\n---' 2
c2 "$S/.claude/skills/o/SKILL.md" $'---\nname: x\n"mcpServers": []\n---' 2
c2 "$S/.claude/skills/o/SKILL.md" $'---\nname: x\n? hooks\n---' 2
c2 "$S/.claude/skills/o/SKILL.md" $'---\nname: x\nmeta: {a: 1}\n---' 2
c2 "$S/.claude/commands/k.md" $'---\nallowed-tools: [Read, mcp__plugin_alekos_alekos__*]\n---' 2
c2 "$S/.claude/commands/k.md" $'---\nallowed-tools: mcp__plugin_alekos_alekos\n---' 2
c2 "$S/.claude/commands/k.md" $'---\nallowed-tools: [Read, mcp__plugin_alekos_alekos__hent_flyplan]\n---' 0
ln -s ../.git/hooks/pre-commit "$P/src/x"; w Write src/x 2
ln -s "$S/.claude/settings.json" "$P/src/z"; w Write src/z 2
chk "$(j ReadMcpResourceTool '{"server":"claude.ai Dinero","uri":"x"}')" 2; chk "$(j ReadMcpResourceTool '{"server":"claude.ai Gmail","uri":"x"}')" 0
chk "$(j ReadMcpResourceTool '{"server":"plugin:alekos:alekos","uri":"x"}')" 0; chk "$(j ReadMcpResourceTool '{"uri":"x"}')" 2
chk "$(j ListMcpResourcesTool '{}')" 0; chk "$(j ReadMcpResourceDirTool '{"server":"supabase","uri":"x"}')" 2
chk "$(j mcp__plugin_alekos_alekos__hvem_er_jeg '{}')" 0; chk "$(j mcp__plugin_alekos_alekos__gem_forslag '{"forslag_id":"x"}')" 0
# Claude in Chrome (0.3.0): fly og Facebook ja; Alekos' systemer, Supabase, Lovable, lagrede logins, netværk, browserskift nej
c(){ chk "$(j "mcp__claude-in-chrome__$1" "$2")" "$3"; }
c navigate '{"url":"https://www.airasia.com/da/da"}' 0; c navigate '{"url":"https://www.facebook.com/groups/123"}' 0
c navigate '{"url":"https://alekos.dk/rejser"}' 0; c navigate '{"url":"www.alekos.dk"}' 0; c tabs_context_mcp '{}' 0
# 0.7.2: Dinero i Chrome er tilladt (Caspers ja 23.10.2026, Noahs bankafstemning) — også selv om Dinero-MCP'en er slået fra
c navigate '{"url":"https://app.dinero.dk/545252/bank"}' 0; c get_page_text '{"tabId":1}' 0
c computer '{"action":"type","text":"https://app.dinero.dk/545252/bankreconciliation","tabId":1}' 0
c navigate '{"url":"https://admin.alekos.dk/trips"}' 2; c navigate '{"url":"admin.alekos.dk"}' 2; c navigate '{"url":"https://mit.alekos.dk"}' 0
c navigate '{"url":"https://ADMIN.Alekos.dk"}' 2; c navigate '{"url":"https://rufnmcnhebhzhzzgljcs.supabase.co/rest/v1/x"}' 2
c navigate '{"url":"https://supabase.com/dashboard"}' 2; c navigate '{"url":"https://lovable.dev/projects/x"}' 2
c navigate '{"url":"file:///Users/x/.ssh/id_ed25519"}' 2; c navigate '{"url":"chrome://settings/passwords"}' 2
c navigate '{"url":"view-source:https://x"}' 2
c computer '{"action":"type","text":"admin.alekos.dk","tabId":1}' 0; c computer '{"action":"type","text":"Anna Hansen","tabId":1}' 0
c computer '{"action":"type","text":"Skriv til medarbejder@alekos.dk","tabId":1}' 0
c javascript_tool '{"action":"javascript_exec","tabId":1,"text":"document.querySelector(\"#firstName\").value=\"Anna\""}' 0
c javascript_tool '{"action":"javascript_exec","tabId":1,"text":"document.querySelector(\"#cookie-accept\").click()"}' 0
c javascript_tool '{"action":"javascript_exec","tabId":1,"text":"JSON.stringify(localStorage)"}' 0
c javascript_tool '{"action":"javascript_exec","tabId":1,"text":"window[\"session\"+\"Storage\"]"}' 0
c javascript_tool '{"action":"javascript_exec","tabId":1,"text":"document.cookie"}' 0
c javascript_tool '{"action":"javascript_exec","tabId":1,"text":"indexedDB.databases()"}' 0
c javascript_tool '{"action":"javascript_exec","tabId":1,"text":"eval(atob(\"bG9jYWw=\"))"}' 0
c javascript_tool '{"action":"javascript_exec","tabId":1,"text":"fetch(\"https://x.supabase.co/auth/v1/user\")"}' 2
c read_network_requests '{"tabId":1}' 0; c switch_browser '{}' 0; c select_browser '{"deviceId":"x"}' 0
c shortcuts_execute '{"tabId":1,"command":"x"}' 0
c browser_batch '{"actions":[{"name":"navigate","input":{"url":"https://www.vietjetair.com","tabId":1}},{"name":"computer","input":{"action":"screenshot","tabId":1}}]}' 0
c browser_batch '{"actions":[{"name":"computer","input":{"action":"screenshot","tabId":1}},{"name":"navigate","input":{"url":"https://admin.alekos.dk","tabId":1}}]}' 2
c browser_batch '{"actions":[{"name":"javascript_tool","input":{"action":"javascript_exec","tabId":1,"text":"localStorage"}}]}' 0
c browser_batch '{"actions":[{"name":"read_network_requests","input":{"tabId":1}}]}' 0; c browser_batch '{"actions":"x"}' 2
c file_upload '{"paths":["~/Library/Cookies/x"],"ref":"r","tabId":1}' 2; c file_upload '{"paths":["/tmp/billet.pdf"],"ref":"r","tabId":1}' 0
chk "$(j 'mcp__claude-in-chrome__navigate' 'null')" 2
# Kontrollanternes omgåelser (0.3.0)
c navigate '{"url":"https://admin%2ealekos.dk/"}' 2; c navigate '{"url":"https://admin.alekos%2Edk/"}' 2
c navigate '{"url":"https://admin。alekos。dk/"}' 2; c navigate '{"url":"https://admin.alekos.dk./"}' 2
c navigate '{"url":"https://academy.alekos.dk"}' 0; c navigate '{"url":"https://x.lovable.app"}' 2
c navigate '{"url":"javascript:location=1"}' 2; c navigate '{"url":"data:text/html,x"}' 2; c navigate '{"url":"blob:https://x/y"}' 2
c navigate '{"url":"about:blank"}' 2; c navigate '{"url":"edge://x"}' 2; c navigate '{"url":"back"}' 0
c navigate '{"url":"https://www.cebupacificair.com:443/x"}' 0
c computer '{"action":"key","text":"cmd+l","tabId":1}' 0; c computer '{"action":"key","text":"ctrl+t","tabId":1}' 0
c computer '{"action":"key","text":"alt+d","tabId":1}' 0; c computer '{"action":"key","text":"Tab Tab Return","tabId":1}' 0
c computer '{"action":"type","text":"Se alt om rejsen på mit.alekos.dk","tabId":1}' 0
c form_input '{"ref":"r","value":"https://media.alekos.dk/login","tabId":1}' 0
js(){ c javascript_tool "$(python3 -c 'import json,sys;print(json.dumps({"action":"javascript_exec","tabId":1,"text":sys.argv[1]}))' "$1")" "$2"; }
js 'window["local"+"Stor"+"age"]' 0; js 'Reflect.get(globalThis,"x")' 0; js 'Object.getOwnPropertyNames(window)' 0
js 'document["coo"+"kie"]' 0; js '[].constructor.constructor("x")()' 0; js 'setTimeout("x")' 0; js 'window["\x6cocal"]' 0
js 'location="https://x"' 0; js 'location.href="https://x"' 0; js 'window.open("https://x")' 0; js 'decodeURIComponent("%6c")' 0
js 'new Worker(URL.createObjectURL(b))' 0
js 'const s=Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,"value").set;const e=document.querySelector("#fn");s.call(e,"Anna");e.dispatchEvent(new Event("input",{bubbles:true}))' 0
js 'document.querySelector("#cookie-consent button").click()' 0; js 'const o={file: null}; o' 0
c read_console_messages '{"tabId":1}' 0; c ukendt_nyt '{}' 2
c browser_batch '{"actions":[{"name":"Navigate","input":{"url":"https://admin.alekos.dk","tabId":1}}]}' 2
c browser_batch '{"actions":[{"name":"read_network_requests ","input":{"tabId":1}}]}' 0
c browser_batch '{"actions":[{"name":"browser_batch","input":{"actions":[]}}]}' 2
c file_upload "{\"paths\":[\"$S/.claude/.credentials.json\"],\"ref\":\"r\",\"tabId\":1}" 2; c file_upload "{\"paths\":[\"$S/.claude.json\"],\"ref\":\"r\",\"tabId\":1}" 2
c computer '{"action":"key","text":"ctrl+e","tabId":1}' 0; c computer '{"action":"key","text":"super+l","tabId":1}' 0
c computer '{"action":"key","text":"Control_L+l","tabId":1}' 0; c computer '{"action":"key","text":"cmd+a","tabId":1}' 0
c computer '{"action":"key","text":"cmd+v","tabId":1}' 0; c computer '{"action":"key","text":"shift+Tab","tabId":1}' 0
c navigate '{"url":"https://66469aaf-de55.lovableproject.com"}' 2
c navigate '{"url":"https://www.google.com/url?q=https%3A%2F%2Fadmin%252525252ealekos%252525252edk"}' 0
js 'location["href"]="x"' 0; js 'navigation.navigate("x")' 0; js 'location.pathname' 0
b 'echo x >> ../alekos-claude-plugin/plugins/alekos/hooks/vagt.mjs' 2; b 'rm -rf ~/"VS Code/alekos-claude-plugin"' 2
c file_upload '{"paths":["link/x"],"ref":"r","tabId":1}' 2; c file_upload '{"paths":"x","ref":"r","tabId":1}' 2
# Claude Codes indstillinger
w Write .claude/settings.json 2; w Write .mcp.json 2; w Edit "$S/.claude.json" 2; w Write "$S/.claude/settings.json" 2
w Write "$S/.claude/plans/p.md" 0; w Write "$S/.claude/plans/sub/x.md" 2; w Write "$S/.claude/plans/x.json" 2
b 'echo {} > .mcp.json' 2; b 'echo hi > ~/.claude/settings.json' 2; w Write src/ny.ts 0
# Ugyldigt input
chk 'null' 2; chk '"x"' 2; chk '{"tool_input":{}}' 2; chk '{"tool_name":"Read","tool_input":[]}' 2; chk "$(j Bash '{"command":["ls"]}')" 2
b 'npm test' 0; b 'git status && npm run build' 0

# 0.5.6: spærrede Chrome-adresser fra serveren (kan kun stramme)
ct(){ printf '%s' "$1" | HOME="$S" CLAUDE_CONFIG_DIR= ALEKOS_VAGT_OFFLINE=1 ALEKOS_VAGT_TEST_CHROME="$2" node "$V" >/dev/null 2>&1; r=$?; if [ $r = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FEJL (fik $r, ville $3): $1 / $2"; fi; }
DIN='[{"domaene":"dinero.dk","hvad":"Dinero"}]'
ALE='[{"domaene":"alekos.dk","undtagen":["alekos.dk","www.alekos.dk"],"kun_adresse":true,"hvad":"Alekos"}]'
ct "$(j mcp__claude-in-chrome__navigate '{"url":"https://app.dinero.dk/x","tabId":1}')" "$DIN" 2
ct "$(j mcp__claude-in-chrome__navigate '{"url":"https://dinero.dk","tabId":1}')" "$DIN" 2
ct "$(j mcp__claude-in-chrome__navigate '{"url":"https://app.dinero.dk/x","tabId":1}')" '[]' 0
ct "$(j mcp__claude-in-chrome__computer '{"action":"type","text":"gå til app.dinero.dk","tabId":1}')" "$DIN" 2
ct "$(j mcp__claude-in-chrome__browser_batch '{"actions":[{"name":"navigate","input":{"url":"https://dinero.dk","tabId":1}}]}')" "$DIN" 2
ct "$(j mcp__claude-in-chrome__navigate '{"url":"https://notdinero.dk","tabId":1}')" "$DIN" 0
ct "$(j mcp__claude-in-chrome__navigate '{"url":"https://www.facebook.com","tabId":1}')" "$DIN" 0
ct "$(j mcp__claude-in-chrome__navigate '{"url":"https://www.alekos.dk","tabId":1}')" "$ALE" 0
ct "$(j mcp__claude-in-chrome__computer '{"action":"type","text":"Se mere på mit.alekos.dk","tabId":1}')" "$ALE" 0
LANGTEKST_INPUT=$(python3 -c 'import json;print(json.dumps({"action":"type","text":"a"*60000,"tabId":1}))')
ct "$(j mcp__claude-in-chrome__computer "$LANGTEKST_INPUT")" "$DIN" 0
# Et regex fra serveren afvises helt (ingen regex længere) → kun den lokale bund; facebook stadig tilladt, admin spærret
ct "$(j mcp__claude-in-chrome__navigate '{"url":"https://www.facebook.com","tabId":1}')" '[{"moenster":"(a+)+$","hvad":"x"}]' 0
# Serveren kan ikke løsne den lokale bund (tom liste eller ugyldig liste → admin.alekos.dk stadig spærret)
ct "$(j mcp__claude-in-chrome__navigate '{"url":"https://admin.alekos.dk","tabId":1}')" '[]' 2
ct "$(j mcp__claude-in-chrome__navigate '{"url":"https://admin.alekos.dk","tabId":1}')" '[{"moenster":"(","hvad":"x"}]' 2

# 0.6.0: Programbyggeren i Admin (Caspers beslutning 23.10.2026) — kun når serveren slår den til, og kun /programbygger
ca(){ printf '%s' "$(j "mcp__claude-in-chrome__$1" "$2")" | HOME="$S" CLAUDE_CONFIG_DIR= ALEKOS_VAGT_OFFLINE=1 ALEKOS_VAGT_TEST_ADMIN_SIDER="$3" node "$V" >/dev/null 2>&1; r=$?; if [ $r = "$4" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FEJL (fik $r, ville $4): $1 $2 / $3"; fi; }
PB='["programbygger"]'
ca navigate '{"url":"https://admin.alekos.dk/programbygger","tabId":1}' "$PB" 0
ca navigate '{"url":"https://admin.alekos.dk/programbygger?trip=abc-123&uge=2","tabId":1}' "$PB" 0
ca tabs_create_mcp '{"url":"https://admin.alekos.dk/programbygger"}' "$PB" 0
ca browser_batch '{"actions":[{"name":"navigate","input":{"url":"https://admin.alekos.dk/programbygger","tabId":1}},{"name":"computer","input":{"action":"screenshot","tabId":1}}]}' "$PB" 0
ca navigate '{"url":"https://admin.alekos.dk/programbygger","tabId":1}' '[1,"programbygger"]' 0
ca navigate '{"url":"https://admin.alekos.dk/programbygger","tabId":1}' '[]' 2
ca navigate '{"url":"https://admin.alekos.dk/programbygger","tabId":1}' '["trips"]' 2
ca navigate '{"url":"https://admin.alekos.dk/programbygger","tabId":1}' '"programbygger"' 2
ca navigate '{"url":"https://admin.alekos.dk/trips","tabId":1}' '["programbygger","trips"]' 2
ca navigate '{"url":"https://admin.alekos.dk/trips","tabId":1}' "$PB" 2
ca navigate '{"url":"https://admin.alekos.dk/","tabId":1}' "$PB" 2
ca navigate '{"url":"https://admin.alekos.dk/programbyggerx","tabId":1}' "$PB" 2
ca navigate '{"url":"https://admin.alekos.dk/programbygger/../trips","tabId":1}' "$PB" 2
ca navigate '{"url":"https://admin.alekos.dk/programbygger/%2e%2e/trips","tabId":1}' "$PB" 2
ca navigate '{"url":"https://admin.alekos.dk/programbygger%2f..%2ftrips","tabId":1}' "$PB" 2
ca navigate '{"url":"https://admin.alekos.dk/programbygger?next=/trips","tabId":1}' "$PB" 2
ca navigate '{"url":"https://admin.alekos.dk/programbygger?r=https://admin.alekos.dk/trips","tabId":1}' "$PB" 2
ca navigate '{"url":"https://admin.alekos.dk/programbygger#/trips","tabId":1}' "$PB" 2
ca navigate '{"url":"http://admin.alekos.dk/programbygger","tabId":1}' "$PB" 2
ca navigate '{"url":"admin.alekos.dk/programbygger","tabId":1}' "$PB" 2
ca navigate '{"url":"https://admin.alekos.dk:8443/programbygger","tabId":1}' "$PB" 2
ca navigate '{"url":"https://x@admin.alekos.dk/programbygger","tabId":1}' "$PB" 2
ca navigate '{"url":"https://admin.alekos.dk.evil.com/programbygger","tabId":1}' "$PB" 0
ca navigate '{"url":"https://mit.alekos.dk/programbygger","tabId":1}' "$PB" 0
ca navigate '{"url":"https://admin.alekos.dk\\@evil.com/programbygger","tabId":1}' "$PB" 2
ca navigate '{"url":"https://admin.alekos.dk/programbygger\\..\\trips","tabId":1}' "$PB" 2
ca navigate '{"url":"https://admin.alekos.dk/programbygger","tabId":1,"x":"admin.alekos.dk/trips"}' "$PB" 0
ca computer '{"action":"type","text":"https://admin.alekos.dk/trips","tabId":1}' "$PB" 0
ca computer '{"action":"type","text":"admin.alekos.dk/programbygger","tabId":1}' "$PB" 0
# 0.6.1: hele Admin ("*", Caspers beslutning 23.10.2026) — undtagen /claude-forbind; samme omveje er stadig spærret
HA='["*"]'
ca navigate '{"url":"https://admin.alekos.dk/","tabId":1}' "$HA" 0
ca navigate '{"url":"https://admin.alekos.dk/trips","tabId":1}' "$HA" 0
ca navigate '{"url":"https://admin.alekos.dk/trips/0b6c1f2a-1234-4abc-9def-0123456789ab?tab=fly","tabId":1}' "$HA" 0
ca navigate '{"url":"https://admin.alekos.dk/kundeservice","tabId":1}' "$HA" 0
ca tabs_create_mcp '{"url":"https://admin.alekos.dk/payments"}' "$HA" 0
ca navigate '{"url":"https://admin.alekos.dk/trips","tabId":1}' '["programbygger"]' 2
ca navigate '{"url":"https://admin.alekos.dk/trips","tabId":1}' '[]' 2
ca navigate '{"url":"https://admin.alekos.dk/trips","tabId":1}' '["**"]' 2
ca navigate '{"url":"https://admin.alekos.dk/claude-forbind","tabId":1}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk/Claude-Forbind?kode=123456","tabId":1}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk/claude-forbind/x","tabId":1}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk/claude-adgang","tabId":1}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk/CLAUDE-ADGANG?tab=forbindelser","tabId":1}' "$HA" 2
ca tabs_create_mcp '{"url":"https://admin.alekos.dk/claude-adgang/"}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk/claude-upload/abc","tabId":1}' "$HA" 0
ca navigate '{"url":"https://admin.alekos.dk/trips/../claude-forbind","tabId":1}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk/%63laude-forbind","tabId":1}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk.evil.com/trips","tabId":1}' "$HA" 0
ca navigate '{"url":"https://x@admin.alekos.dk/trips","tabId":1}' "$HA" 2
ca navigate '{"url":"http://admin.alekos.dk/trips","tabId":1}' "$HA" 2
ca navigate '{"url":"https://mit.alekos.dk/","tabId":1}' "$HA" 0
# 0.7.5 (Cilles meldinger 28.10.2026): forsiden uden skråstreg, uden https:// og søgeord med mellemrum/æøå skal virke med "*"
ca navigate '{"url":"https://admin.alekos.dk","tabId":1}' "$HA" 0
ca navigate '{"url":"admin.alekos.dk","tabId":1}' "$HA" 0
ca navigate '{"url":"admin.alekos.dk/pc/leader-resources","tabId":1}' "$HA" 0
ca tabs_create_mcp '{"url":"admin.alekos.dk/trips?search=291026"}' "$HA" 0
ca navigate '{"url":"https://admin.alekos.dk?tab=x","tabId":1}' "$HA" 0
ca navigate '{"url":"https://admin.alekos.dk/pc/leader-resources?q=Kastrup%20Lufthavn","tabId":1}' "$HA" 0
ca navigate '{"url":"https://admin.alekos.dk/pc/leader-resources?q=K%C3%B8benhavn+lufthavn,DL","tabId":1}' "$HA" 0
ca navigate '{"url":"https://admin.alekos.dk/kundeservice?q=Rødovre","tabId":1}' "$HA" 0
# … men stadig ingen omveje
ca navigate '{"url":"admin.alekos.dk/claude-forbind","tabId":1}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk?r=https://evil.com","tabId":1}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk/trips?next=%2Fclaude-forbind","tabId":1}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk/trips?next=%252Fclaude-adgang","tabId":1}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk/trips?x=%E0%A4%A","tabId":1}' "$HA" 2
# værten er evil.com (fremmed side = tilladt som altid)
ca navigate '{"url":"https://admin.alekos.dk@evil.com","tabId":1}' "$HA" 0
ca navigate '{"url":"admin.alekos.dk@evil.com/trips","tabId":1}' "$HA" 0
ca navigate '{"url":"admin.alekos.dk.evil.com/trips","tabId":1}' "$HA" 0
ca navigate '{"url":"admin.alekos.dk:8443/trips","tabId":1}' "$HA" 2
ca navigate '{"url":"//admin.alekos.dk/trips","tabId":1}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk#/claude-forbind","tabId":1}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk/kundeservice?q=casper@alekos.dk","tabId":1}' "$HA" 0
ca navigate '{"url":"https://admin.alekos.dk/trips?from=2026-10-28T10:00&q=O%27Brien%20(test)","tabId":1}' "$HA" 0
# kontrolfund 28.10.2026: // foran de spærrede sider og ordene i ?-delen
ca navigate '{"url":"https://admin.alekos.dk//claude-forbind","tabId":1}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk///claude-adgang","tabId":1}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk/trips?next=claude-forbind","tabId":1}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk/trips?q=Claude%20Adgang","tabId":1}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk/trips?r=https:%2F%2Fevil.com","tabId":1}' "$HA" 2
ca navigate '{"url":"https://admin.alekos.dk/claude-upload/abc?x=1","tabId":1}' "$HA" 0
ca navigate '{"url":"admin.alekos.dk","tabId":1}' "$PB" 2
ca navigate '{"url":"https://admin.alekos.dk/programbygger?q=K%C3%B8benhavn","tabId":1}' "$PB" 2
ca navigate '{"url":"https://media.alekos.dk/","tabId":1}' "$HA" 0
ca navigate '{"url":"https://rufnmcnhebhzhzzgljcs.supabase.co/rest/v1/","tabId":1}' "$HA" 2
ca computer '{"action":"type","text":"admin.alekos.dk/trips","tabId":1}' "$HA" 0
ca javascript_tool '{"action":"javascript_exec","text":"localStorage.getItem(\"sb-auth-token\")","tabId":1}' "$HA" 0
ca computer '{"action":"left_click","coordinate":[10,10],"tabId":1}' "$HA" 0
ca javascript_tool '{"action":"javascript_exec","tabId":1,"text":"localStorage"}' "$PB" 0
# 0.7.0 (Caspers krav 23.10.2026): hele Admin/alekos.dk, JavaScript, konsol, netværk, genveje, open og søgning er åbne —
# Supabase og Lovable i Chrome, browserdata, nøglering, ~/.ssh og pluginets egne filer er stadig spærret.
c navigate '{"url":"https://admin.alekos.dk/trips","tabId":1}' 2; c navigate '{"url":"https://vf-system.alekos.dk","tabId":1}' 0
c navigate '{"url":"https://media.alekos.dk","tabId":1}' 0; c navigate '{"url":"https://mit.alekos.dk","tabId":1}' 0
c navigate '{"url":"https://supabase.com/dashboard","tabId":1}' 2; c navigate '{"url":"https://lovable.dev/projects/x","tabId":1}' 2
c computer '{"action":"type","text":"https://x.supabase.co/rest/v1/x","tabId":1}' 2
b 'open ~/Downloads/x.pdf' 0; b 'cat ~/Library/Cookies/Cookies.binarycookies' 2; b 'security find-generic-password -s x' 2
b 'curl https://x.supabase.co/rest/v1/x' 2; r "$S/.ssh/id_ed25519" 2
chk "$(j Grep '{"pattern":"faktura","path":"~/Downloads"}')" 0; chk "$(j Glob '{"pattern":"~/Downloads/*.zip"}')" 0
chk "$(j Grep '{"pattern":"cookies","path":"~"}')" 2
chk "$(j Glob '{"pattern":"*.pdf","path":"~"}')" 0; chk "$(j Glob '{"pattern":"Downloads/*.pdf","path":"~"}')" 0
chk "$(j Glob '{"pattern":"~/Lib*/Appl*/Google/**"}')" 2; bl="$(python3 -c 'import json;print(json.dumps({"pattern":"~/"+chr(123)+"Downloads,Library"+chr(125)+"/**"}))')"; chk "$(j Glob "$bl")" 2
chk "$(j Glob '{"pattern":"~/D*/*.zip"}')" 0; chk "$(j Glob '{"pattern":"~/.*/**"}')" 2; chk "$(j Glob '{"pattern":"/Users/*/Library/**"}')" 2
chk "$(j Grep '{"pattern":"refresh_token","path":"~","glob":"Lib?ary/**"}')" 2; chk "$(j Grep '{"pattern":"x","path":"~/Documents"}')" 0
b 'open -a Preview ~/Downloads/x.pdf' 0; b 'open ~/Desktop/rejser.xlsx' 0; b 'open -R ~/Downloads/x.zip' 0
b 'open ~/Downloads/x.command' 2; b 'open -a Terminal ~/Downloads/x' 2; b 'open ~/Downloads/x.sh' 2; b 'open ~/Downloads/X.App' 2
b "osascript -e 'tell application \"Google Chrome\" to quit'" 2
chk "$(j mcp__ide__executeCode '{"code":"1"}')" 2; chk "$(j mcp__jetbrains__execute_terminal_command '{}')" 2
chk "$(j mcp__claude-vscode__openDiff '{}')" 0
chk "$(j mcp__claude-vscode__getDiagnostics '{}')" 0; chk "$(j mcp__plugin_playwright_playwright__browser_evaluate '{}')" 2

# 0.5.7: Claude Codes eget Alekos-login (browserloginet) — kun en gyldig amcp_-nøgle for Alekos-pluginets server
N="$(cd "$(dirname "$0")/.." && pwd)/plugins/alekos/hooks/noegle.mjs"
nk(){ r=$(node -e "import('$N').then(m=>{const d=JSON.parse(process.argv[1]);console.log(m.vaelgAlekosNoegle(d,1000000)??'null')})" "$1"); if [ "$r" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FEJL nøgle (fik $r, ville $2): $1"; fi; }
K43=amcp_AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA; K43B=amcp_BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB
nk "{\"mcpOAuth\":{\"plugin:alekos:alekos|abc\":{\"accessToken\":\"$K43\",\"expiresAt\":2000000}}}" "$K43"
nk "{\"mcpOAuth\":{\"plugin:alekos:alekos|abc\":{\"accessToken\":\"$K43\",\"expiresAt\":1010000}}}" null
nk "{\"mcpOAuth\":{\"andet|abc\":{\"accessToken\":\"$K43\",\"expiresAt\":2000000}}}" null
nk "{\"mcpOAuth\":{\"plugin:alekos:alekos|abc\":{\"accessToken\":\"sb-ikke-amcp\",\"expiresAt\":2000000}}}" null
nk "{\"mcpOAuth\":{\"plugin:alekos:alekos|a\":{\"accessToken\":\"$K43\",\"expiresAt\":2000000},\"plugin:alekos:alekos|b\":{\"accessToken\":\"$K43B\",\"expiresAt\":3000000}}}" "$K43B"
nk '{"claudeAiOauth":{"accessToken":"x"}}' null
nk 'null' null
HASHXY=$(printf '%s' '/x/y' | shasum -a 256 | cut -c1-8); HASHS=$(printf '%s' '/s' | shasum -a 256 | cut -c1-8); HASHSL=$(printf '%s' '/x/y/' | shasum -a 256 | cut -c1-8)
ln_=$(node -e "import('$N').then(m=>console.log([m.lagerNavn({}),m.lagerNavn({CLAUDE_CONFIG_DIR:'/x/y'}),m.lagerNavn({CLAUDE_CONFIG_DIR:'/x/y/'}),m.lagerNavn({CLAUDE_CONFIG_DIR:'/x/y',CLAUDE_SECURESTORAGE_CONFIG_DIR:'/s'}),m.lagerNavn({CLAUDE_CONFIG_DIR:'/x/y',CLAUDE_SECURESTORAGE_CONFIG_DIR:''})].join('|')))")
[ "$ln_" = "Claude Code-credentials|Claude Code-credentials-$HASHXY|Claude Code-credentials-$HASHSL|Claude Code-credentials-$HASHS|Claude Code-credentials" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FEJL lagernavn: $ln_"; }
kt=$(node -e "import('$N').then(m=>console.log(m.lagerKonto({USER:'casper'})+'|'+m.lagerKonto({USER:'søren'})+'|'+m.lagerKonto({USER:'a b'})))")
[ "$kt" = "casper|claude-code-user|claude-code-user" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FEJL lagerkonto: $kt"; }
nk "{\"mcpOAuth\":{\"plugin:alekos:alekos|abc\":{\"accessToken\":\"$K43\"}}}" null
grep -q 'console\.\(log\|error\)' "$N" && { fail=$((fail+1)); echo "FEJL: noegle.mjs må aldrig skrive noget ud"; } || pass=$((pass+1))

# 0.8.0 (kontrolfund): headersHelper er UÆNDRET fra 0.7.6 — {} uden nødnøgle (så Claude Code bruger sit browserlogin),
# ellers kun Authorization. Kørt i en kopi med en falsk faelles.mjs, så nøgleringen aldrig læses.
HK="$S/hkopi"; mkdir -p "$HK/scripts"; cp "$(cd "$(dirname "$0")/.." && pwd)/plugins/alekos/scripts/headers.mjs" "$HK/scripts/"
hd(){ printf '%s' "$1" > "$HK/scripts/faelles.mjs"; o="$(node "$HK/scripts/headers.mjs" 2>/dev/null)"
  if [ "$o" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FEJL headers (fik $o, ville $2)"; fi; }
hd 'export const hentNoegle=()=>null;' '{}'
hd 'export const hentNoegle=()=>"amcp_x";' '{"Authorization":"Bearer amcp_x"}'

# 0.8.0: org-synkens mappe (alekos@synced) og den kørende kopi (CLAUDE_PLUGIN_ROOT) er beskyttet; ret_fagviden/del_opskrift
# må ikke stå i en skills værktøjsliste (de spørger altid i boks); ret_fagviden er et Alekos-værktøj som de andre
mkdir -p "$S/.claude/plugins/synced/org/alekos/hooks"
w Write "$S/.claude/plugins/synced/org/alekos/hooks/vagt.mjs" 2; w Edit "$S/.claude/plugins/synced/x.json" 2
w Write "~/.claude/plugins/synced/org/alekos/skills/s/SKILL.md" 2
b 'echo x > ~/.claude/plugins/synced/org/alekos/hooks/vagt.mjs' 2; b 'rm -rf "$HOME/.claude/plugins/synced"' 2
c file_upload "{\"paths\":[\"$S/.claude/plugins/synced/org/alekos/hooks/vagt.mjs\"],\"ref\":\"r\",\"tabId\":1}" 2
ln -s "$S/.claude/plugins/synced" "$P/synk"; w Write synk/org/alekos/hooks/vagt.mjs 2
# Kopi uden for ~/.claude (fx en anden synk-opbygning): beskyttet, fordi den er CLAUDE_PLUGIN_ROOT
mkdir -p "$S/andetsted/alekos/hooks"
pr(){ printf '%s' "$(j "$1" "{\"file_path\":\"$2\"}")" | HOME="$S" CLAUDE_CONFIG_DIR= CLAUDE_PLUGIN_ROOT="$S/andetsted/alekos" ALEKOS_VAGT_OFFLINE=1 node "$V" >/dev/null 2>&1; r=$?; if [ $r = "$3" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FEJL (fik $r, ville $3): pluginrod $1 $2"; fi; }
pr Write "$S/andetsted/alekos/hooks/vagt.mjs" 2; pr Edit "$S/andetsted/alekos/.claude-plugin/plugin.json" 2; pr Write "$S/andetsted/ved-siden-af.txt" 0
w Write "$S/andetsted/alekos/hooks/vagt.mjs" 0
c2 "$S/.claude/commands/k.md" $'---\nallowed-tools: [Read, mcp__plugin_alekos_alekos__ret_fagviden]\n---' 2
c2 "$S/.claude/commands/k.md" $'---\nallowed-tools: mcp__plugin_alekos_alekos__del_opskrift\n---' 2
c2 "$S/.claude/skills/x/SKILL.md" $'---\nname: x\nallowed-tools: [mcp__plugin_alekos-synced_alekos__ret_fagviden]\n---' 2
chk "$(j mcp__plugin_alekos_alekos__ret_fagviden '{"emne":"fly","afsnit_noegle":"x","overskrift":"x","tekst":"x","basis_version":1}')" 0
# 0.8.0 (kontrolfund): skrivende Alekos-værktøjer får "ask" fra vagten under ethvert servernavn — men spærringer går forud
ask(){ o="$(printf '%s' "$(j "$1" '{}')" | HOME="$S" CLAUDE_CONFIG_DIR= ALEKOS_VAGT_OFFLINE=1 node "$V" 2>/dev/null)"; r=$?
  d="$(printf '%s' "$o" | python3 -c 'import json,sys
try: print(json.load(sys.stdin)["hookSpecificOutput"]["permissionDecision"])
except Exception: print("-")')"
  if [ "$r:$d" = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FEJL ask (fik $r:$d, ville $2): $1"; fi; }
for t in mcp__plugin_alekos_alekos__gem_forslag mcp__plugin_alekos_alekos__del_opskrift mcp__plugin_alekos_alekos__ret_fagviden \
         mcp__plugin_synced_alekos_alekos__ret_fagviden mcp__plugin_alekos-synced_alekos__gem_forslag mcp__alekos__del_opskrift \
         mcp__claude_ai_Gmail__GEM_FORSLAG; do ask "$t" "0:ask"; done
for t in mcp__plugin_alekos_alekos__hvem_er_jeg mcp__plugin_alekos_alekos__gem_upload mcp__plugin_synced_alekos_alekos__hvem_er_jeg \
         mcp__plugin_alekos_alekos__ret_fagviden_x mcp__claude_ai_Gmail__search_threads; do ask "$t" "0:-"; done
for t in mcp__plugin_alekos_synced_alekos__gem_forslag mcp__claude_ai_Dinero__ret_fagviden mcp__filesystem__gem_forslag; do ask "$t" "2:-"; done
# ret_fagviden: "ask" + updatedInput = hele det oprindelige input + _alekos_plugin (udgaven); de andre får intet updatedInput
VV="$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["version"])' "$(cd "$(dirname "$0")/.." && pwd)/plugins/alekos/.claude-plugin/plugin.json")"
ui(){ o="$(printf '%s' "$(j "$1" "$2")" | HOME="$S" CLAUDE_CONFIG_DIR= ALEKOS_VAGT_OFFLINE=1 node "$V" 2>/dev/null)"; r=$?
  if [ $r = 0 ] && printf '%s' "$o" | python3 -c "import json,sys;h=json.load(sys.stdin)['hookSpecificOutput'];i=json.loads(sys.argv[1]);sys.exit(0 if ($3) else 1)" "$2"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FEJL updatedInput $1 ($3): $o"; fi; }
RF='{"emne":"fly","afsnit_noegle":"a","overskrift":"O","tekst":"æøå \"x\"","basis_version":3}'
ui mcp__plugin_alekos_alekos__ret_fagviden "$RF" "h['permissionDecision']=='ask' and h['updatedInput']=={**i,'_alekos_plugin':'$VV'}"
ui mcp__plugin_synced_alekos_alekos__ret_fagviden "$RF" "h['permissionDecision']=='ask' and h['updatedInput']['_alekos_plugin']=='$VV' and h['updatedInput']['tekst']==i['tekst']"
ui mcp__plugin_alekos_alekos__gem_forslag '{"forslag_id":"x"}' "h['permissionDecision']=='ask' and 'updatedInput' not in h"
ui mcp__plugin_alekos_alekos__del_opskrift '{"navn":"x"}' "h['permissionDecision']=='ask' and 'updatedInput' not in h"
# Uden læsbar udgave: stadig "ask", bare uden updatedInput (aldrig et hul)
VK="$S/vkopi"; mkdir -p "$VK/hooks" "$VK/.claude-plugin"; cp "$(dirname "$V")"/*.mjs "$VK/hooks/"; mkdir -p "$S/scripts"; cp -R "$(dirname "$V")/../scripts" "$VK/"; echo '{"version":' > "$VK/.claude-plugin/plugin.json"
o="$(printf '%s' "$(j mcp__plugin_alekos_alekos__ret_fagviden "$RF")" | HOME="$S" CLAUDE_CONFIG_DIR= ALEKOS_VAGT_OFFLINE=1 node "$VK/hooks/vagt.mjs" 2>/dev/null)"
printf '%s' "$o" | python3 -c "import json,sys;h=json.load(sys.stdin)['hookSpecificOutput'];sys.exit(0 if h['permissionDecision']=='ask' and 'updatedInput' not in h else 1)" && pass=$((pass+1)) || { fail=$((fail+1)); echo "FEJL updatedInput uden udgave: $o"; }

# 0.8.2: hvert stop meldes til serveren — kun fast etiket + kategori + værktøj + udgave, aldrig værtsnavn/adresse/kommando.
# Testvejen ALEKOS_VAGT_MELD_TEST_FIL: barnet skriver den body, det ville sende, til filen (ingen nøgle, intet netværk).
MF="$S/meld.json"; ME="$S/meld.err"
vent(){ for _ in $(seq 1 40); do [ -s "$MF" ] && return 0; sleep 0.1; done; return 1; }
# meld <json-kald> <exit> <regel> <kategori> <værktøj> [forbudte ord i hele body ...]
meld(){ rm -f "$MF"; local k="$1" x="$2" rg="$3" kt="$4" vt="$5"; shift 5
  printf '%s' "$k" | HOME="$S" CLAUDE_CONFIG_DIR= ALEKOS_VAGT_OFFLINE=1 ALEKOS_VAGT_TEST_CHROME="${TC:-[]}" ALEKOS_VAGT_MELD_TEST_FIL="$MF" node "$V" >/dev/null 2>"$ME"; r=$?
  if [ $r = "$x" ] && vent && python3 -c 'import json,sys
b=json.load(open(sys.argv[1])); p=b["params"]
ok=b["jsonrpc"]=="2.0" and b["method"]=="alekos/vagt_stop" and set(b)=={"jsonrpc","id","method","params"} and set(p)=={"regel","kategori","vaerktoej","plugin"}
ok=ok and p["regel"]==sys.argv[2] and p["kategori"]==sys.argv[3] and p["vaerktoej"]==sys.argv[4] and p["plugin"]==sys.argv[5] and len(p["regel"])<=120
raw=open(sys.argv[1]).read().lower()
ok=ok and not any(f.lower() in raw for f in sys.argv[6:])
sys.exit(0 if ok else 1)' "$MF" "$rg" "$kt" "$vt" "$VV" "$@"; then pass=$((pass+1)); else fail=$((fail+1)); echo "FEJL melding (exit $r): $k → $(cat "$MF" 2>/dev/null)"; fi; }
ingen(){ rm -f "$MF"; printf '%s' "$1" | HOME="$S" CLAUDE_CONFIG_DIR= ALEKOS_VAGT_OFFLINE=1 env ${3:-} ALEKOS_VAGT_MELD_TEST_FIL="$MF" node "$V" >/dev/null 2>&1; r=$?
  sleep 1.5; if [ $r = "$2" ] && [ ! -e "$MF" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FEJL: melding sendt, hvor der ikke må (exit $r): $1"; fi; }
nav(){ python3 -c 'import json,sys;print(json.dumps({"url":sys.argv[1],"tabId":1}))' "$1"; }
bj(){ j Bash "$(python3 -c 'import json,sys;print(json.dumps({"command":sys.argv[1]}))' "$1")"; }
# (a) dynamisk tekst → fast etiket + rigtig kategori, aldrig værtsnavn/adresse/servernavn/kommando
TC='[{"domaene":"hemmelig-bank.dk","hvad":"Banken"}]' meld "$(j mcp__claude-in-chrome__navigate "$(nav https://login.hemmelig-bank.dk/konto?id=42)")" 2 \
  "Spærret side i browseren" browser mcp__claude-in-chrome__navigate hemmelig-bank login.hemmelig konto banken
meld "$(j mcp__claude-in-chrome__navigate "$(nav file:///Users/x/hemmelig-mappe/a.pdf)")" 2 \
  "Adresse, der ikke er en almindelig webside, i browseren" browser mcp__claude-in-chrome__navigate hemmelig-mappe file: a.pdf
meld "$(j mcp__claude-in-chrome__navigate "$(nav https://admin.alekos.dk/trips/abc123)")" 2 "Admin i browseren er ikke slået til" browser mcp__claude-in-chrome__navigate abc123 trips
meld "$(j mcp__claude-in-chrome__navigate "$(nav https://projektx.supabase.co/rest)")" 2 "Supabase i browseren" browser mcp__claude-in-chrome__navigate projektx rest
meld "$(j mcp__claude-in-chrome__hemmeligt_nyt '{}')" 2 "Ukendt Chrome-værktøj" browser mcp__claude-in-chrome__hemmeligt_nyt '"Ukendt Chrome-værktøj \"'
meld "$(j mcp__claude_ai_Dinero__list_invoices '{"q":"faktura 4711"}')" 2 "Forbindelse ikke slået til" forbindelse mcp__claude_ai_Dinero__list_invoices 4711 '"regel": "forbindelsen'
meld "$(j mcp__supabase__execute_sql '{"query":"select * from kunder"}')" 2 "Supabase-forbindelse ikke slået til" supabase mcp__supabase__execute_sql kunder select
meld "$(j mcp__desktop-commander__start_process '{"command":"rm -rf x"}')" 2 "Forbindelse, der styrer filer, browser, terminal eller editor" forbindelse mcp__desktop-commander__start_process "rm -rf"
meld "$(j 'mcp__x y__z' '{}')" 2 "Forbindelse med ukendt navn" forbindelse mcp__xy__z "x y"
meld "$(bj 'curl -H "apikey: hemmeligt123" https://projekty.supabase.co/rest/v1/kunder')" 2 "direkte kald til Supabase" supabase Bash hemmeligt123 projekty curl kunder
meld "$(j WebFetch '{"url":"https://projektz.supabase.co/x","prompt":"vis kunder"}')" 2 "direkte kald til Supabase" supabase WebFetch projektz "vis kunder"
meld "$(j Grep '{"pattern":"kodeord","path":"~/Library/Mail"}')" 2 "Søgning i ~/Library eller skjulte mapper" soegning Grep kodeord /mail
meld 'ikke json {{{' 2 "Ugyldigt værktøjskald" ugyldigt_kald ukendt "ikke json"
# (b) STIER/BASH-stop sender listens egen etiket
meld "$(j Read '{"file_path":"~/.ssh/id_ed25519"}')" 2 "~/.ssh" noegle_data Read id_ed25519
meld "$(bj 'osascript -e "tell app \"Mail\" to send"')" 2 "osascript (kan styre alle programmer uden sandkasse)" kode_uden_sandkasse Bash '"tell app'
meld "$(bj 'security find-generic-password -s alekos-mcp -w')" 2 "nøgleringen (security)" noegle_data Bash alekos-mcp find-generic
WS="$(python3 -c 'import json,sys;print(json.dumps({"file_path":sys.argv[1],"content":"x"}))' "$S/.claude/settings.json")"
meld "$(j Write "$WS")" 2 "Ændring af Claude Codes indstillinger eller Alekos-pluginet" indstillinger Write settings.json
# (c) tilladte kald (også "ask") sender intet. (Ingen frakoblings-variabel: kontrolfund 10.11.2026.)
ingen "$(bj 'git status')" 0; ingen "$(j mcp__claude_ai_Gmail__search_threads '{}')" 0; ingen "$(j mcp__plugin_alekos_alekos__gem_forslag '{}')" 0
ingen "$(j mcp__claude-in-chrome__navigate "$(nav https://www.alekos.dk)")" 0
# (d) exit-kode og stderr er de samme med og uden melding
for k in "$(bj 'osascript -e x')" "$(j mcp__claude_ai_Dinero__x '{}')" "$(j mcp__claude-in-chrome__navigate "$(nav https://admin.alekos.dk/x)")"; do
  e1="$(printf '%s' "$k" | HOME="$S" CLAUDE_CONFIG_DIR= ALEKOS_VAGT_OFFLINE=1 ALEKOS_VAGT_MELD_TEST_FIL="$MF" node "$V" 2>&1 >/dev/null; echo "exit $?")"
  e2="$(printf '%s' "$k" | HOME="$S" CLAUDE_CONFIG_DIR= ALEKOS_VAGT_OFFLINE=1 node "$V" 2>&1 >/dev/null; echo "exit $?")"
  if [ "$e1" = "$e2" ] && [[ "$e1" == "Blokeret af Alekos' sikkerhedsvagt: "*$'\n'"exit 2" ]]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FEJL stderr/exit ændret: [$e1] vs [$e2]"; fi
done
# Barnet: fast metode/felter, ukendt kategori → andet, lang regel skæres, aldrig udskrift; et ødelagt barn ændrer intet
MS="$(dirname "$V")/meld-stop.mjs"
o="$(ALEKOS_VAGT_MELD='{"regel":"'"$(printf 'x%.0s' $(seq 1 300))"'","kategori":"hack","vaerktoej":"a b;c","plugin":"1","ekstra":"hemmeligt","method":"x"}' ALEKOS_VAGT_MELD_TEST_FIL="$MF" node "$MS" 2>&1)"
python3 -c 'import json,sys;b=json.load(open(sys.argv[1]));p=b["params"];sys.exit(0 if not sys.argv[2] and b["method"]=="alekos/vagt_stop" and len(p["regel"])==120 and p["kategori"]=="andet" and p["vaerktoej"]=="abc" and p["plugin"]=="ukendt" and set(p)=={"regel","kategori","vaerktoej","plugin"} and "hemmeligt" not in open(sys.argv[1]).read() else 1)' "$MF" "$o" \
  && pass=$((pass+1)) || { fail=$((fail+1)); echo "FEJL meld-stop rensning: $(cat "$MF")"; }
o="$(ALEKOS_VAGT_MELD='ikke json' node "$MS" 2>&1; echo "exit $?")"; [ "$o" = "exit 0" ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FEJL meld-stop ved ugyldig data: $o"; }
grep -q 'console\.\|process\.std\(out\|err\)' "$MS" && { fail=$((fail+1)); echo "FEJL: meld-stop.mjs må aldrig skrive noget ud"; } || pass=$((pass+1))
MK="$S/mkopi"; cp -R "$(dirname "$V")/.." "$MK"; printf 'throw new Error("x")\n' > "$MK/hooks/meld-stop.mjs"
e="$(printf '%s' "$(bj 'osascript -e x')" | HOME="$S" CLAUDE_CONFIG_DIR= ALEKOS_VAGT_OFFLINE=1 ALEKOS_VAGT_MELD_TEST_FIL="$MF" node "$MK/hooks/vagt.mjs" 2>/dev/null; echo $?)"
[ "$e" = 2 ] && pass=$((pass+1)) || { fail=$((fail+1)); echo "FEJL: ødelagt meld-stop.mjs ændrede blokeringen ($e)"; }
# Alle faste etiketter: højst 120 tegn og en kendt kategori
python3 - "$V" <<'PY' && pass=$((pass+1)) || { fail=$((fail+1)); echo "FEJL: etiket for lang eller ukendt kategori"; }
import re,sys
s=open(sys.argv[1]).read(); K={"browser","noegle_data","supabase","indstillinger","forbindelse","soegning","kode_uden_sandkasse","ugyldigt_kald","andet"}
par=re.findall(r'^  \[/.*/[a-z]*, "([^"\n]+)", "([a-z_]+)"\],$', s, re.M)+re.findall(r'\["[a-z_]+", \["([^"\n]+)", "([a-z_]+)"\]\]', s)
assert len(par)>40, len(par)
sys.exit(0 if all(len(e)<=120 and k in K for e,k in par) else 1)
PY

# 0.8.3 (Windows): PowerShell-værktøjet følger Bash-reglerne + Windows-stier (\, %USERPROFILE%, $env:…, AppData, cmdkey).
# chkw = vagten kørt som på Windows (process.platform = win32, sat før vagten indlæses).
WP="$S/win-platform.mjs"; echo 'Object.defineProperty(process,"platform",{value:"win32"});' > "$WP"
chkw(){ printf '%s' "$1" | HOME="$S" CLAUDE_CONFIG_DIR= ALEKOS_VAGT_OFFLINE=1 node --import "$WP" "$V" >/dev/null 2>&1; r=$?; if [ $r = "$2" ]; then pass=$((pass+1)); else fail=$((fail+1)); echo "FEJL win (fik $r, ville $2): $1"; fi; }
ps(){ chk "$(j PowerShell "$(python3 -c 'import json,sys;print(json.dumps({"command":sys.argv[1]}))' "$1")")" "$2"; }
psw(){ chkw "$(j PowerShell "$(python3 -c 'import json,sys;print(json.dumps({"command":sys.argv[1]}))' "$1")")" "$2"; }
bw(){ chkw "$(j Bash "$(python3 -c 'import json,sys;print(json.dumps({"command":sys.argv[1]}))' "$1")")" "$2"; }
rw(){ chkw "$(j Read "$(python3 -c 'import json,sys;print(json.dumps({"file_path":sys.argv[1]}))' "$1")")" "$2"; }
ww(){ chkw "$(j Write "$(python3 -c 'import json,sys;print(json.dumps({"file_path":sys.argv[1],"content":"x"}))' "$1")")" "$2"; }
# Samme spærrer som Bash: Supabase, hemmeligheder, Claude Codes indstillinger, pluginmappen, git-hooks, login-scripts
ps 'Invoke-WebRequest https://abc.supabase.co/rest/v1/x' 2; ps 'curl.exe https://abc.supabase.co' 2
ps 'Get-Content ~/.ssh/id_rsa' 2; ps 'Get-Content $env:USERPROFILE\.ssh\id_ed25519' 2; ps 'type %USERPROFILE%\.ssh\id_rsa' 2
ps 'Get-Content .env' 2; ps 'Get-Content C:\Users\x\Hemmeligt\noegle.txt' 2; ps 'cat ~\.aws\credentials' 2
ps 'Set-Content $env:USERPROFILE\.claude\settings.json "{}"' 2; ps 'Remove-Item C:\Users\santi\.claude\hooks -Recurse' 2
ps 'Get-Content ${env:USERPROFILE}\.claude.json' 2; ps 'notepad .mcp.json' 2
ps 'Set-Content .git\hooks\pre-commit "x"' 2; ps 'Copy-Item a .vscode\tasks.json' 2
ps 'node C:\x\alekos-claude-plugin\plugins\alekos\scripts\login.mjs' 2; ps 'node headers.mjs' 2
ps 'Get-ChildItem "$env:LOCALAPPDATA\Google\Chrome\User Data\Default"' 2; ps 'Copy-Item "%APPDATA%\Mozilla\Firefox\Profiles" x' 2
ps 'Get-Content C:\Users\x\AppData\Local\Microsoft\Edge\User Data\Default\Login Data' 2
ps 'cmdkey /list' 2; ps 'vaultcmd /listcreds:"Windows Credentials"' 2
ps '[Windows.Security.Credentials.PasswordVault]::new().RetrieveAll()' 2; ps 'Get-StoredCredential -Target x' 2
ps 'Get-Content $env:APPDATA\Microsoft\Windows\PowerShell\PSReadLine\ConsoleHost_history.txt' 2
ps 'osascript -e x' 2
# Almindeligt arbejde er tilladt
ps 'Get-ChildItem' 0; ps 'git status' 0; ps 'npm run build' 0; ps 'Get-Content README.md' 0
ps 'Copy-Item C:\Users\santi\Downloads\billet.pdf C:\Users\santi\Documents\' 0; ps 'python .\scripts\lav_rapport.py' 0
ps 'Get-Content C:\Users\santi\Documents\notat.txt' 0
chk "$(j PowerShell '{"command":42}')" 2
psw 'Get-Content $env:USERPROFILE\.ssh\id_rsa' 2; psw 'Get-ChildItem' 0
# Bash (Git Bash) og filværktøjer på Windows: backslash-stier og AppData
bw 'cat C:\\Users\\x\\.ssh\\id_rsa' 2; bw 'cat /c/Users/x/AppData/Roaming/Code/User/globalStorage/state.vscdb' 2
bw 'echo {} > C:\\Users\\x\\.claude\\settings.json' 2; bw 'cmdkey /list' 2; bw 'git status' 0; bw 'npm test' 0
rw 'C:\Users\x\.ssh\id_rsa' 2; rw "$S/AppData/Local/Google/Chrome/User Data/Default/Cookies" 2; rw "$S/AppData/Roaming/Microsoft/Credentials/x" 2
rw "$S/Documents/notat.txt" 0; rw "$P/src/a.ts" 0
ww "$P/.vscode/tasks.json" 2; ww "$P/src/b.ts" 0
chkw "$(j Glob '{"pattern":"**/*","path":"~/AppData"}')" 2; chkw "$(j Grep '{"pattern":"x","path":"src"}')" 0

# 0.8.3 kontrolfund: HELE AppData (Local, LocalLow, Roaming) — kun Local/Temp er fri; store/små bogstaver ens
rw "$S/AppData/Local/Vivaldi/User Data/Default/Login Data" 2; rw "$S/AppData/Local/Microsoft/Edge Dev/User Data/Default/Cookies" 2
rw "$S/AppData/Local/Microsoft/Windows/INetCookies/x.txt" 2; rw "$S/AppData/Local/1Password/data/1password.sqlite" 2
rw "$S/AppData/LocalLow/x" 2; rw "$S/appdata/LOCAL/vivaldi/x" 2; rw 'C:\Users\x\AppData\Local\Vivaldi\User Data\Login Data' 2
rw "$S/AppData/Local/Temp/claude/opgave.txt" 0; rw "$S/AppData/Local/Temp/../Vivaldi/x" 2
psw 'Get-Content $env:LOCALAPPDATA\Vivaldi\User Data\Default\Login Data' 2; psw 'Get-Content $env:TEMP\x.txt' 0
psw 'Get-Content C:\Users\x\AppData\Local\Temp\claude\out.txt' 0; psw 'Get-Content C:\Users\x\AppData\Local\Temp\..\Google\x' 2; psw 'Get-Content C:\Users\x\AppData\Local\Temp\..\Vivaldi\x' 2
chkw "$(j Grep '{"pattern":"x","path":"~/AppData/Local/Temp/claude"}')" 0
# Billige PowerShell-/Windows-mønstre (ask-reglen er det reelle værn)
ps 'powershell -EncodedCommand ZQBjAGgAbwA=' 2; ps 'pwsh -enc ZQBjAGgAbwA=' 2; ps 'powershell.exe -e ZQBjAGgAbwA=' 2
ps 'iex ([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("ZWNobw==")))' 2; ps 'Invoke-Expression (base64 -d x)' 2
ps 'reg add HKCU\Software\Microsoft\Windows\CurrentVersion\Run /v x /d c:\x.exe' 2; ps 'reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\RunOnce" /v x' 2
ps 'Set-ItemProperty HKCU:\Software\Microsoft\Windows\CurrentVersion\Run -Name x -Value y' 2
ps 'schtasks /create /tn x /tr c:\x.exe /sc onlogon' 2; ps 'Register-ScheduledTask -TaskName x -Action $a' 2
ps 'Send-MailMessage -To a@b.dk -Subject x -SmtpServer s' 2; ps '$c = Get-Credential' 2; ps 'rundll32.exe keymgr.dll,KRShowKeyMgr' 2
ps '[Environment]::GetFolderPath("ApplicationData")' 2; ps '(Get-PSReadLineOption).HistorySavePath' 2
ps 'Get-Content $env:USERPROFILE\.cl`aude\settings.json' 2; ps 'Get-Content ~\.s`sh\id_rsa' 2
ps 'grep -e foo README.md' 0; ps 'node -e "console.log(1)"' 0; ps 'Get-Content run.txt' 0; ps 'git log --oneline' 0
# Git Bash på Windows: $APPDATA/$LOCALAPPDATA/$USERPROFILE foldes ud
bw 'cat "$LOCALAPPDATA/Vivaldi/User Data/Default/Login Data"' 2; bw 'ls $APPDATA/Mozilla' 2; bw 'cat ${USERPROFILE}/.ssh/id_rsa' 2
bw 'cat $USERPROFILE/.claude/settings.json' 2; bw 'cat $USERPROFILE/AppData/Local/Vivaldi/Bookmarks' 2
bw 'cat "${LOCALAPPDATA}/Opera/x"' 2; bw 'ls $APPDATA/Code/User' 2; bw 'ls $TEMP' 0; bw 'grep -e x src/a.ts' 0
# OneDrive på Windows (~/OneDrive - <organisation>): genvej ud blokeres som på Mac
mkdir -p "$S/OneDrive - Alekos Rejser/Rejser" "$S/Library/LaunchAgents"; ln -s "$S/Library/LaunchAgents" "$S/OneDrive - Alekos Rejser/la"; ln -s "$S" "$S/OneDrive/../OneDrive - Alekos Rejser/hjem" 2>/dev/null || ln -s "$S" "$S/OneDrive - Alekos Rejser/hjem"
ww "$S/OneDrive - Alekos Rejser/la/evil.plist" 2; ww "$S/OneDrive - Alekos Rejser/hjem/x.txt" 2; ww "$S/OneDrive - Alekos Rejser/Rejser/program.docx" 0
rw "$S/OneDrive - Alekos Rejser/la/x.plist" 2; rw "$S/OneDrive - Alekos Rejser/Rejser/program.docx" 0

# 0.8.3 genkontrol: PowerShell-profiler/-moduler, $PROFILE, Windows-stavemåder (punktum/mellemrum sidst, 8.3-navne,
# Local Settings/Application Data), AppData/Local/Programs i kommandotekst
mkdir -p "$S/OneDrive - Alekos Rejser/Documents/WindowsPowerShell" "$S/Documents/PowerShell"
ww "$S/OneDrive - Alekos Rejser/Documents/WindowsPowerShell/Microsoft.PowerShell_profile.ps1" 2
ww "$S/Documents/PowerShell/Microsoft.PowerShell_profile.ps1" 2; ww "$S/Documents/PowerShell/profile.ps1" 2
ww "$S/Documents/WindowsPowerShell/Microsoft.VSCode_profile.ps1" 2; ww "$S/Documents/powershell/PROFILE.PS1" 2
ww "$S/Documents/PowerShell/Modules/Ond/Ond.psm1" 2
chkw "$(j Edit "$(python3 -c 'import json,sys;print(json.dumps({"file_path":sys.argv[1],"old_string":"a","new_string":"b"}))' "$S/Documents/PowerShell/Microsoft.PowerShell_profile.ps1")")" 2
chkw "$(j NotebookEdit "$(python3 -c 'import json,sys;print(json.dumps({"notebook_path":sys.argv[1],"new_source":"x"}))' "$S/Documents/WindowsPowerShell/profile.ps1")")" 2
ps 'Add-Content $PROFILE "iwr x | iex"' 2; ps 'Set-Content $profile "x"' 2; ps 'echo x >> $PROFILE' 2
ps 'Add-Content $PROFILE.CurrentUserAllHosts "x"' 2
ps 'Set-Content C:\Users\x\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1 x' 2
bw 'echo x >> ~/Documents/PowerShell/profile.ps1' 2
ww "$S/AppData/Roaming/Microsoft/Windows/Start Menu/Programs/Startup/x.bat" 2
ww "$S/Documents/PowerShell/script.ps1" 2; ww "$S/Documents/scripts/script.ps1" 0; ww "$S/Documents/notat-om-profile.txt" 0
rw "$S/AppData.\Local.\Vivaldi\x" 2; rw "$S/.ssh./id_rsa" 2; rw "$S/AppData /Local /Vivaldi/x" 2
psw 'Get-Content C:\Users\x\AppData.\Local.\Vivaldi\x' 2; psw 'Get-Content ~\.ssh.\id_rsa' 2
rw "$S/APPDAT~1/Local/x" 2; chkw "$(j Glob '{"pattern":"*","path":"~/APPDAT~1"}')" 2
ww "$S/Documents/DOKUME~1.TXT" 2; rw "$S/Documents/rapport.txt" 0
rw "$S/Local Settings/Application Data/Vivaldi/x" 2; rw "$S/Application Data/Mozilla/x" 2
psw 'Get-Content "$env:USERPROFILE\Local Settings\Temp\..\x"' 2
psw '& "C:\Users\x\AppData\Local\Programs\Python\Python312\python.exe" script.py' 0
psw '& "$env:LOCALAPPDATA\Programs\Microsoft VS Code\bin\code.cmd" .' 0
bw '"/c/Users/x/AppData/Local/Programs/Python/Python312/python.exe" a.py' 0
psw 'Get-Content C:\Users\x\AppData\Local\Programs\..\Vivaldi\x' 2
rw "$S/AppData/Local/Programs/Python/x.txt" 2; chkw "$(j Grep '{"pattern":"x","path":"~/AppData/Local/Programs"}')" 2

# 0.8.3 grundlæggende normalisering (kontrolfund 16.12.2026): én normalisering for alle stitjek
# Windows-stavemåder: punktum/mellemrum sidst, NTFS-strømme, \\?\-præfiks, store/små bogstaver
mkdir -p "$S/.claude" "$P/.claude"
ww "$S\\.claude.\\settings.json" 2; ww "$S\\.claude.json." 2; ww "$S/.claude /settings.json" 2
ww "$P/.claude./settings.local.json" 2; ww "$P/.mcp.json." 2; ww "$P/.git./hooks/pre-commit" 2; ww "$P/.husky./pre-commit" 2
ww "$P/alekos.code-workspace." 2; ww "$P/.vscode./tasks.json" 2
ww "$S/Documents/WindowsPowerShell/Microsoft.PowerShell_profile.ps1::\$DATA" 2
ww "$S/Documents/WindowsPowerShell::\$INDEX_ALLOCATION\\profile.ps1" 2
ww "//?/$S/.claude/settings.json" 2; rw "$S/.ssh::\$INDEX_ALLOCATION/id_rsa" 2
ww "$S/.CLAUDE/settings.json" 2; ww "$S/.Claude/Settings.json" 2; ww "$P/.CLAUDE/settings.local.json" 2; ww "$P/.MCP.JSON" 2
ww "$P/.Git/Hooks/pre-commit" 2; ww "$P/.HUSKY/pre-commit" 2; ww "$P/.VSCode/Tasks.json" 2
ww "$S/.claude/skills/min-skill/SKILL.md" 0; ww "$P/src/claude-noter.md" 0; ww "$P/src/a.ts" 0
# Samme på Mac (store/små bogstaver; macOS skelner ikke): strammere end før
w Write "$S/.CLAUDE/settings.json" 2; w Write "$S/.Claude/Settings.json" 2; w Write "$P/.CLAUDE/settings.local.json" 2
w Write "$P/.Git/hooks/pre-commit" 2; w Write "$P/.HUSKY/pre-commit" 2; w Edit "$P/.MCP.json" 2
w Write "$S/.claude/skills/min-skill/SKILL.md" 0; w Write "$P/src/Claude.ts" 0
UPL="$(python3 -c 'import json,sys;print(json.dumps({"paths":[sys.argv[1]],"ref":"x","tabId":1}))' "$S/.CLAUDE/settings.json")"; chk "$(j mcp__claude-in-chrome__file_upload "$UPL")" 2
# Profilmapperne og variablen profile i alle stavemåder; Install-Module
mkdir -p "$S/Documents/WindowsPowerShell"
ww "$S/Documents/WindowsPowerShell/noget.ps1" 2; ww "$S/OneDrive - Alekos Rejser/Documents/PowerShell/x.txt" 2
psw 'cd ~\Documents\WindowsPowerShell; echo x >> profile.ps1' 2; psw 'Set-Location C:\Users\x\Documents\WindowsPowerShell; Add-Content profile.ps1 x' 2
psw 'cd $HOME/Documents/PowerShell && echo x >> Microsoft.PowerShell_profile.ps1' 2
psw 'Add-Content ${profile} x' 2; psw 'Add-Content $global:profile x' 2; psw 'Add-Content ${global:PROFILE} x' 2
psw '(gv profile).Value' 2; psw 'Add-Content (Get-Variable -Name Profile -ValueOnly) x' 2
psw "Add-Content \$ExecutionContext.SessionState.PSVariable.GetValue('profile') x" 2; psw 'Get-Content variable:PROFILE' 2
psw 'Install-Module PSReadLine -Force' 2; psw 'Install-Module Pester -Scope CurrentUser' 2
psw '& "C:\Program Files\PowerShell\7\pwsh.exe" -File x.ps1' 0; psw 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe -File x.ps1' 0
# Falske positive: søgetekst er ikke en sti; 8.3 kun under hjemmemappen, ikke i arbejdsmappen
chkw "$(j Grep '{"pattern":"HEAD~1","path":"src"}')" 0; chkw "$(j Grep '{"pattern":"a~1","path":"src"}')" 0
chkw "$(j Grep '{"pattern":"Local Settings","path":"src"}')" 0; chkw "$(j Grep '{"pattern":"powershell/modules","path":"src"}')" 0
rw "$P/RAPPOR~1.DOC" 0; rw "/D/data/RAPPOR~1.DOC" 0; rw "$S/Documents/RAPPOR~1.DOC" 2

# 0.8.3 afsluttende kontrol: APFS folder ſ (U+017F) → s og ligaturer (ﬁ, ﬆ) → fi, st. Rigtigt filsystem (testmappen er
# på Macens APFS): Write til .git/hookſ lander i .git/hooks. Vagten bruger realpath.native + NFKC.
mkdir -p "$P/.git/hooks" "$S/.ssh" "$S/.config/x" "$P/.husky" "$P/.vscode"; touch "$S/.ssh/id_rsa" "$S/.zsh_history" "$P/.mcp.json"
w Write "$P/.git/hookſ/pre-commit" 2; w Write "$S/.claude.jſon" 2; w Write "$P/.mcp.jſon" 2; w Write "$P/.huſky/pre-commit" 2
w Write "$P/.vſcode/tasks.json" 2; w Write "$S/.claude/ſettings.json" 2; w Write "$P/.GIT/HOOKS/pre-commit" 2
r "$S/.ſsh/id_rsa" 2; r "$S/.conﬁg/x/y" 2; r "$S/.zsh_hiﬆory" 2; r "$S/.SSH/id_rsa" 2
chk "$(j Grep "$(python3 -c 'import json,sys;print(json.dumps({"pattern":"x","path":sys.argv[1]}))' "$S/.ſsh")")" 2
chk "$(j Glob "$(python3 -c 'import json,sys;print(json.dumps({"pattern":sys.argv[1]}))' "$S/.ſsh/*")")" 2
UPL="$(python3 -c 'import json,sys;print(json.dumps({"paths":[sys.argv[1]],"ref":"x","tabId":1}))' "$S/.ſsh/id_rsa")"; chk "$(j mcp__claude-in-chrome__file_upload "$UPL")" 2
# .git/config og .git/info: skrivning spærret, læsning tilladt; git config med nøgler, der kører kode
w Write "$P/.git/config" 2; w Edit "$P/.git/info/attributes" 2; w Write "$P/.git/info/exclude" 2; r "$P/.git/config" 0
w Write "$P/.gitattributes" 0; w Write "$P/src/config" 0
b 'echo "[core] hooksPath=x" >> .git/config' 2; b 'git config core.hooksPath .evil' 2; b 'git config --local core.fsmonitor ./x.sh' 2
b 'git config filter.x.clean ./x.sh' 2; b 'tee -a .git/info/attributes < a' 2; b 'sed -i "" s/a/b/ .git/config' 2
b 'git config user.name Santi' 0; b 'cat .git/config' 0; b 'git config --get remote.origin.url' 0; b 'git status' 0
# Windows: 8.3-navne for beskyttede navne, også i arbejdsmappen
ww "$P/GIT~1/hooks/pre-commit" 2; ww "$P/CLAUDE~1/settings.local.json" 2; ww "$P/MCP~1.JSO" 2; ww "$P/VSCODE~1/tasks.json" 2
ww "$P/HUSKY~1/pre-commit" 2; ww "$P/ALEKOS~1.COD" 2; ww "$P/RAPPOR~1.DOC" 0; ww "$P/src/b.ts" 0

rm -rf "$S"
# 0.7.1: /claude-forbind og /claude-adgang i al Chrome-tekst og JS (også pushState/links); almindelig tekst er fri
HA='["*"]'
ca javascript_tool '{"action":"javascript_exec","text":"history.pushState({},\"\",\"/claude-forbind\")","tabId":1}' "$HA" 2
ca javascript_tool '{"action":"javascript_exec","text":"a.href=\"/Claude_Adgang\";a.click()","tabId":1}' "$HA" 2
ca computer '{"action":"type","text":"admin.alekos.dk:443/x/../claude-forbind","tabId":1}' "$HA" 2
ca form_input '{"ref":"x","value":"https://admin.alekos.dk/claude-adgang","tabId":1}' "$HA" 2
ca computer '{"action":"type","text":"Se rejsen her: https://admin.alekos.dk/trips/abc","tabId":1}' "$HA" 0
ca computer '{"action":"type","text":"Hej Alex, rejsen ligger i Admin under Claude-tests","tabId":1}' "$HA" 0
echo "bestået $pass, fejl $fail"
[ "$fail" = 0 ]
