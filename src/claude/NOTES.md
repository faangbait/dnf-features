## Workspace `.claude` volume

The feature mounts a per-container volume (`claude-workspace-${devcontainerId}`)
at `${containerWorkspaceFolder}/.claude`. It survives rebuilds of the same
dev container and is not shared with any other. With the default
`pluginScope` of `local`, plugin enablement is written there rather than into
the host project or into a config volume shared between containers.

## Plugin registry and cache

`CLAUDE_CODE_PLUGIN_CACHE_DIR` points at
`/var/lib/dnf-features/claude`, backed by a per-dev-container
`vsc-features-<devcontainerId>-claude-plugins` volume. Despite the name, Claude Code
treats it as the whole plugins root: `installed_plugins.json`, `known_marketplaces.json`,
`marketplaces/` and `cache/` all live there.

Enablement alone is not enough to isolate containers. `local`-scope installs also append a
`projectPath` record to `installed_plugins.json`, which otherwise sits in the shared config
directory (e.g. `/var/llms/claude/plugins`) and accumulates one record per workspace path.
Keeping the registry on its own volume stops that, at the cost of each container downloading
its own marketplaces and plugins once (they persist across rebuilds). The volume is mounted
outside `${containerWorkspaceFolder}`, which is the project's git repository.

## Agent skills

On container creation, each directory in `/usr/local/share/agent-skills/` is
symlinked to `/etc/claude-code/.claude/skills/<dir>`, so Claude Code picks it
up as a managed skill. This is best-effort (it needs root or `sudo`), skips
anything already present at the destination that is not a symlink, and is a
no-op when the source directory does not exist.

## Shared AGENTS.md

If `/usr/local/share/agentsmd/AGENTS.md` exists, it is symlinked to
`/etc/claude-code/CLAUDE.md` on container creation, so Claude Code loads it as
managed memory. Same rules as skills: best-effort, never replaces a real file,
no-op when the source is absent.
