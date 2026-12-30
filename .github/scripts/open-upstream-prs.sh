#!/usr/bin/env bash
# Opens or refreshes one pull request per Feature whose upstream versions moved.

set -euo pipefail

# This discards local changes, so it only runs on a CI runner.
[[ -n "${CI:-}" ]] || { echo "Run this from the upstream-versions workflow." >&2; exit 1; }

bot_email="github-actions[bot]@users.noreply.github.com"
base="$(git rev-parse HEAD)"
status=0

git config user.name "github-actions[bot]"
git config user.email "$bot_email"

for feature in github-cli kubectl-helm-minikube nvidia-cuda terraform; do
    branch="upstream/${feature}"

    git reset --quiet --hard "$base"
    if ! changes="$(.github/scripts/check-upstream-versions.py "$feature")"; then
        status=1
        continue
    fi
    [[ -n "$(git status --porcelain)" ]] || continue

    if git fetch --quiet origin "$branch" 2>/dev/null; then
        open="$(gh pr list --head "$branch" --state open --json number --jq length)"
        # Never overwrite a fix that someone pushed to an open PR.
        if [[ "$open" != "0" ]] && git log --format=%ae "${base}..FETCH_HEAD" | grep -qvxF "$bot_email"; then
            echo "::warning::${branch} has manual commits; merge or close its PR to resume updates."
            continue
        fi
        # Unchanged since the last run, whether that PR is still open or was closed.
        # A branch with no PR means creation failed last time, so carry on.
        if git diff --quiet FETCH_HEAD -- "src/${feature}" "test/${feature}" \
            && gh pr list --head "$branch" --state all --json headRefOid --jq '.[].headRefOid' \
                | grep -qxF "$(git rev-parse FETCH_HEAD)"; then
            continue
        fi
    fi

    title="chore(${feature}): update upstream versions"
    body="$(printf 'Pinned upstream versions moved:\n\n```\n%s\n```\n\nMerging publishes a new patch version of the Feature.' \
        "$changes")"

    git checkout --quiet -B "$branch"
    git add -A -- README.md src test
    git commit --quiet -m "$title"
    git push --quiet --force origin "$branch"

    if [[ "$(gh pr list --head "$branch" --state open --json number --jq length)" == "0" ]]; then
        gh pr create --base main --head "$branch" --title "$title" --body "$body"
    else
        gh pr edit "$branch" --body "$body"
    fi

    # Pushes made with GITHUB_TOKEN do not trigger workflows; dispatches do.
    gh workflow run test.yaml --ref "$branch"
    gh workflow run validate.yml --ref "$branch"
    git checkout --quiet --detach "$base"
done

git reset --quiet --hard "$base"

exit "$status"
