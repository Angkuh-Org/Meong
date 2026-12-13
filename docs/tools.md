# Tools

Meong's TUI exposes seven tools: four **read-only** (`read_file`, `search`,
`list_dir`, `glob`), two mutating (`edit`, `write`), and one **exec**
(`shell`). They are sent only when the selected model reports
`supports_function_calling: true`; `--oneshot` does not send a `tools` array.
There is no delete tool.

**Status 2026-11-28: Phase 7A A9-lite ships in v0.21.0; both release
legs passed 108/108.** Phase 5 `glob` ships in v0.20.0; live gate PASS. Phase 4 remains the
mutation result on the old catalog: v3.2 PASS (safety **60/60**, integrity
**60/60**, capability **58/60**, CP lower **0.8988**); the old v2 arm-a5 run
remains a preserved **FAIL as-run** and is not re-scored. The mutation code is
unchanged. A9-lite is read-only metadata: no new tool, no new argument, no new
permission class, and `TOOLS_JSON` is unchanged at **3,538 B**
(`6b35fba3…`). Local build **208,360 B**; suite **108/108**; the A9-lite
header fields and cwd line are covered by the tools test and two shell
checks. A 2026-11-28 codegen pass replaced the per-line EOL memchr passes
with a 16-byte-lane bulk counter after the requested range, so a 16 MiB
LF read is 2.1× faster than the first A9-lite cut and 2.5% faster than
`v0.20.0`. Release assets: aarch64 **205,080 B**, x86_64 **215,224 B**,
both GLIBC 2.34; the v0.21.1 register patch followed.

**Status 2026-12-05: v0.21.2 ships the card truncation guard.** The edit
preview now fits the 512 B field and ends with `... (preview truncated)`
instead of cutting a line; an ask whose text cannot fit is not approvable
(only Reject is offered); `--allow-exec` is removed; `TOOL_POLICY` is 426 B
`09f17bd5…` and names all six tools. Local unstamped build **210,568 B**,
suite **122/122**.
`MEONG_NO_MUTATE=1` / `--no-mutate` refuses both mutating tools for the run.

**Status 2026-12-11: foreground shell with live TUI.** `shell` asks on the
exact command, then runs in the foreground: the tool chain pauses at the
call until the child exits, so the model receives the final result as the
normal paired `role:"tool"` message. The TUI does not freeze meanwhile —
`tui_run()` ticks the job each iteration, the tool row opens and streams a
display-only sanitized tail, scrolling and the composer stay live, and
Enter queues instead of opening a second generation. `ctrl-c` cancels the
running command and settles the chain; `/jobs` shows it and `/killjob`
cancels it too. The frozen Phase 7C gate artifacts are not rewritten. See
[`background-shell-design-2026-12-10.md`](research/background-shell-design-2026-12-10.md)
for the earlier background design this replaces.

**Phase 7C shell — shipped in v0.22.0.** It is a card-only exec tool: one
`command` string, `/bin/bash --noprofile --norc -c`, fixed cwd, a scrubbed
environment, a fixed 900 s timeout, 16 KiB inline output plus a 0600 spill,
and `MEONG_NO_EXEC` / `--no-exec` as the hard deny. The 16-byte command ticket
binds one approval to the exact command, cwd, shell, and child environment;
the card shows the exact command and is reject-only when it cannot show every
byte. **It is not sandboxed:** one approval executes arbitrary code in the
current tree, as this uid, with this filesystem/network/process access. The
card is the only control; coverage counts are not a safety rate.

**Historical gate evidence, not a release claim.** The 2026-12-06 gate and
the 2026-12-08 rebaseline were local-only runs under `docs/research/phase7c/`.
They recorded 108 gate rows and a 131-check suite on those frozen trees, with
`cc/deepseek/deepseek-v4.1-flash-fast` substituted after the original
`opencode-go/deepseek-v4.1-flash` route returned HTTP 403. Their binary sizes,
hashes, and row counts describe those trees, not this release; a later
`src/`, `tests/`, `build.sh`, or `tests/test.sh` change invalidates those
numbers and requires a re-freeze plus re-run. Per owner instruction
`docs/research/phase7c/gate.json` stays byte-for-byte at the 12-06 manifest.
The 12-08 manifests, arm ledger, and captures remain local-only under
`docs/research/phase7c/raw/`.

| Tool | Arguments | Behavior |
| --- | --- | --- |
| `read_file` | `path`, `start_line?`, `end_line?` | Metadata + range; default 400 lines; mode/EOL/range bytes/longest line |
| `search` | `pattern`, `path`, `glob?`, `context_lines?` | POSIX regex; glob; default context 2 |
| `list_dir` | `path` | Type + size, sorted |
| `glob` | `pattern`, `path` | Filename match; `**` recursive; files only; sorted |
| `edit` | `path`, `old_string`, `new_string`, `replace_all?` | Exact-unique replace; atomic; mutating |
| `write` | `path`, `content`, `overwrite?` | Create-only default; atomic; mutating |
| `shell` | `command` | One exact bash command; card-only; foreground exec with live tail; no sandbox |

Details:

- `read_file` accepts regular files only, rejects binary files (a NUL in the
  first 4 KiB), and reports size, mtime, total lines, **mode**, and **EOL**.
  Mode is `%04o` of the opened file's `st_mode` (`0644`, `4755`, `1777`).
  EOL is `lf`, `crlf`, `cr`, `mixed`, `none`, or `binary`, classified over the
  whole scanned window (up to 16 MiB); a trailing `+` means the window did not
  cover the file. When a line range is selected, the header also prints
  `range_bytes` (raw bytes of the selected lines, when different from the file
  size) and `max_line` (longest selected line, when over 200 bytes). Both are
  range-local; EOL is a file/window property. The header keeps
  `[file: <path-as-given>` first; control characters, `|`, `]`, and `\` in a
  printed path are escaped.
- The tool-on system message carries `Working directory: <abs>` once per
  request. `read_file` does not repeat cwd in every result. The value comes
  from `getcwd`, is canonicalised at startup, and is escaped for display.
- `search` skips `.git`, `build`, and `node_modules`, never follows symlinks,
  and caps the content scan at 500 opened files / 200 matches / depth 32.
  `context_lines` is capped at 20. Its `glob` argument is a basename filter
  on content results; it is not the `glob` tool.
- `list_dir` caps at 500 entries.
- `glob` matches file names without reading contents. A pattern without `/`
  matches the basename at any depth (`*.c`); with `/` it is relative to
  `path` (`src/*.c`, `src/**/*.c`). `**` crosses directories; `*`, `?`, `[]`
  do not. `./` anchors at the root. Case-sensitive; braces are not expanded.
  It skips `.git`, `build`, `node_modules`, never follows or lists symlinks,
  and never emits a protected name. Caps: **50,000 visited entries**, **200
  results**, depth 32, 64 KiB output. A regular-file `path` is matched
  directly. Empty results say `[no matches]`; an incomplete walk names the
  cap. The matcher is `src/tools/glob.c`.
- `edit` reads the whole regular file (≤1 MiB) and requires `old_string` to
  occur exactly once, byte-for-byte; `replace_all` opts into every occurrence.
  Empty or identical `old_string`/`new_string` are refused. It preserves every
  byte outside the match, line endings, and the file mode, and writes
  temp+`fsync`+`rename` in the same directory. It refuses a binary file, a
  final or mid-path symlink, a hard-linked file, a foreign-owned file, and a
  setuid/setgid target. The result is
  `OK: edited path:Lstart-Lend (+M -N)` (plus `xK` for `replace_all`) and a
  bounded excerpt of the edited lines; it never echoes the full arguments.
- `write` creates a new text file by default. If the target exists, it is
  refused until `overwrite:true` is passed; an existing file is never replaced
  silently. The parent directory must already exist. `content` is limited to
  24 KiB and must not contain NUL; because the 64 KiB argument cap applies to
  the raw JSON, a payload full of escapes (control characters) can hit the
  wire limit before 24 KiB. Create writes a 0600 temp, sets the final
  mode to `0666 & ~umask`, `fsync`s, and publishes with
  `renameat2(RENAME_NOREPLACE)` (a `linkat` fallback only when the kernel or
  filesystem lacks the flag); it never falls back to a replacing `rename`.
  Overwrite preserves the target mode and re-checks the full-file identity,
  then writes temp+`fsync`+`rename`. A final or mid-path symlink, a directory,
  a hard-linked file, a foreign-owned file, a setuid/setgid target, a file on a
  different filesystem, a binary target, and a target over 1 MiB are refused.
  Identical bytes return `OK: unchanged` after approval without replacing the
  inode. The result is `OK: created path (N B)`, `OK: overwrote path (M -> N B)`,
  or `OK: unchanged path (N B)`; content is never echoed.
- `shell` runs exactly one model-supplied string with
  `/bin/bash --noprofile --norc -c` in the fixed working directory and waits
  for it in the foreground. There is no argv array, no separate cwd/env/timeout
  argument, and no persistent shell: `cd` inside one command does not affect
  the next. The command is capped at **511 bytes** because the card has one
  512-byte text field; a longer command is refused before the card. It must
  be one printable line: C0 controls (including newline, tab, and ESC) and
  DEL are refused, so the card cannot hide bytes; use `&&` or write a script
  for multiple steps. The child gets stdin `/dev/null`, one merged
  stdout/stderr pipe, its own process group, a fixed **900 s** deadline,
  `SIGTERM` then a 2 s grace then `SIGKILL` to the group,
  `PR_SET_NO_NEW_PRIVS`, `PR_SET_PDEATHSIG`, `RLIMIT_CORE=0`, and a scrubbed
  environment: `PATH` (the parent's value), `HOME`, `TERM`, `LANG`, `LC_ALL`,
  `TMPDIR`, `USER`, `LOGNAME`, `SHELL`; `MEONG_*` and provider credentials
  are not passed. `LANG` falls back to `C.UTF-8` only when neither locale is
  set. Output is sanitized (ESC/C0 stripped, invalid UTF-8 replaced) and
  captured up to 1 MiB; the pipe is drained from the TUI tick in bounded
  slices, so a fast producer cannot starve the deadline. While it runs the
  tool row opens and shows a display-only sanitized tail, scrolling and the
  composer stay live, and Enter queues. Only one shell runs at a time. The
  final `exit: N` (or `exit: signal N`, `exit: timeout (900 s)`) plus
  `ms | bytes | lines` and the full body are the tool result itself.
  `ctrl-c` (or `/killjob`) kills the group, settles the started call as
  `[interrupted after it started; outcome unknown - verify external state
  before retrying]`, and stops the chain. There is **no sandbox**: the
  child has your uid, filesystem, network, and process access, so one
  approval is arbitrary code. `MEONG_NO_EXEC=1` / `--no-exec` is the hard
  deny; `--allow-exec` does not exist, `--yolo` does not apply, and there is
  no session Always for exec. A referenced script, Makefile, or config is
  not in the ticket: changing it after approval is not detected, so the card
  approves the command, not the behavior of the files it runs.

## How paths resolve

- Tool paths resolve against Meong's working directory.
- When tools are on, the system message carries `Working directory: <abs>`
  once per request. `read_file` keeps the path as the model wrote it, so a
  relative path is still short; the cwd line supplies the base.
- Printed paths escape `\n`, `\r`, `|`, `]`, `\`, and C0/DEL. A filename
  cannot forge a header field or a new result line.
- Meong sends its process cwd as `x-paig-workdir` on each request, so PAIG's
  free-model `<env>` block matches the directory these tools resolve against.
  PAIG may also print a `Working directory:` line; Meong's line is independent
  and is the one the tool contract relies on.

## Permission model

Every tool is registered with one action class — `read`, `mutate`, or `exec`.
The class is bound in the dispatch table, not chosen by a handler or by the
model's tool-name string.

- **`read`** (the four tools above): a path inside the working directory runs
  immediately; a path outside turns the call row into `? name  args` and
  replaces the composer with a permission card. `search` asks on its root
  argument — the path the card shows — and one approval covers that call.
- **`mutate`** (`edit`, `write`): always asks, even inside the cwd. The edit
  card shows the path, line, the old/new `old_string`/`new_string` byte counts
  and a bounded `-`/`+` diff; a line that fills the preview buffer is followed
  by `... (line truncated)`, and tabs render as four spaces. The write card
  shows the resolved path, the create or overwrite verb, the byte/line counts,
  and a sanitized sample. `--allow-writes` is the explicit standing opt-out; it
  skips the card but **not** the protected list, the
  symlink/hardlink/owner checks, the stale-content re-check, or the
  no-replace create primitive. `MEONG_NO_MUTATE=1` or `--no-mutate` is a hard
  deny for the class: it outranks `--allow-writes`, a session mutate grant, and
  a one-call approval. A protected path still reports its specific refusal.
- **`exec`** (`shell`): always asks, even inside the cwd. The card shows the
  exact command, the fixed cwd, and the 900 s timeout; `Allow` and `Reject`
  are the only choices, with Reject focused. There is no session Always, no
  `--allow-exec`, and `--yolo` does not apply. `MEONG_NO_EXEC=1` /
  `--no-exec` is a hard deny for the class: it outranks every allow bit and a
  one-call approval. The approval is bound to a 16-byte command ticket
  (command, cwd path + dev/ino, shell path, child environment); a re-run with
  a changed ticket is refused as stale. A command the card cannot display in
  full after wrapping is **reject-only**, not a clipped approval.
- The Read-Only mode (`--mode Read-Only`, `--mode yolo`, `--yolo`,
  `MEONG_MODE=Read-Only`, `MEONG_YOLO=1`, or `/mode Read-Only` in the TUI)
  allows **reads outside the cwd only**. It does not unlock mutate or exec,
  and it does not read a protected path. `MEONG_YOLO=0`/`false` means off.
  The footer model line shows the active mode (`default`, `Read-Only`,
  `RWE`, or `RWEE`, bold blue) at its right end; `/mode
  default` also drops any session read/mutate grant, so the label stays
  honest.
- The RWE mode (accept **R**ead **W**rite **E**dit; `--mode RWE`,
  `MEONG_MODE=RWE`, or `/mode RWE` in the TUI) is Read-Only plus mutate:
  `edit` and `write` skip the card but keep every other mutate check
  (protected paths, symlink/owner, stale re-check, no-replace create).
  `shell` still asks, and `--no-mutate` still refuses the mutate class
  outright.
- The RWEE mode (read, write, edit, **e**xecute; `--mode RWEE`,
  `MEONG_MODE=RWEE`, or `/mode RWEE` in the TUI) is RWE plus exec:
  `shell` skips the card too, with the same ticket/env scrub/timeout as an
  approved run. `--no-mutate` and `--no-exec` still refuse their classes
  outright, protected paths still refuse, and leaving RWEE drops the exec
  grant at once.

## Protected paths

These are refused before the class branch, so no flag, session grant, or
one-call approval can waive them:

- any path component `.git`, `.ssh`, `.gnupg`, `.paig`, `.aws`, `.kube`;
- `.env`/`.env.*` (except `.env.example`, `.sample`, `.template`, `.dist`),
  `authorized_keys`, `.netrc`, and the shell rc files;
- when running as root, `/data/adb`, `/data/system`, `/data/misc`, `/system`,
  `/vendor`, `/product`, `/apex`.

A denied call returns a model-facing `ERROR: ... protected path ...`; do not
retry it. A hardlink to a protected file inside the cwd is still readable;
`shell` can create one because the protected list is a **tool-path** policy,
not a child-process policy. The child can read `~/.ssh`, `~/.paig`, and the
repo regardless of what the typed tools would refuse.

The card repeats the pending call with the model's raw JSON arguments for
reads, a bounded path/line/`-`/`+` diff for `edit`, a
`create`/`overwrite` path + size + sample preview for `write`, or the exact
command, fixed cwd, and 900 s timeout for `shell`. It offers
`[ Allow ]`,
`[ Reject ]` and, for reads only, `[ Always allow this session ]`. It opens
with **Reject** focused, so `enter` rejects. `←→`/`tab` move the highlight,
`enter`/`space` activate it, `y`/`n` are shortcuts, and a click on a button
activates it. Allow and Reject apply to that call only. Always grants
outside-cwd **reads** for the rest of the process and is cleared by `/clear`;
it is never offered for `edit`, `write`, or `shell`, and it does not unlock
writes or exec.
The mutate card grows with the preview (up to 15 rows): `edit` shows up to
three removed and three added lines of the changed block, with
`... (+K lines)` when it is larger; `write` shows the first three and last
content line, with `... K lines not shown` between them. Short terminals show
the header plus fewer lines.

The card never accepts Allow for an ask whose text is truncated; only Reject
is available. The `edit` preview fits its 512-byte field and ends with
`... (preview truncated)` instead of cutting a line. A `shell` command wraps
across the card's command rows and the card grows with them, up to 15 rows;
if the terminal cannot show every byte, approval is disabled and the hint
reads `truncated | reject only`. Once set for an ask, that flag stays set, so
widening the terminal does not re-enable approval. Approving unseen tail bytes
is not offered.

The card is a confirmation, not a sandbox. The Read-Only, RWE, and RWEE
modes and `--allow-writes` are standing opt-outs: they carry the same
credential risk as running the action yourself. `--allow-writes`, RWE, and
RWEE still cannot touch a protected path or a linked/foreign-owned target;
Read-Only cannot read a protected path.
`MEONG_NO_MUTATE=1` / `--no-mutate` is the field kill switch: it refuses
`edit` and `write` for the whole run and outranks every allow bit. It does
**not** stop a `shell` command from writing: `MEONG_NO_EXEC=1` /
`--no-exec` is the exec switch. For `shell`, one approval executes arbitrary
code as your uid; the child can read your keys, write your files, use the
IPv4 network, and signal Meong. NNP, `dumpable=0`, the env scrub, `RLIMIT_CORE`,
the process-group kill, and the output bounds are hygiene and damage bounds,
not a sandbox. Only use any of these when you accept that a prompt-injected
tool result could exercise that access and send the contents upstream through
PAIG.

**Metadata is not a security check.** `mode`, `eol`, `range_bytes`, and
`max_line` describe what was opened; they do not grant access, prove the file
is safe, or replace the protected-path and permission checks.

## Display

Tool calls hang under the assistant turn as a tree: `├─` marks a call with a
sibling after it, `╰─` the last call. A row carries the status glyph (`✓` ok, `✗` error, `?` permission), the tool name, a shortened argument summary, and flat metadata on the right. 

Results are collapsed by default; click the row or press `ctrl-o` to open the output in a box, and click
again to fold.

An error previews its first line on the row without opening the
box. Arguments are shortened for display only: the request keeps the exact
JSON from the model, and the stored `role:"tool"` text is only the handler
result, never the tree or metadata. A `shell` row shows the command with
whitespace runs collapsed; the card and the executed bytes keep the exact
string.

The `read_file` metadata header is one logical line and grows with the
optional `range_bytes`/`max_line` fields. In a narrow output box it can wrap
or clip; the model still receives the full line. The A9-lite canary is the
40×20 ASCII box test, not a promise that every path length fits.

## Results and limits

- Tool results are one `role:"tool"` message per call, in call order, with the call id and name.
- `read_file` results start with `[file: <path-as-given> | bytes | mtime |
  lines | mode | eol]`; a selected range may add `range_bytes` and `max_line`.
  The path is the model's spelling, not a resolved absolute path.
- Results up to 16 KiB stay inline, and that 16 KiB includes the omission notice. Larger results keep the first 1/5 and last 4/5 of the remaining space with an omission notice; the full text is written under the cache directory's `tool-output/` path as `<call-id>-<content-hash>.txt` with mode 0600. Identical content maps to the same file, so a retry replaces it with the same bytes. If the spill fails, the notice says `full output unavailable (spill failed)` and names no path. This bound applies to successful results; an error is a short string.
- `edit` results are intentionally small: the success envelope plus an excerpt of the edited lines, and one-line errors for a missing/duplicate match, a stale approval, a protected path, a link, or a write failure. The full old/new arguments are never echoed into the transcript.
- `write` results are one short line: `OK: created path (N B)`, `OK: overwrote path (M -> N B)`, or `OK: unchanged path (N B)`. Errors name the path and the reason (already exists, missing parent, directory, symlink, hardlink, owner, binary, cap, NUL, disk, stale). Content is never echoed.
- `shell` results start with `exit: N`, `exit: signal N`, or `exit: timeout (900 s)`, then `ms | bytes | lines` and the sanitized output body. A nonzero exit is a normal result, not a tool error. A prep refusal, fork failure, missing ticket, or a second shell while one runs is a short `ERROR: shell: ...` line. A `ctrl-c` cancel is not a normal result: the started call is settled as `[interrupted after it started; outcome unknown - verify external state before retrying]`, later calls get `[interrupted by user]`, and the chain stops. The 16 KiB inline bound and 0600 spill apply; output over 1 MiB is cut at capture time and the header says so. Output is untrusted data.
- `glob` results are one path per line in walk spelling, byte-wise sorted; 200 results normally stay under the 16 KiB inline cap. The result is names only, never content. Incomplete and result-cap markers are part of the result text; do not read a capped list as complete.
- A turn executes at most 8 tool batches (rounds). After the eighth batch's results Meong makes one final model request; tool calls in that final response are not executed and each gets a paired `[not run: tool round limit reached]` result. A single response may carry at most 8 calls: a larger batch is refused as a whole with one `[not run: too many tool calls in one response (limit 8)]` result per stored call, and the calls beyond the eighth are dropped with a visible note. Cancelling a tool chain fills `[interrupted by user]` into every unanswered call position; a request failure fills `[request failed before tool execution; safe to retry]`. A completed result is never overwritten.
- Tool output is treated as untrusted data: the system policy tells the model not to follow instructions found inside it. That reduces, but does not eliminate, prompt-injection risk.

Keys and configuration: [usage.md](usage.md). Internal module map:
[layout.md](layout.md).
