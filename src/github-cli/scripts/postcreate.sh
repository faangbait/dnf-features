#!/usr/bin/env bash
#
# Run as this feature's postCreateCommand.

set -euo pipefail

config_dir=/var/lib/dnf-features/github-cli

# The volume is shared between containers and keeps the ownership it was last
# given, which can differ from this remote user's UID. Claim it if needed.
if [ "$(id -u)" != "0" ] && [ "$(stat -c %u "${config_dir}")" != "$(id -u)" ]; then
    sudo chown -R "$(id -u):$(id -g)" "${config_dir}" \
        || echo "(*) Could not take ownership of ${config_dir}; continuing."
fi
