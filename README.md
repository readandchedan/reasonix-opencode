# reasonix-opencode

An [opencode](https://opencode.ai) plugin that delegates coarse, well-specified, easy-to-verify, high-volume tasks to DeepSeek via the [`reasonix`](https://github.com/esengine/deepseek-reasonix) CLI. opencode's primary agent stays the orchestrator and verifier; reasonix does the bulk labor (wide file-reading, mechanical edits, log triage, test scaffolding) at a fraction of the token cost.

This is the opencode port of [`reasonix-cc`](https://github.com/readandchedan/reasonix-cc) (the Claude Code version). The delegation model is identical; only the host integration differs.

Use it when the work is decomposable, verifiable by a test/typecheck/grep, and heavy enough that doing it inline would burn a lot of context. Keep architecture, ambiguous requirements, and anything where verifying ≈ re-deriving on the primary agent.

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
| **Flash** (`/delegate --model flash`) | Mechanical, high-volume, simple work: codemods, boilerplate, log triage, simple test scaffolds. | Primary agent |
| **Pro** (`/delegate --model pro`) | Reasoning-heavier delegated work: investigation synthesis, non-trivial implementation. | Primary agent |
| **Primary agent** (your model) | Orchestration, verification, architecture, ambiguous requirements — never delegated. | — |

## The delegation rule

> Only delegate work that is **(a)** decomposable, **(b)** cheaply verifiable by the primary agent — a passing test, a typecheck, a grep-checkable map — and **(c)** tonnage-heavy. Keep architecture, ambiguous requirements, and anything where verifying ≈ re-deriving on the primary agent.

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
- `/investigate <question>` — read-only investigation; returns a digest with file:line pointers.
- `/init` — verify `reasonix.toml`, `AGENTS.md`, and the delegate wrapper are present; guide setup if not.

## Files

```
reasonix-opencode/
├── agents/
│   └── reasonix-rescue.md      # relay subagent (mode: subagent, edit: deny)
├── commands/
│   ├── delegate.md             # /delegate <task>  → reasonix-rescue
│   ├── investigate.md          # /investigate <q>  → reasonix-rescue (read-only)
│   └── init.md                 # /init — setup verification
├── scripts/
│   ├── reasonix-delegate.sh    # wrapper around `reasonix run`
│   └── cache-smoke-test.sh     # prefix-cache warmth check
└── install.sh                  # symlink into ~/.config/opencode + ~/.local/bin
```

## License

MIT
