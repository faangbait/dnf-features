#!/usr/bin/env bash

set -e
source dev-container-features-test-lib

# Exercises the pluginMarketplaces/plugins options. install.sh must hand them
# to postcreate.sh via options.env. The plugin side effects are deliberately
# not asserted: both loops in postcreate.sh are best-effort, so the contract
# under test is that the container still comes up and the CLI still works
# whether or not the plugin installs succeeded.
check "postCreate script is persisted and executable" test -x /usr/local/lib/dnf-features/claude/postcreate.sh
check "pluginMarketplaces option is persisted for postCreate" grep -qxF "PLUGINMARKETPLACES=anthropics/claude-plugins-official" /usr/local/lib/dnf-features/claude/options.env
check "plugins option is persisted for postCreate" grep -qxF "PLUGINS=chrome-devtools-mcp@claude-plugins-official" /usr/local/lib/dnf-features/claude/options.env
check "pluginScope defaults to local and is persisted for postCreate" grep -qxF "PLUGINSCOPE=local" /usr/local/lib/dnf-features/claude/options.env
check "workspace .claude is a mounted volume" sh -c "awk '\$2 ~ /\\/\\.claude\$/ {found=1} END {exit !found}' /proc/mounts"
check "plugin registry dir env var is set" sh -c 'test -n "$CLAUDE_CODE_PLUGIN_CACHE_DIR"'
check "plugin registry dir is a mounted volume outside the workspace" sh -c 'grep -qF " $CLAUDE_CODE_PLUGIN_CACHE_DIR " /proc/mounts'
check "Claude Code CLI is installed" sh -c "command -v claude"
check "Claude Code CLI runs" claude --version

reportResults
