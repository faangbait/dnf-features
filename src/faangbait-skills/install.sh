#!/usr/bin/env bash

# shellcheck disable=SC1091
set -euo pipefail

REPO="faangbait/agent-skills"
SKILLS_DIR=/usr/local/share/agent-skills
SKILLS_REQUEST="${SKILLS:-}"

# Never installed through this Feature, however it is requested: it is baked
# into the base image, and a copy here would shadow or conflict with it.
EXCLUDED_SKILL="oci-env"

log() {
    echo "(*) $*"
}

fatal() {
    echo "(!) $*" >&2
    exit 1
}

[ "$(id -u)" -eq 0 ] || fatal "This Feature must be installed as root."
[ -r /etc/os-release ] || fatal "/etc/os-release is not readable; cannot identify the base image."

# Subshells keep os-release's ID, NAME, VERSION and friends out of this scope.
id="$(. /etc/os-release && printf '%s' "${ID:-}")"
id_like="$(. /etc/os-release && printf '%s' "${ID_LIKE:-}")"
if [[ "${id}" != "rhel" && "${id}" != "ubi" && "${id_like}" != *"rhel"* && "${id_like}" != *"fedora"* ]]; then
    fatal "This RHEL edition supports RHEL-compatible images only (detected ID=${id:-unknown})."
fi

if command -v dnf >/dev/null 2>&1; then
    PACKAGE_MANAGER="dnf"
elif command -v microdnf >/dev/null 2>&1; then
    PACKAGE_MANAGER="microdnf"
else
    fatal "Neither dnf nor microdnf is installed."
fi

log "Installing prerequisites with ${PACKAGE_MANAGER}."
if [ "${PACKAGE_MANAGER}" = "dnf" ]; then
    # --allowerasing lets curl replace the curl-minimal that ubi ships.
    dnf -y install --allowerasing ca-certificates curl jq tar gzip
else
    microdnf -y install ca-certificates curl jq tar gzip
fi

TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TEMP_DIR}"' EXIT

# --- Parse the request -----------------------------------------------------

# Feature options are strings that end up in URLs and paths, so accept nothing
# looser than the tag format the skills repository enforces.
SKILL_NAME_RE='^[a-z0-9]+(-[a-z0-9]+)*$'
SEMVER_RE='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'

install_all=false
requested=()      # skill names, in request order
pinned=()         # parallel to requested; "" means newest

read -r -a tokens <<<"${SKILLS_REQUEST}"
if [ "${#tokens[@]}" -eq 0 ]; then
    install_all=true
fi

for token in "${tokens[@]}"; do
    if [ "${token}" = "all" ]; then
        install_all=true
        continue
    fi

    name="${token%%@*}"
    version=""
    if [[ "${token}" == *@* ]]; then
        version="${token#*@}"
        version="${version#v}"
        [[ "${version}" =~ ${SEMVER_RE} ]] \
            || fatal "Invalid version in '${token}'. Use name@MAJOR.MINOR.PATCH."
    fi
    [[ "${name}" =~ ${SKILL_NAME_RE} ]] \
        || fatal "Invalid skill name '${name}'. Use lowercase letters, digits and hyphens."

    [ "${name}" != "${EXCLUDED_SKILL}" ] \
        || fatal "${EXCLUDED_SKILL} is part of the base image and must never be installed by this Feature."

    requested+=("${name}")
    pinned+=("${version}")
done

if "${install_all}" && [ "${#requested[@]}" -gt 0 ]; then
    fatal "'all' cannot be combined with named skills; list names only, or use 'all' alone."
fi

# --- Resolve releases ------------------------------------------------------

# Releases are tagged <skill>/vX.Y.Z and sorted by semantic version, never by
# publish date. The catalog has one row per release: skill, version, tar.gz URL,
# sha256 (empty when unknown).
catalog="${TEMP_DIR}/catalog.tsv"

# Preferred source: the GitHub releases API. One paginated listing resolves every
# skill and carries the SHA-256 digest of each asset. Unauthenticated calls are
# limited to 60 an hour per IP, which shared CI runners exhaust; any failure
# returns non-zero so the caller can fall back.
catalog_from_api() {
    local releases_file="${TEMP_DIR}/releases.json" page=1 page_file count
    echo '[]' > "${releases_file}"
    while :; do
        page_file="${TEMP_DIR}/page-${page}.json"
        curl -fsSL --retry 3 \
            -H "Accept: application/vnd.github+json" \
            "https://api.github.com/repos/${REPO}/releases?per_page=100&page=${page}" \
            -o "${page_file}" || return 1

        count="$(jq 'length' "${page_file}")" || return 1
        [ "${count}" -gt 0 ] || break

        jq -s 'add' "${releases_file}" "${page_file}" > "${releases_file}.next" || return 1
        mv "${releases_file}.next" "${releases_file}"
        [ "${count}" -eq 100 ] || break
        page=$((page + 1))
    done

    jq -r '
        .[]
        | select(.draft == false and .prerelease == false)
        | select(.tag_name | test("^[a-z0-9]+(-[a-z0-9]+)*/v(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)\\.(0|[1-9][0-9]*)$"))
        | (.tag_name | split("/v")) as $t
        | ($t[0]) as $skill
        | .assets[]
        | select(.name == ($skill + ".tar.gz"))
        | [$skill, $t[1], .browser_download_url, ((.digest // "") | ltrimstr("sha256:"))]
        | @tsv
    ' "${releases_file}" > "${catalog}" || return 1

    [ -s "${catalog}" ]
}

# Fallback: list tags through git's smart-HTTP ref advertisement and build the
# download URLs by convention. Neither request touches the API, so neither is
# rate limited, but there is no digest to verify and a tag without a published
# release only fails at download time.
catalog_from_tags() {
    local refs_file="${TEMP_DIR}/refs.bin"
    curl -fsSL --retry 3 \
        "https://github.com/${REPO}.git/info/refs?service=git-upload-pack" \
        -o "${refs_file}" || return 1

    # The advertisement is binary pkt-lines; splitting on every character a ref
    # name cannot contain leaves one ref per line. Peeled "^{}" entries and
    # non-semver tags fail the strict pattern and drop out.
    tr -c 'A-Za-z0-9/._^{}-' '\n' < "${refs_file}" \
        | grep -E '^refs/tags/[a-z0-9]+(-[a-z0-9]+)*/v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$' \
        | sort -u \
        | sed -E "s#^refs/tags/([^/]+)/v(.+)\$#\\1\t\\2\thttps://github.com/${REPO}/releases/download/\\1/v\\2/\\1.tar.gz\t#" \
        > "${catalog}" || return 1

    [ -s "${catalog}" ]
}

if ! catalog_from_api; then
    log "(!) Could not list releases of ${REPO} through the GitHub API (rate limit or network failure)."
    log "Falling back to tag listing; SHA-256 digests are unavailable, so archives will not be checksum-verified."
    catalog_from_tags \
        || fatal "Could not list releases of ${REPO}: the GitHub API failed and so did the tag listing."
fi

[ -s "${catalog}" ] || fatal "${REPO} has no published skill releases."

# Highest semantic version of a skill, or the exact pin if given.
lookup() {
    local skill="$1" version="$2"
    if [ -n "${version}" ]; then
        awk -F'\t' -v s="${skill}" -v v="${version}" '$1 == s && $2 == v { print; exit }' "${catalog}"
    else
        awk -F'\t' -v s="${skill}" '$1 == s { print }' "${catalog}" \
            | sort -t$'\t' -k2,2V | tail -n 1
    fi
}

if "${install_all}"; then
    requested=()
    pinned=()
    while IFS= read -r name; do
        requested+=("${name}")
        pinned+=("")
    done < <(cut -f1 "${catalog}" | grep -vxF "${EXCLUDED_SKILL}" | sort -u)
fi

# --- Install ---------------------------------------------------------------

mkdir -p "${SKILLS_DIR}"

for i in "${!requested[@]}"; do
    skill="${requested[$i]}"
    row="$(lookup "${skill}" "${pinned[$i]}")"
    if [ -z "${row}" ]; then
        available="$(cut -f1 "${catalog}" | grep -vxF "${EXCLUDED_SKILL}" | sort -u | tr '\n' ' ')"
        fatal "No release found for ${skill}${pinned[$i]:+@${pinned[$i]}}. Available skills: ${available}"
    fi

    IFS=$'\t' read -r _ version url sha256 <<<"${row}"
    log "Installing skill ${skill} ${version}"

    archive="${TEMP_DIR}/${skill}.tar.gz"
    curl -fsSL --retry 3 "${url}" -o "${archive}" \
        || fatal "Could not download ${url}"

    if [ -n "${sha256}" ]; then
        printf '%s  %s\n' "${sha256}" "${archive}" | sha256sum --check --status - \
            || fatal "SHA-256 verification failed for ${skill} ${version}."
    else
        log "GitHub published no digest for ${skill} ${version}; skipping checksum."
    fi

    # Every entry must live under <skill>/. This rejects absolute paths and
    # '..' components before anything is written.
    if tar -tzf "${archive}" | grep -Ev "^${skill}(/|\$)" | grep -q . \
        || tar -tzf "${archive}" | grep -Eq '(^|/)\.\.(/|$)'; then
        fatal "${skill} ${version} archive contains paths outside ${skill}/."
    fi

    extract_dir="${TEMP_DIR}/extract-${skill}"
    mkdir -p "${extract_dir}"
    tar -xzf "${archive}" --no-same-owner --no-same-permissions -C "${extract_dir}"
    [ -f "${extract_dir}/${skill}/SKILL.md" ] \
        || fatal "${skill} ${version} archive has no ${skill}/SKILL.md."

    # Never leave a half-replaced skill behind on reinstall.
    rm -rf "${SKILLS_DIR:?}/${skill}"
    mv "${extract_dir}/${skill}" "${SKILLS_DIR}/${skill}"
done

# Readable by whichever user the agents run as; executable bits survive for
# bundled helper scripts.
chmod -R a+rX,go-w "${SKILLS_DIR}"

"${PACKAGE_MANAGER}" clean all >/dev/null 2>&1 || true
rm -rf /var/cache/dnf /var/cache/yum

log "Installed ${#requested[@]} skill(s) into ${SKILLS_DIR}."
