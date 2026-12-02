## Workspace `.opencode` volume

The feature mounts a per-container volume (`opencode-workspace-${devcontainerId}`)
at `${containerWorkspaceFolder}/.opencode`. It survives rebuilds of the same
dev container and is not shared with any other, so project-level opencode state is
kept out of the host project and out of any config volume shared between
containers.

## Agent skills

On container creation, each directory in `/usr/local/share/agent-skills/` is
symlinked to `/etc/opencode/skills/<dir>`. Best-effort (needs root or `sudo`),
never replaces a real file or directory at the destination, and a no-op when
the source directory does not exist.

## Shared AGENTS.md

If `/usr/local/share/agentsmd/AGENTS.md` exists, it is symlinked to
`/etc/opencode/AGENTS.md` on container creation. Same rules as skills:
best-effort, never replaces a real file, no-op when the source is absent.
