# reasonix-opencode

An [opencode](https://opencode.ai) plugin that lets the primary agent delegate implementation work to DeepSeek via the [`reasonix`](https://github.com/esengine/deepseek-reasonix) CLI, using its own judgement about when to hand off. The primary agent stays the orchestrator and verifier; reasonix does the bulk labor (wide file-reading, mechanical edits, log triage, test scaffolding) at a fraction of the token cost.

This is the opencode port of [`reasonix-cc`](https://github.com/readandchedan/reasonix-cc) (the Claude Code version). The delegation model is identical; only the host integration differs.

The primary agent uses its own judgement to decide whether to delegate — it does not need an explicit `/delegate` command or the user's permission. Hand off implementation/coding work (especially mechanical, high-volume, or verifiable-after-the-fact tasks) to the `reasonix-rescue` subagent; keep architecture, ambiguous requirements, and anything where verifying ≈ re-deriving in the main loop.

## Install

1. Clone this repo anywhere:
   ```bash
   git clone <this-repo> ~/reasonix-opencode
   ```
2. Run the installer (idempotent — symlinks the agent, commands, and delegate wrapper into `~/.config/opencode/` and `~/.local/bin/`):
   ```bash
   cd ~/reasonix-opencode && ./install.sh
   ```
3. Install `reasonix` and run the setup wizard:
   ```bash
   reasonix setup          # creates ./reasonix.toml
   ```
4. Set your API key. Either export `DEEPSEEK_API_KEY` or let reasonix manage it in its home `.env`.
5. **Restart opencode** so the new agent and commands are discovered.
6. Run `/init` (the reasonix init command) to verify `reasonix.toml`, `AGENTS.md`, and the delegate wrapper are present.

### Project-scoped alternative

Instead of installing globally, you can drop the files into a single project:

```bash
cp agents/*.md   /path/to/project/.opencode/agents/
cp commands/*.md /path/to/project/.opencode/commands/
# keep scripts/ reachable, e.g.:
cp -r scripts /path/to/project/.opencode/reasonix-scripts
# and either add that dir to PATH or invoke by absolute path
```

opencode auto-discovers `.opencode/agents/**/*.md` and `.opencode/commands/**/*.md` — no manifest needed.

## Tier-routing table

| Tier | Use for | Who verifies |
|------|---------|--------------|
| **Flash** (`--model flash`) | Trivial/mechanical work: codemods, renames, boilerplate, log triage, simple test scaffolds, wide file reading. Roughly the Haiku tier. ≈3× cheaper than Pro. | Primary agent |
| **Pro** (`--model pro`) | Substantive implementation: non-trivial features from a spec, investigation synthesis, anything with ambiguity. Roughly the Sonnet tier — not dramatically cheaper than your own model, but offloads to an independent agentic loop and benefits from prefix-cache pricing on bursty delegations. | Primary agent |
| **Primary agent** (your model) | Judgement, orchestration, verification, architecture, ambiguous requirements — stays in the main loop. | — |

## How delegation gets triggered

The primary agent decides on its own — inspired by [Simon Willison's "use your judgement" note](https://simonwillison.net/2026/jul/3/judgement/) and the Claude Code team's tip: tell the model to use its own judgement about when to delegate to a lower-power model, rather than dictating a rigid rule. The `reasonix-rescue` subagent's description advertises itself for "implementation/coding tasks the primary agent judges cheaper to execute on DeepSeek", so the model can invoke it via the Task tool whenever it makes sense.

`/delegate` and `/investigate` stay as manual escape hatches — they force a delegation even when the model would otherwise do the work inline. They are not the only trigger.

To make the primary agent delegate proactively in every project, add a judgment-based rule to your global `~/.config/opencode/AGENTS.md` (or project `AGENTS.md`). A ready-made example:

```markdown
## Delegation to reasonix

For implementation and coding tasks, use your own judgement to decide whether to
delegate the work to reasonix (a DeepSeek-backed CLI) instead of doing it inline.
You do not need an explicit `/delegate` command or the user's permission — invoke
the `reasonix-rescue` subagent via the Task tool whenever your judgement says it
is the cheaper path.

Why delegate: DeepSeek Flash via reasonix is significantly cheaper per token than
your own model (roughly the Haiku tier — cheap, competent at volume, weaker at
reasoning), and is competent at mechanical coding work — codemods, boilerplate,
test scaffolding, log triage, wide file reading. It is weaker at reasoning-heavy
or ambiguous tasks; those stay with you. The bet pays off when the task is mostly
volume and the result is cheaply verifiable afterward.

How to choose a tier (Flash ≈ 3× cheaper than Pro; Pro ≈ 3-4× cheaper than your model):
- Flash: trivial/mechanical — codemods, renames, boilerplate, log triage, simple
  test scaffolds, wide file reading. Roughly the Haiku tier.
- Pro: substantive implementation — non-trivial features from a spec, investigation
  synthesis, anything with ambiguity. Roughly the Sonnet tier. Not dramatically
  cheaper than your own model, but offloads to an independent agentic loop and
  benefits from prefix-cache pricing on bursty delegations.
- Default to Pro when unsure; redoing a botched delegation costs more than the gap.

Worth delegating: mechanical implementation, boilerplate, test scaffolding, log
triage, wide file reading, codemods — anything where the result is cheaply
verifiable afterward (a passing test, a typecheck, a grep, a build).
Keep in the main loop: architecture, ambiguous requirements, design decisions,
data synthesis, auditing, security-sensitive changes, and anything where
verifying ≈ re-deriving.

After the digest returns, run the verification yourself and report pass/fail.
```

Then reference it from `opencode.json`:
```json
{ "instructions": ["AGENTS.md"] }
```

## How it maps to opencode

| reasonix-cc (Claude Code) | reasonix-opencode |
|---|---|
| `.claude-plugin/plugin.json` manifest | Not needed — opencode auto-discovers `agents/` and `commands/` |
| `commands/*.md` with `allowed-tools` | `commands/*.md` with `agent: reasonix-rescue` + `subtask: true` (keeps main context clean) |
| `agents/reasonix-rescue.md` (subagent) | `agents/reasonix-rescue.md` with `mode: subagent` + `permission` |
| `tools:` allow-list | `permission:` block (e.g. `edit: deny`, `bash: allow`) |
| `${CLAUDE_PLUGIN_ROOT}/scripts/...` | `reasonix-delegate.sh` self-locates via `BASH_SOURCE`; installed onto `PATH` by `install.sh` |

The `reasonix-rescue` subagent is read-only with respect to opencode's own edit tool (`edit: deny`) — reasonix performs edits on disk itself via its CLI. The primary agent then verifies the result with a test/typecheck/grep.

## Cache note

`reasonix` benefits from DeepSeek's server-side prefix cache. The frozen prefix is built from `AGENTS.md` plus the tool specifications, so keep `AGENTS.md` byte-stable. Delegations that are bursty (within the cache TTL) stay cheap because repeated one-shot `reasonix run` calls reuse the same cached prefix.

Run `scripts/cache-smoke-test.sh` (or `cache-smoke-test.sh` after install) to confirm cache warmth on your machine. It executes the same trivial call twice and compares the reported `cache_hit_tokens` / `cache_miss_tokens`; a warm cache shows call-2 with a high cache-hit fraction.

## Commands

- `/delegate <task>` — hand a coarse, verifiable task to reasonix and return a digest.
- `/delegate-plan <task>` — delegate a plan-driven implementation (markdown with verbatim code blocks) with plan-following guards: verbatim transcription, cross-file contract tracking, anchor tests, phased execution.
- `/investigate <question>` — read-only investigation; returns a digest with file:line pointers.
- `/init` — verify `reasonix.toml`, `AGENTS.md`, and the delegate wrapper are present; guide setup if not.

## Delegate wrapper flags

`reasonix-delegate.sh` accepts:

| Flag | Purpose |
|------|---------|
| `--model <pro\|flash>` | DeepSeek tier (required). Flash for mechanical work, Pro for reasoning. |
| `--plan-mode` | Prepend plan-following rules (verbatim transcription, cross-file contracts, anchor tests, phased execution) to the task. Use when delegating from a plan document with code blocks. |
| `--max-steps N` | Cap reasonix's agentic iterations (passthrough to `reasonix run --max-steps`). |
| `--verify-cmd "<cmd>"` | Run a verification command (e.g. `uv run pytest`, `npm test`) after reasonix finishes; include pass/fail in the output. Saves the primary agent a round-trip. |
| `--context-file <path>` | Prepend file contents as context. |
| `--metrics-file <path>` | Write JSON token/cache/cost summary to this path. |

After reasonix returns, the wrapper automatically appends a **file-change manifest** (`git diff --stat` + `git status --short`, if inside a git repo) and the **verification result** (if `--verify-cmd` was used) to the output. The primary agent sees what changed and whether it passed in one digest.

## Files

```
reasonix-opencode/
├── agents/
│   └── reasonix-rescue.md      # relay subagent (mode: subagent, edit: deny)
├── commands/
│   ├── delegate.md             # /delegate <task>  → reasonix-rescue
│   ├── delegate-plan.md        # /delegate-plan <task>  → reasonix-rescue (--plan-mode)
│   ├── investigate.md          # /investigate <q>  → reasonix-rescue (read-only)
│   └── init.md                 # /init — setup verification
├── scripts/
│   ├── reasonix-delegate.sh    # wrapper around `reasonix run` (--plan-mode, --max-steps, --verify-cmd)
│   └── cache-smoke-test.sh     # prefix-cache warmth check
└── install.sh                  # symlink into ~/.config/opencode + ~/.local/bin
```

## License

MIT
