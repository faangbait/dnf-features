#!/usr/bin/env bash
#-------------------------------------------------------------------------------------------------------------
# Derived from devcontainers/features src/github-cli.
# Copyright (c) Microsoft Corporation. All rights reserved.
# Licensed under the MIT License. See https://go.microsoft.com/fwlink/?linkid=2090316 for license information.
#-------------------------------------------------------------------------------------------------------------

set -euo pipefail

CLI_VERSION="${VERSION:-latest}"
EXTENSIONS="${EXTENSIONS:-}"
GITHUB_CLI_LAST_KNOWN_VERSION="2.108.0"
FEATURE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log() {
    echo "(*) $*"
}

fatal() {
    echo "(!) $*" >&2
    exit 1
}

if [ "$(id -u)" -ne 0 ]; then
    fatal "This Feature must be installed as root."
fi

# shellcheck disable=SC1091
. /etc/os-release
if [[ "${ID:-}" != "rhel" && "${ID:-}" != "ubi" && "${ID_LIKE:-}" != *"rhel"* && "${ID_LIKE:-}" != *"fedora"* ]]; then
    fatal "This RHEL edition supports RHEL-compatible images only (detected ID=${ID:-unknown})."
fi

install_redhat_packages() {
    # Also used for the cleanup at the end of the script.
    PACKAGE_MANAGER=microdnf
    if type microdnf >/dev/null 2>&1; then
        PACKAGE_MANAGER=microdnf
    elif type tdnf >/dev/null 2>&1; then
        PACKAGE_MANAGER=tdnf
    elif type dnf >/dev/null 2>&1; then
        PACKAGE_MANAGER=dnf
    elif type yum >/dev/null 2>&1; then
        PACKAGE_MANAGER=yum
    else
        fatal "Unable to find 'microdnf', 'tdnf', 'dnf', or 'yum' package manager."
    fi

    local package_list=(bash-completion ca-certificates curl git-core gzip tar)
    local missing_packages=()
    local package
    for package in "${package_list[@]}"; do
        if ! rpm -q "${package}" >/dev/null 2>&1; then
            missing_packages+=("${package}")
        fi
    done

    if [ "${#missing_packages[@]}" -gt 0 ]; then
        echo "Packages to verify are installed: ${missing_packages[*]}"
        echo "Running ${PACKAGE_MANAGER} install..."

        local flags=("--setopt=install_weak_deps=0" "--setopt=keepcache=1" "--nodocs")

        if [ "${PACKAGE_MANAGER}" = "dnf" ]; then
            flags+=("--allowerasing")
        fi

        "${PACKAGE_MANAGER}" -y install "${flags[@]}" "${missing_packages[@]}"
    fi
}

case "$(uname -m)" in
    x86_64 | amd64)
        RELEASE_ARCH="amd64"
        ;;
    aarch64 | arm64)
        RELEASE_ARCH="arm64"
        ;;
    *)
        fatal "The GitHub CLI is not supported on architecture $(uname -m) by this Feature."
        ;;
esac

is_latest_alias() {
    case "$1" in
        latest | current | lts | stable) return 0 ;;
        *) return 1 ;;
    esac
}

# Dev Container Feature options are strings, so reject characters that could
# alter a release URL or archive name. A leading v is accepted for convenience.
require_full_version() {
    local requested="${1#v}"
    [[ "${requested}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] \
        || fatal "Invalid GitHub CLI version: $1. Use latest, none, or a full version such as ${GITHUB_CLI_LAST_KNOWN_VERSION}."
    printf '%s' "${requested}"
}

# Resolves "latest" from the release redirect, which is not subject to the GitHub
# REST API rate limit, and falls back to a known-good release if that fails.
resolve_latest_version() {
    local effective_url
    local version

    effective_url="$(curl -fsSL --connect-timeout 10 --max-time 30 -o /dev/null -w '%{url_effective}' \
        "https://github.com/cli/cli/releases/latest" 2>/dev/null || true)"
    version="${effective_url##*/v}"
    if [[ ! "${version}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        log "Could not resolve the latest GitHub CLI release; using known-good ${GITHUB_CLI_LAST_KNOWN_VERSION}." >&2
        version="${GITHUB_CLI_LAST_KNOWN_VERSION}"
    fi
    printf '%s' "${version}"
}

# Resolve the user the extensions are installed for, mirroring the other Features.
resolve_username() {
    local username="${USERNAME:-${_REMOTE_USER:-automatic}}"
    local candidate

    if [ "${username}" = "auto" ] || [ "${username}" = "automatic" ]; then
        username=""
        for candidate in vscode node codespace "$(awk -F: '$3 == 1000 { print $1; exit }' /etc/passwd)"; do
            if [ -n "${candidate}" ] && id -u "${candidate}" >/dev/null 2>&1; then
                username="${candidate}"
                break
            fi
        done
        username="${username:-root}"
    elif [ "${username}" = "none" ] || ! id -u "${username}" >/dev/null 2>&1; then
        username="root"
    fi
    printf '%s' "${username}"
}

install_extensions() {
    local extensions_script="${FEATURE_DIR}/scripts/install-extensions.sh"
    local username
    username="$(resolve_username)"

    if [ "${username}" = "root" ]; then
        EXTENSIONS="${EXTENSIONS}" bash "${extensions_script}"
        return
    fi

    su \
        --login \
        --whitelist-environment=GH_TOKEN,GITHUB_TOKEN \
        --command "EXTENSIONS=$(printf '%q' "${EXTENSIONS}") USERNAME=$(printf '%q' "${username}") INSTALL_EXTENSIONS=true bash '${extensions_script}'" \
        "${username}"
    # Root still needs the "gh extension list" wrapper.
    INSTALL_EXTENSIONS=false bash "${extensions_script}"
}

# "mounts" cannot refer to the remote user's home, so the config volume mounts at
# a fixed path and ~/.config/gh links to it.
link_config_volume() {
    local config_dir=/var/lib/dnf-features/github-cli
    local user="${_REMOTE_USER:-root}"
    local user_home="${_REMOTE_USER_HOME:-/root}"
    local gh_dir="${user_home}/.config/gh"
    local group
    group="$(id -g "${user}")"

    # Created separately so that a new ~/.config does not stay owned by root.
    if [ ! -d "${user_home}/.config" ]; then
        install -d -o "${user}" -g "${group}" "${user_home}/.config"
    fi
    mkdir -p "${config_dir}"

    # Keep any config the image already has; an empty volume is seeded from it.
    if [ -d "${gh_dir}" ] && [ ! -L "${gh_dir}" ]; then
        cp -a "${gh_dir}/." "${config_dir}/"
        rm -rf "${gh_dir}"
    fi
    ln -sfn "${config_dir}" "${gh_dir}"

    chown -R "${user}:${group}" "${config_dir}"
    chown -h "${user}:${group}" "${gh_dir}"
    chmod 0700 "${config_dir}"

    install -D -m 0755 "${FEATURE_DIR}/scripts/postcreate.sh" \
        /usr/local/lib/dnf-features/github-cli/postcreate.sh
}

if [ "${CLI_VERSION}" != "none" ]; then
    if ! is_latest_alias "${CLI_VERSION}"; then
        CLI_VERSION="$(require_full_version "${CLI_VERSION}")"
    fi

    install_redhat_packages
    mkdir -p /etc/bash_completion.d

    TEMP_DIR="$(mktemp -d)"
    trap 'rm -rf "${TEMP_DIR}"' EXIT

    if is_latest_alias "${CLI_VERSION}"; then
        CLI_VERSION="$(resolve_latest_version)"
    fi

    ASSET="gh_${CLI_VERSION}_linux_${RELEASE_ARCH}.tar.gz"
    RELEASE_URL="https://github.com/cli/cli/releases/download/v${CLI_VERSION}"
    ARCHIVE="${TEMP_DIR}/${ASSET}"

    log "Installing GitHub CLI ${CLI_VERSION}."
    curl -fsSL "${RELEASE_URL}/${ASSET}" -o "${ARCHIVE}" \
        || fatal "Could not download ${ASSET}. Check that GitHub CLI ${CLI_VERSION} exists."

    CHECKSUMS="${TEMP_DIR}/checksums.txt"
    curl -fsSL "${RELEASE_URL}/gh_${CLI_VERSION}_checksums.txt" -o "${CHECKSUMS}"
    CHECKSUM="$(awk -v asset="${ASSET}" '{ name=$2; sub(/^\*/, "", name); if (name == asset) { print $1; exit } }' "${CHECKSUMS}")"
    [[ "${CHECKSUM}" =~ ^[0-9a-fA-F]{64}$ ]] || fatal "No SHA-256 checksum was published for ${ASSET}."
    printf '%s  %s\n' "${CHECKSUM}" "${ARCHIVE}" | sha256sum --check --status - \
        || fatal "SHA-256 verification failed for ${ASSET}."

    tar -xzf "${ARCHIVE}" -C "${TEMP_DIR}"
    EXTRACTED="${TEMP_DIR}/gh_${CLI_VERSION}_linux_${RELEASE_ARCH}"
    [ -f "${EXTRACTED}/bin/gh" ] || fatal "${ASSET} did not contain the gh binary."

    # /usr/bin matches the upstream package location, which leaves /usr/local/bin
    # free for the "gh extension list" wrapper written by install-extensions.sh.
    install -m 0755 "${EXTRACTED}/bin/gh" /usr/bin/gh
    if [ -d "${EXTRACTED}/share/man/man1" ]; then
        install -d /usr/local/share/man/man1
        install -m 0644 "${EXTRACTED}"/share/man/man1/*.1 /usr/local/share/man/man1/
    fi
    gh completion -s bash > /etc/bash_completion.d/gh
    install -d /usr/local/share/zsh/site-functions
    gh completion -s zsh > /usr/local/share/zsh/site-functions/_gh
elif [ -n "${EXTENSIONS}" ]; then
    fatal "The extensions option requires the GitHub CLI; set version to latest or a release version."
fi

if [ -n "${EXTENSIONS}" ]; then
    install_extensions
fi

# After the extensions, which may write gh config of their own.
link_config_volume

if [ -n "${PACKAGE_MANAGER:-}" ]; then
    "${PACKAGE_MANAGER}" clean all >/dev/null 2>&1 || true
fi
rm -rf /var/cache/dnf /var/cache/yum

log "GitHub CLI installation complete."
