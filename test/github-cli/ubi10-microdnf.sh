#!/usr/bin/env bash

set -e
source dev-container-features-test-lib

check "microdnf base image is in use" sh -c "command -v microdnf"
check "GitHub CLI is installed" gh --version
check "gh is in /usr/bin" test -x /usr/bin/gh
check "git is installed" git --version
check "bash completion is installed" test -s /etc/bash_completion.d/gh
check "zsh completion is installed" test -s /usr/local/share/zsh/site-functions/_gh
check "GH_CONFIG_DIR points to the volume" sh -c 'test "$GH_CONFIG_DIR" = /var/lib/dnf-features/github-cli'
check "~/.config/gh is not a symlink" sh -c 'test ! -L "$HOME/.config/gh"'
check "gh config volume is writable" sh -c 'f=$(mktemp -p /var/lib/dnf-features/github-cli) && rm "$f"'

reportResults
