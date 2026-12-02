#!/usr/bin/env bash

set -e
source dev-container-features-test-lib

check "ssml skill is installed" test -f /usr/local/share/agent-skills/ssml/SKILL.md
check "intree-memory skill is installed" test -f /usr/local/share/agent-skills/intree-memory/SKILL.md
check "unrequested skills are not installed" sh -c "! test -e /usr/local/share/agent-skills/write-like-sage"
check "exactly the requested skills are installed" sh -c '[ "$(ls /usr/local/share/agent-skills | wc -l)" = 2 ]'

reportResults
