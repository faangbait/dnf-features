## Workspace `.claude` volume

The feature mounts a per-container volume (`claude-workspace-${devcontainerId}`)
at `${containerWorkspaceFolder}/.claude`. It survives rebuilds of the same
dev container and is not shared with any other. With the default
`pluginScope` of `local`, plugin enablement is written there rather than into
the host project or into a config volume shared between containers.

## Agent skills

On container creation, each directory in `/usr/local/share/agent-skills/` is
symlinked to `/etc/claude-code/.claude/skills/<dir>`, so Claude Code picks it
up as a managed skill. This is best-effort (it needs root or `sudo`), skips
anything already present at the destination that is not a symlink, and is a
no-op when the source directory does not exist.
