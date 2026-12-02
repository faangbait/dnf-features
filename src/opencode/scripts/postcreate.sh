#!/usr/bin/env bash
#
# Installed by install.sh to /usr/local/lib/dnf-features/opencode/ and run as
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
. /usr/local/lib/dnf-features/opencode/options.env

# The workspace .opencode directory is a per-container volume (see "mounts" in
# devcontainer-feature.json), so state opencode writes there neither lands in the
# host project nor reaches other containers. A new volume mounts root-owned;
# claim it so opencode can write without sudo.
workspace_dir="${PWD}/.opencode"
if [ -d "${workspace_dir}" ] && [ "$(stat -c %u "${workspace_dir}")" != "$(id -u)" ]; then
    sudo chown "$(id -u):$(id -g)" "${workspace_dir}" \
        || log "Could not take ownership of ${workspace_dir}; continuing."
fi

# Best-effort. Installing a plugin needs network, and may need credentials,
# neither of which is guaranteed at container creation; a transient failure
# must not fail the create. opencode plugins are npm packages with no
# marketplace step; --global records each one in the user's opencode.json.
for plugin in ${PLUGINS:-}; do
    log "Installing opencode plugin: ${plugin}"
    opencode plugin "${plugin}" --global </dev/null \
        || log "Could not install plugin ${plugin}; continuing."
done

# Shared agent skills. Other features and the image drop skill directories in
# /usr/local/share/agent-skills/<dir>; expose each to opencode by symlinking it
# into /etc/opencode/skills/<dir>. This runs here rather than at build time
# because those directories may be added by features that install after this
# one, or mounted at container start. It is best-effort: /etc needs root, and a
# skill that cannot be linked is logged and skipped rather than failing
# container creation.
skills_src=/usr/local/share/agent-skills
skills_dst=/etc/opencode/skills

as_root=""
[ "$(id -u)" = "0" ] || as_root="sudo"

if [ -d "${skills_src}" ]; then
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

# Shared instructions. Expose the common AGENTS.md at /etc/opencode/AGENTS.md.
# Best-effort and non-clobbering, like the skills above.
agents_src=/usr/local/share/agentsmd/AGENTS.md
agents_dst=/etc/opencode/AGENTS.md

if [ -f "${agents_src}" ]; then
    if [ -e "${agents_dst}" ] && [ ! -L "${agents_dst}" ]; then
        log "${agents_dst} exists and is not a symlink; leaving it."
    else
        log "Linking ${agents_src} to ${agents_dst}"
        { ${as_root} mkdir -p "$(dirname "${agents_dst}")" \
            && ${as_root} ln -sfn "${agents_src}" "${agents_dst}"; } \
            || log "Could not link ${agents_dst}; continuing."
    fi
fi
