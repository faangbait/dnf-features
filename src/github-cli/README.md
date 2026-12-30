
# GitHub CLI (RHEL) (github-cli)

Installs the GitHub CLI (gh) from its official release archives on RHEL-compatible images.

## Example Usage

```json
"features": {
    "ghcr.io/faangbait/dnf-features/github-cli:1": {}
}
```

## Options

| Options Id | Description | Type | Default Value |
|-----|-----|-----|-----|
| version | Select version of the GitHub CLI, if not latest. | string | latest |
| extensions | Comma-separated list of GitHub CLI extensions to install (e.g. 'dlvhdr/gh-dash,github/gh-aw'). | string | - |

## Installation source

The GitHub CLI is installed from the official `cli/cli` release archive for the container's architecture (amd64 or arm64) and verified against the SHA-256 checksums published with the release. The binary is installed to `/usr/bin/gh`, with bash and zsh completions and man pages.

`version` accepts `latest`, `none`, or a full release version such as `2.108.0`. `latest` is resolved from the `cli/cli` release redirect when the image is built, so it can change without a release of this Feature collection; if it cannot be resolved, a known-good release is used. Partial versions such as `2.108` are not supported.

Unlike the upstream Feature, this one does not use the `apt` repository and has no `installDirectlyFromGitHubRelease` option; the release archive is always used. `git-core` is installed as a prerequisite because `gh` calls the `git` binary.

## OS Support

RHEL-compatible images with `dnf` or `microdnf`, such as `registry.access.redhat.com/ubi10/ubi` and `registry.access.redhat.com/ubi10/ubi-minimal`.

## Shared configuration

`GH_CONFIG_DIR` is set to `/var/lib/dnf-features/github-cli`, where the `vsc-features-gh-config` volume is mounted. Shells that reset the environment, such as `su -` or `sudo`, do not see it and use `~/.config/gh` instead. The volume is shared by every dev container on the host that uses this Feature, so you only need to run `gh auth login` once.

- Containers have no system keyring, so `gh` stores the token in plain text in this volume. Every container that mounts it can read and use that token.
- On creation, a non-root remote user takes ownership of the volume (this needs `sudo`). Containers that share it should use the same UID.

## Extensions

If you set the `extensions` option, the Feature will install each comma-separated entry. Extensions are installed for the most appropriate non-root user (based on `USERNAME` / `_REMOTE_USER`), with a fallback to `root`.

Private extensions can be installed when `GH_TOKEN` or `GITHUB_TOKEN` is available during Feature installation. The token is forwarded to the selected non-root user and used through the GitHub CLI Git credential helper.


---

_Note: This file was auto-generated from the [devcontainer-feature.json](https://github.com/faangbait/dnf-features/blob/main/src/github-cli/devcontainer-feature.json).  Add additional notes to a `NOTES.md`._
