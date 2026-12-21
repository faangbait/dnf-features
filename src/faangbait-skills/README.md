
# faangbait agent skills (RHEL) (faangbait-skills)

Installs skills from faangbait/agent-skills into /usr/local/share/agent-skills, where the claude, codex, grok, and opencode Features pick them up.

## Example Usage

```json
"features": {
    "ghcr.io/faangbait/dnf-features/faangbait-skills:1": {}
}
```

## Options

| Options Id | Description | Type | Default Value |
|-----|-----|-----|-----|
| skills | Space-separated skills to install, each optionally pinned as name@version (e.g. 'intree-memory@0.2.0'). Leave empty or set 'all' to install every skill that has a published release. Unpinned skills resolve to their newest release at install time and stay at that version on later rebuilds of the same layer. | string | - |

## How skills reach your agents

This Feature only installs skills. It downloads them from the
[`faangbait/agent-skills`](https://github.com/faangbait/agent-skills) GitHub
releases into `/usr/local/share/agent-skills/<skill>/`. The `claude`, `codex`,
`grok`, and `opencode` Features each expose that directory to their agent when
the container is created, so the order the Features are listed in does not
matter.

## Choosing skills

```jsonc
"ghcr.io/faangbait/dnf-features/faangbait-skills:1": {
    "skills": "intree-memory@0.2.0 write-like-sage"
}
```

- Empty (the default) or `all` installs every skill that has a release.
- `name` resolves to that skill's highest released semantic version at build
  time. The result is baked into the image layer, so it does not move on later
  rebuilds of the same layer.
- `name@X.Y.Z` pins an exact release.
- `all` cannot be combined with names, and an unknown skill or version fails
  the build instead of being skipped.

## Never install `oci-env`

`oci-env` is baked into the base image and must **never** be installed through
this Feature. `all` skips it, and naming it (`oci-env` or `oci-env@X.Y.Z`)
fails the build.

## Integrity

Each archive is verified against the SHA-256 digest GitHub publishes for the
release asset, and its entries must all sit under `<skill>/` before anything
is extracted. Releases are discovered through the unauthenticated GitHub API
(one to a few requests per build, against a limit of 60 per hour per IP).

Shared IPs such as CI runners can exhaust that limit. When the API call fails,
the install logs a warning and falls back to listing the repository's tags
over git's HTTP protocol and downloading from the release URLs, neither of
which is rate limited. That path has no digest to check, so the checksum step
is skipped (the archive-path check still applies). Builds that must never skip
verification should pin versions and run where the API is reachable.

## Skills with side effects

Installing `all` includes `human-in-the-loop-runbook`, whose bundled script
pages an external escalation endpoint with `curl` when an agent is stuck.
List skills explicitly if that is not wanted.


---

_Note: This file was auto-generated from the [devcontainer-feature.json](https://github.com/faangbait/dnf-features/blob/main/src/faangbait-skills/devcontainer-feature.json).  Add additional notes to a `NOTES.md`._
