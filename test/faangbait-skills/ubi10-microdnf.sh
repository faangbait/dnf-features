#!/usr/bin/env bash

set -e
source dev-container-features-test-lib

check "microdnf base image is in use" microdnf --help
check "skills directory exists" test -d /usr/local/share/agent-skills
check "ssml skill is installed" test -f /usr/local/share/agent-skills/ssml/SKILL.md
check "oci-env is never installed" sh -c "! test -e /usr/local/share/agent-skills/oci-env"
check "intree-memory skill is installed" test -f /usr/local/share/agent-skills/intree-memory/SKILL.md
check "bundled scripts keep their executable bit" test -x /usr/local/share/agent-skills/human-in-the-loop-runbook/scripts/send_escalation.sh
check "skills are readable by other users" sh -c "! find /usr/local/share/agent-skills -type f ! -perm -o=r | grep -q ."
check "every installed skill has a SKILL.md" sh -c 'for d in /usr/local/share/agent-skills/*/; do test -f "$d/SKILL.md" || exit 1; done'

reportResults
