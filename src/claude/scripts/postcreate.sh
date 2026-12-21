#!/usr/bin/env bash
#
# Installed by install.sh to /usr/local/lib/dnf-features/claude/ and run as
# this feature's postCreateCommand, since the build-time scripts/ directory
# this file ships from does not survive into the running container.

set -euo pipefail

# Deliberately standalone. agent-common.sh is a build-time, root-only library
# -- require_rhel_root and install_redhat_packages both fail as the container
# user -- so this script carries its own log rather than sourcing it.
log() {
    echo "(*) $*"
}

# Written by install.sh: Feature options are not in this script's environment.
# shellcheck disable=SC1091
. /usr/local/lib/dnf-features/claude/options.env

# The workspace .claude directory is a per-container volume (see "mounts" in
# devcontainer-feature.json), so plugin enablement written there with local
# scope neither lands in the host project nor reaches other containers. A new
# volume mounts root-owned; claim it so claude can write without sudo.
workspace_claude="${PWD}/.claude"
if [ -d "${workspace_claude}" ] && [ "$(stat -c %u "${workspace_claude}")" != "$(id -u)" ]; then
    sudo chown "$(id -u):$(id -g)" "${workspace_claude}" \
        || log "Could not take ownership of ${workspace_claude}; continuing."
fi

# The plugin registry (installed_plugins.json), marketplaces and cache live on a
# per-container volume, located by CLAUDE_CODE_PLUGIN_CACHE_DIR (set through the
# feature's containerEnv). Without it a "local" install would append a
# projectPath record to the registry in the shared config directory for every
# container. Claim the volume if its ownership differs from ours.
plugins_dir="${CLAUDE_CODE_PLUGIN_CACHE_DIR:-}"
if [ -z "${plugins_dir}" ]; then
    log "CLAUDE_CODE_PLUGIN_CACHE_DIR is not set; plugins will use the shared config directory."
elif [ -d "${plugins_dir}" ] && [ "$(stat -c %u "${plugins_dir}")" != "$(id -u)" ]; then
    sudo chown "$(id -u):$(id -g)" "${plugins_dir}" \
        || log "Could not take ownership of ${plugins_dir}; continuing."
fi

# Both loops are best-effort. Adding a marketplace and installing a plugin
# need network, and may need credentials, neither of which is guaranteed at
# container creation; a transient failure must not fail the create.
#
# Both use the same scope. The marketplace clone is per-container regardless, but
# --scope decides where the declaration is written; at user scope it would land in
# the config directory that containers sharing a volume (/var/llms) all read.
for marketplace in ${PLUGINMARKETPLACES:-}; do
    log "Adding Claude Code plugin marketplace: ${marketplace}"
    claude plugin marketplace add "${marketplace}" --scope "${PLUGINSCOPE:-local}" \
        || log "Could not add marketplace ${marketplace}; continuing."
done

# Plugins default to local scope: user scope writes enablement into the config
# directory, which containers sharing a volume (/var/llms) all read.
for plugin in ${PLUGINS:-}; do
    log "Installing Claude Code plugin: ${plugin}"
    claude plugin install "${plugin}" --scope "${PLUGINSCOPE:-local}" \
        || log "Could not install plugin ${plugin}; continuing."
done

# Shared agent skills. Other features and the image drop skill directories in
# /usr/local/share/agent-skills/<dir>; expose each to Claude Code as a managed
# skill by symlinking it into /etc/claude-code/.claude/skills/<dir>. This runs
# here rather than at build time because those directories may be added by
# features that install after this one, or mounted at container start. It is
# best-effort: /etc needs root, and a skill that cannot be linked is logged and
# skipped rather than failing container creation.
skills_src=/usr/local/share/agent-skills
skills_dst=/etc/claude-code/.claude/skills

if [ -d "${skills_src}" ]; then
    as_root=""
    [ "$(id -u)" = "0" ] || as_root="sudo"

    ${as_root} mkdir -p "${skills_dst}" \
        || log "Could not create ${skills_dst}; skipping agent skills."

    if [ -d "${skills_dst}" ]; then
        for skill in "${skills_src}"/*/; do
            [ -d "${skill}" ] || continue
            name="$(basename "${skill}")"
            target="${skills_dst}/${name}"

            # Never clobber a real skill; only refresh our own symlinks.
            if [ -e "${target}" ] && [ ! -L "${target}" ]; then
                log "${target} exists and is not a symlink; leaving it."
                continue
            fi

            log "Linking agent skill: ${name}"
            ${as_root} ln -sfn "${skills_src}/${name}" "${target}" \
                || log "Could not link skill ${name}; continuing."
        done
    fi
fi

# Shared instructions. Expose the common AGENTS.md as Claude Code's managed
# CLAUDE.md. Best-effort and non-clobbering, like the skills above.
agents_src=/usr/local/share/agentsmd/AGENTS.md
agents_dst=/etc/claude-code/CLAUDE.md

if [ -f "${agents_src}" ]; then
    as_root=""
    [ "$(id -u)" = "0" ] || as_root="sudo"

    if [ -e "${agents_dst}" ] && [ ! -L "${agents_dst}" ]; then
        log "${agents_dst} exists and is not a symlink; leaving it."
    else
        log "Linking ${agents_src} to ${agents_dst}"
        { ${as_root} mkdir -p "$(dirname "${agents_dst}")" \
            && ${as_root} ln -sfn "${agents_src}" "${agents_dst}"; } \
            || log "Could not link ${agents_dst}; continuing."
    fi
fi
