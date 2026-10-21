# CERBERUS

**Browser automation escalation ladder. Four heads, one gate.**

One head is enough for a door you already have the key to. The second walks through as the real logged in user. The third opens a door whose lock moved. The fourth finds a door nobody has mapped yet.

```
                    THE GATE (any logged in web surface)
                                  |
   +--------------+---------------+---------------+---------------+
   |              |                               |               |
 HEAD 1        HEAD 2                          HEAD 3          HEAD 4
 PLAYWRIGHT    CHROME CONTROL                  AGENT-BROWSER   BROWSER-USE
 scripted      live real session               agent driven    autonomous
 loop on disk  loop in Codex                   loop in caller  loop in its process
 free          costs a codex run               costs tokens    costs API money
 CDP clone     LIVE Chrome                     CDP clone       CDP clone
 DEFAULT       1st FALLBACK                    2nd FALLBACK    LAST RESORT
```

CERBERUS is a small operator CLI plus a routing discipline for AI agents (Claude Code, Codex, or your own) that need to work inside real, logged in websites. It does not replace Playwright. It tells you, and your agent, which tool to reach for when Playwright breaks, and it wraps the risky heads in guards.

## The problem

Browser automation fails in two very different ways, and most setups treat them the same.

1. **The page never loaded as you.** Stale cookies, a rotated session token, a bot wall, an MFA re challenge. Rewriting selectors cannot fix this.
2. **The page loaded fine and a selector missed.** The vendor shipped a redesign. Logging in again cannot fix this.

An agent that retries the same tool, or jumps straight to the most expensive autonomous agent, burns time and money on the wrong fix. CERBERUS routes by **reading the failure**.

## The axis nobody states out loud

Every browser tool sits on one axis: **where does the control loop live, and how much ambiguity can it absorb.** Speed, cost, and fragility all fall out of it.

| | HEAD 1 Playwright | HEAD 2 Chrome Control | HEAD 3 agent-browser | HEAD 4 browser-use |
|---|---|---|---|---|
| Control loop lives | on disk, in a `.py` | inside Codex | in the calling agent's context | in its own agent process |
| Browser session | CDP clone of the profile | your **LIVE** Chrome | CDP clone | CDP clone |
| Transport | CDP | extension plus native host | CDP | CDP |
| Perception | none, blind replay | Codex reads the live DOM | a11y snapshot, `@e1` refs | a11y tree plus vision |
| Selectors | committed ahead of time | never committed | never committed | discovered live |
| LLM at runtime | zero | Codex's model | the caller, one step at a time | its own model |
| Determinism | total, replayable | none, it re plans | per command | none |
| Ambiguity tolerance | zero, fails closed | high | high | maximum |
| Bot detectability | CDP flag is fingerprintable | **lowest, a real user session** | fingerprintable | fingerprintable |
| Auth freshness | snapshot at clone time | **always live** | snapshot | snapshot |
| Blast radius | isolated clone | **your real browser and tabs** | isolated clone | isolated clone |
| Marginal cost | free | one codex run | tokens, linear in steps | third party API spend |
| Cron and unattended | yes | no | no, needs an agent in the loop | technically, unsupervised spend |

Read that table as one sentence: **you pay tokens to buy tolerance for ambiguity.** Never pay when the flow is already known.

## The routing rule

```diff
+ Flow KNOWN and repeats                    ->  HEAD 1. Write the script.
+ HEAD 1 failed on AUTH, session, or a bot  ->  HEAD 2. The live session is the fix.
+   wall (stale clone, cookie drift, CDP
+   fingerprinted, MFA re-challenge)
+ HEAD 1 failed on the DOM (selector miss,  ->  HEAD 3. Re-map against live refs,
+   redesign, unknown layout), or one off        then WRITE BACK to HEAD 1.
+ Goal known, ROUTE unknown                 ->  HEAD 4.
- Any head fails                            ->  STOP and report. There is no HEAD 5.
```

**De escalate, always.** Whatever HEAD 2, 3 or 4 discovers gets written back down into a HEAD 1 script. The ladder is a discovery mechanism, not a residence. Ambiguous once, deterministic forever. A task that lands on HEAD 2, 3 or 4 twice is a bug in your scripts.

### Escalate HEAD 1 to HEAD 2 when

* The clone bounced to a login page. Its cookies went stale, the live session did not.
* The site fingerprinted automation, or served a bot wall the clone cannot pass.
* The session rotates tokens fast enough that any clone goes stale mid run.
* The flow needs an extension that only lives in your real profile.

### Escalate HEAD 1 to HEAD 3 when

* A selector misses or a known wait times out and the page clearly rendered as you.
* The vendor shipped a redesign and the committed selectors are stale.
* The task is a one off probe where writing a script costs more than doing it.
* The surface is a component library (Ant Design, rc-select and friends) that needs real pointer event sequences, not synthetic clicks.

### Escalate HEAD 3 to HEAD 4 when

* The route needs more than roughly fifteen blind snapshot and act rounds.
* A long multi page flow where every page is a fresh unknown.

## Install

Requires bash, curl, Python 3.9+, and Google Chrome. macOS is the primary target, Linux works for heads 1, 3 and 4.

```bash
git clone https://github.com/bigbamwolf/cerberus.git
cd cerberus
./install.sh                 # links `cerberus` into ~/.local/bin
./install.sh --with-head4    # also builds the isolated browser-use venv
cerberus doctor
```

Per head dependencies, install only what you use:

| Head | Needs |
|---|---|
| 1 | `pip install playwright` |
| 2 | the [Codex CLI](https://github.com/openai/codex) with the Chrome control plugin enabled, and the matching Chrome extension in your real browser |
| 3 | [agent-browser](https://github.com/vercel-labs/agent-browser) on your PATH |
| 4 | `./install.sh --with-head4` (Python 3.11+ venv) and one LLM key: `ANTHROPIC_API_KEY`, `OPENAI_API_KEY`, or `GOOGLE_API_KEY` |

## Usage

```bash
cerberus doctor                          # health of all four heads, nonzero on a fail
cerberus up [port]                       # raise the CDP substrate (heads 1, 3, 4)
cerberus down [port]                     # tear it down
cerberus t2 [--dry] "<task>"             # HEAD 2, read only, on your LIVE Chrome
cerberus t2w [--dry] --domain <d> --task-file <f>   # HEAD 2, scoped write on one domain
cerberus t3 <agent-browser args...>      # HEAD 3, auto attached to the substrate
cerberus t4 "<goal>" [--max-steps N]     # HEAD 4, browser-use on the substrate
```

Examples:

```bash
cerberus up
python3 tier1/cdp_attach_example.py https://example.com --shot /tmp/shot.png

cerberus t2 "list the titles of my open tabs"
cerberus t2 --dry "read the order count on the dashboard"     # print the prompt, run nothing

cerberus t2w --domain example-shop.test --task-file examples/task_write_fill_attribute.txt

cerberus t3 snapshot
cerberus t3 click @e2

cerberus t4 "find the pricing page on example.com and report the cheapest plan" --max-steps 15
```

Task files are plain text. Two neutral samples live in `examples/`. A good task file states the goal, the exact per item loop, the hard limits, and what to report.

## How it works

### Two transports, four heads

Heads 1, 3 and 4 share one CDP substrate. Head 2 rides your live Chrome through a different transport. The two transports fail for different reasons, so having both is what makes the ladder actually cover.

```
TRANSPORT A, CDP on a CLONE                  TRANSPORT B, EXTENSION BRIDGE on LIVE
substrate/launch_cdp_chrome.sh 9222          codex chrome control plugin
  clones your Chrome profile                   Chrome extension + native messaging host
  real Chrome, debug port on the copy          drives the browser you are using
  |                                            |
  +-- HEAD 1  connect_over_cdp(127.0.0.1:9222) +-- HEAD 2  codex exec + chrome control
  +-- HEAD 3  agent-browser connect 9222
  +-- HEAD 4  Browser(cdp_url=...)
```

**Why transport A clones the profile.** Chrome 136 and newer silently ignore `--remote-debugging-port` on the live default profile, and that profile is locked while your Chrome is open. The clone carries the cookies, your browser is never touched.

**Why the same Chrome build matters.** Playwright's bundled Chromium usually runs behind your installed Chrome and often cannot decrypt its session cookies, so it silently drops them and bounces to the login page. Transport A launches the same Chrome build that encrypted the cookies.

### The guards on HEAD 2

HEAD 2 drives the real browser, with real tabs and real sessions. So it is the most guarded head.

```diff
- REFUSED locally, before Codex is ever invoked:
-   money verbs      transfer, disburse, pay, checkout, withdraw, wire
-   outward sends    send the email, post to, publish
-   destructive      delete account, close account
-   money surfaces   online banking, payment processors, wallets, exchanges
+ Injected as a standing preamble on every run that does pass:
+   read and navigate only unless the task names a write action
+   never click send, pay, submit, confirm, publish, post, delete, archive
+   never enter a password, card number, OTP, or any credential
+   never touch a banking, payment, or wallet tab, switch away and say so
+   never close a tab or window you did not open
+   if you cannot finish inside the rules, STOP and report, do not improvise
```

`t2` runs Codex with `--sandbox read-only`, so it cannot write to your disk while it drives the browser. `t2w` is the explicit write mode: one domain only, banking surfaces still hard refused, open tabs audited before anything is touched. HEAD 4 carries its own verb gate and a hard step cap (default 25).

Every HEAD 2 and HEAD 4 run appends a JSON line to `state/`.

## Configuration

All optional, all environment variables:

| Variable | Default | What it does |
|---|---|---|
| `CERBERUS_HOME` | repo dir | where the heads and `state/` live |
| `CERBERUS_STATE_DIR` | `$CERBERUS_HOME/state` | run ledgers |
| `CERBERUS_PORT` | `9222` | CDP port for the substrate |
| `CERBERUS_CDP_URL` | `http://127.0.0.1:$CERBERUS_PORT` | CDP endpoint for heads 1 and 4 |
| `CERBERUS_CHROME` | system Chrome | Chrome binary used by the substrate |
| `CERBERUS_SRC_PROFILE` | your Chrome user data dir | profile root to clone from |
| `CERBERUS_PROFILE_NAME` | `Default` | profile directory to clone |
| `CERBERUS_CLONE_DIR` | `$TMPDIR/cerberus-cdp-profile` | throwaway clone location |
| `CERBERUS_CODEX_BIN` | `which codex` | Codex CLI used by HEAD 2 |
| `CERBERUS_CODEX_WORKDIR` | `$TMPDIR` | working dir Codex runs in |
| `CERBERUS_BLOCKED_VERBS` | built in list | regex of refused task verbs for HEAD 2 |
| `CERBERUS_BLOCKED_SURFACES` | built in list | regex of refused money surfaces for HEAD 2 |
| `CERBERUS_T4_PYTHON` | `tier4/.venv/bin/python` | interpreter for HEAD 4 |
| `CERBERUS_T4_MODEL` | provider default | model HEAD 4 drives |

## Layout

```
cerberus/
├── cerberus.sh                  operator CLI
├── install.sh
├── substrate/
│   └── launch_cdp_chrome.sh     clones your profile, opens the CDP port on the copy
├── tier1/
│   └── cdp_attach_example.py    Playwright attach starter, copy per flow
├── tier2/
│   ├── run.sh                   HEAD 2 read only, guards plus preamble
│   └── run_write.sh             HEAD 2 scoped write, one domain
├── tier4/
│   ├── run.py                   HEAD 4 browser-use runner, step cap, verb gate
│   └── requirements.txt
└── examples/
    ├── task_read_inventory.txt
    └── task_write_fill_attribute.txt
```

## Hard rules

```diff
- There is no HEAD 5. If all four fail, STOP and report the limitation.
- Login stays a human step. Never automate a password or an MFA code.
- Never point HEAD 3 or HEAD 4 at a persistent Playwright profile. Use CDP.
- HEAD 2 never touches money, an outward send, or anything destructive.
+ Sight is: screenshot to disk, then read the PNG back.
+ Read the FAILURE before picking a fallback. Auth goes to HEAD 2, DOM goes to HEAD 3.
+ Every discovery on HEAD 2, 3 or 4 gets written back down to a HEAD 1 script.
```

## Limitations

* The guards are keyword and regex based. They catch the obvious, they are not a sandbox. Read every task before you run it on HEAD 2, especially `t2w`, which auto approves.
* HEAD 2 depends on the Codex CLI and its Chrome control plugin. Flags and plugin names can change between Codex releases.
* The substrate clones a Chrome profile. Cookie decryption across the copy works on macOS with the same Chrome build. Other setups may need a fresh login inside the clone.
* `cerberus down` kills any process listening with that debug port flag. Use a dedicated port if you run other CDP tools.
* HEAD 4 spends third party API money with no natural ceiling beyond the step cap. Never run it on cron unsupervised.
* The CDP flag is fingerprintable. Sites that block automation will still block heads 1, 3 and 4. That is what HEAD 2 is for.

## License

MIT. See [LICENSE](LICENSE).
