#!/usr/bin/env bash

set -e
source dev-container-features-test-lib

check "GitHub CLI is installed" gh --version
check "gh-dash extension is installed" sh -c "gh extension list | grep -q 'dlvhdr/gh-dash'"

reportResults
