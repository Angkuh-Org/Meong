# Usage

Meong is a terminal UI; the composer is the only input. Press `?` for the
in-app reference.

## Keys

| Key | Action |
| --- | --- |
| `enter` | send; queue the prompt while a reply streams |
| `/` | command menu: type to filter, `up`/`down` to focus, `enter`/`tab` to complete, `esc` to close |
| `?` | open help when the composer is empty |
| `tab` | model picker (type to filter) |
| `pgup` / `pgdn` | scroll the conversation |
| `ctrl-g` / `ctrl-t` | jump to bottom / top |
| `ctrl-c` | cancel a reply; quit when idle |
| `ctrl-d` | quit on empty input |
| `ctrl-l` | redraw |
| `ctrl-o` | fold the last collapsible block (reasoning or tool) |
| `/jobs` | show the running shell, if any |
| `/killjob` | cancel the running shell |
| `f1` / click `Meong` | pet the cat (live cat card) |
| `f2` / click the model | show the model capability card |
| `f3` / click the mode label | choose permission mode (`default`/`Read-Only`/`RWE`/`RWEE`) |
| `up` / `down` | input history |
| mouse wheel | scroll |
| click / tap thinking or a tool row | expand or fold it |

The pet card reacts, counts pets, and shows the live model, message and token
totals, and mood. Typing closes it and still reaches the composer.

`reasoning_content` / `reasoning` deltas are shown dimmed above the answer
while streaming, then fold when the reply finishes; a cancelled reply stays
open. Click or tap the thinking line — or any reasoning line — to expand or
fold it, or press `ctrl-o` for the last collapsible block.

## Request failures

When a request fails, Meong opens a `request failed` window with two choices.
`retry` replays the request that failed; `close` dismisses the window. The
failure lives only in the window, so no error row is added to the transcript.
Use `up`/`down` (or `tab`) to choose, `enter` to activate, `r` to retry,
`c`/`esc` to close, or click a row.

## Commands

Type `/` in the composer to list these in a filterable menu; `enter` or `tab`
completes the focused command, and an already-complete command runs on the
first `enter`.

| Command | Action |
| --- | --- |
| `/model [id]` | open the picker, or switch directly |
| `/models` | refresh the gateway model list |
| `/system [p]` | show, set, or clear (`off`) the system prompt |
| `/effort [level]` | open the effort picker, or set a level directly |
| `/mode [default\|Read-Only\|RWE\|RWEE]` | show or set the permission mode |
| `/clear` | forget the conversation |
| `/retry` | regenerate the last answer |
| `/help` | help overlay |
| `/quit` | leave |

## Thinking effort

`--effort`, `MEONG_EFFORT` and `/effort` set `reasoning_effort` on the request.
There is no built-in default: leaving it unset keeps the field off the wire, so
the gateway and model decide. `default` clears it.

Levels: `off`, `low`, `medium`, `high`, `xhigh`, `max`. PAIG's `cc` backend
forwards only those six; the other backends pass the body through, so the
upstream must understand the field. Picking a model from the picker opens the
effort picker next; `esc` keeps the current level. Changing the effort
mid-conversation can invalidate the provider's prompt cache; Meong notes that
when a change lands after the first turn.

## Tools

Read-only tools render as a tree under the assistant; rows show status,
shortened arguments, and duration/size, and open into a box. An outside-cwd
read replaces the composer with a permission card that opens on Reject.

`edit` requires an exact, unique `old_string` (unless `replace_all` is set),
preserves bytes, line endings, and mode, and writes atomically. Its card shows
the path, line, and the changed old/new block (up to 3+3 lines, `...` when
longer), opens on Reject, and has only Allow/Reject.

`write` creates a new file by default; an existing file is refused until
`overwrite:true` is passed, so a wrong path cannot silently clobber. The
parent directory must exist, content is limited to 24 KiB, and the card shows
the resolved path, the create/overwrite verb, byte/line counts, and a
sanitized sample. A create publishes with `RENAME_NOREPLACE`; an overwrite
preserves the mode and re-checks the file identity. `--allow-writes` is the
standing opt-out for both mutating tools; it skips the card but still refuses
protected paths, links, a foreign-owned or setuid/setgid target, a file that
changed after the ask, and a create that would replace an existing file.
`MEONG_NO_MUTATE=1` or `--no-mutate` refuses `edit` and `write` for the whole
run; it outranks `--allow-writes`, a session grant, and a one-call approval.
The Read-Only mode (`--mode Read-Only`, `--mode yolo`, `--yolo`,
`MEONG_MODE=Read-Only`, or `/mode Read-Only` in the TUI) covers outside-cwd
reads only and no longer reads a protected path (`.ssh`, `.git`, `.env`,
`.paig`, …). The RWE mode (accept **R**ead **W**rite **E**dit; `--mode RWE`,
`MEONG_MODE=RWE`, or `/mode RWE`) also skips the card for `edit` and
`write` in the working tree; `shell` still asks and `--no-mutate` still
refuses mutate. The RWEE mode (read, write, edit, **e**xecute; `--mode
RWEE`, `MEONG_MODE=RWEE`, or `/mode RWEE`) also skips the card for
`shell`; `--no-exec` still refuses exec for the run. The active mode is
shown bold blue at the right end of the footer model line.

`shell` runs one exact command with `/bin/bash --noprofile --norc -c` in
the foreground after the card is approved, and the model waits for its
result. The card shows the command, the fixed working directory, and the
900 s timeout; it opens on Reject and has no Always. The command is capped
at 511 bytes and must be one printable line (no newline, tab, ESC, or other
C0/DEL byte); a command the card cannot show in full is reject-only. The TUI
stays live while it runs: the tool row streams a tail, scrolling and typing
work, and Enter queues the next message. `ctrl-c` cancels the running
command; `/jobs` and `/killjob` do the same from the composer. There is no
sandbox: one approval executes arbitrary code as your uid,
with your filesystem, network, and process access. `MEONG_NO_EXEC=1` or
`--no-exec` refuses the tool for the whole run; `--no-mutate` does **not**
stop a shell command from writing. Permission, protected paths, display
details, and output bounds: [`tools.md`](tools.md).

## Configuration

| Variable | Purpose |
| --- | --- |
| `MEONG_URL` / `PAIG_URL` | gateway base, default `http://127.0.0.1:8899` |
| `PAIG_HOST` / `PAIG_PORT` | used when no URL is set |
| `MEONG_MODEL` | initial model id |
| `MEONG_EFFORT` | initial thinking effort (`off` … `max`, or `default`) |
| `MEONG_CONFIG_DIR` | overrides the config directory |
| `MEONG_CACHE_DIR` | overrides the cache directory |
| `MEONG_ASCII` | force ASCII borders and symbols |
| `MEONG_NO_NERD` | hide the Nerd Font cat and permission shield |
| `MEONG_NO_MOUSE` | disable mouse and touch input |
| `MEONG_MODE` | permission mode: `default`, `Read-Only`, `RWE`, or `RWEE` |
| `MEONG_YOLO` | allow reads outside the working directory (not writes/exec) |
| `MEONG_ALLOW_WRITES` | allow mutating tools without a prompt |
| `MEONG_NO_EXEC` | refuse the `shell` tool for the run; outranks every exec allow bit |
| `MEONG_NO_MUTATE` | refuse `edit` and `write` for the run; outranks `--allow-writes` |
| `NO_COLOR` | disable color |
| `MEONG_WIRE_DEBUG` | dump parsed HTTP/SSE lines to stderr |

The gateway does not authenticate inbound requests. Keep PAIG on loopback.
Model state and cache paths: [`models.md`](models.md).

## Rendering

- Assistant replies are rendered as markdown: `**bold**`, `*italic*`,
  `` `inline code` ``, `~~strike~~`, links (the label is shown, the URL is
  hidden), ATX headings, bullet/ordered/task lists, blockquotes, tables, and
  fenced code as a box.  The raw markdown stays in the message sent back to
  the gateway; only the display buffer is transformed.
- With a Nerd Font, the header draws `nf-fa-cat` (U+EEED) before `Meong`;
  `--no-nerd` or `MEONG_NO_NERD` drops just those glyphs, while `--ascii`
  drops all non-ASCII chrome. The middle of the header is the chat title,
  generated once per chat from the first prompt by one extra request to the
  current model; before it arrives the slot reads `new chat`.
- Input supports UTF-8 and wide characters.
- Reasoning keeps its source line shape: a blank line separates paragraphs,
  bullet and ordered items hang their wrapped text under the marker, and ATX
  `#` markers are stripped before drawing.  Rows use the `│` rail; the last
  row closes with `╰─`.

## Context and footer

- Requests keep the newest ~200 KiB of user/assistant/tool text plus tool-call
  arguments, ids and tool names. The system prompt and tools array are outside
  that budget. Older turns are dropped, replaced by a one-line system note, and
  the footer shows `trimmed`; the visible transcript keeps everything until
  `/clear`. The newest user turn is kept whole even when it alone exceeds the
  budget, so the model always sees the current task and its tool results.
- The footer is two lines: the hint with `ctx N%` and `cache N%` on the first,
  the permission mode (`default`, `Read-Only`, `RWE`, or `RWEE`, bold blue)
  at the
  right end of
  the second,
  the full model id on the second. Clicking the model opens the capability
  card, same as `f2`; clicking the mode label (or `f3`) opens the mode
  picker (arrow keys choose, `enter` applies, `esc` keeps).
  `cache -` means the gateway omitted
  `usage.prompt_tokens_details.cached_tokens`; `cache 0%` means it reported a
  real zero.
- Each finished turn prints one `N tok | Xs` line at the bottom of its final
  response. Tokens and elapsed time are summed across the thinking and tool
  rounds of that turn; intermediate responses do not print their own line.
