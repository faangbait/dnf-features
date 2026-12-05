#!/usr/bin/env bash
#
# Run as this feature's postCreateCommand.

set -euo pipefail

config_dir=/var/lib/dnf-features/minikube

# The volume keeps the ownership it was first filled with, and the remote user's
# UID can differ from that after a rebuild. Claim it if needed.
if [ "$(stat -c %u "${config_dir}")" != "$(id -u)" ]; then
    sudo chown -R "$(id -u):$(id -g)" "${config_dir}" \
        || echo "(*) Could not take ownership of ${config_dir}; continuing."
fi
