#!/usr/bin/env bash

set -e
source dev-container-features-test-lib

check "microdnf base image is in use" sh -c "command -v microdnf"
check "GitHub CLI 2.101.0 is installed" sh -c "gh --version | grep -q 'gh version 2.101.0'"

reportResults
