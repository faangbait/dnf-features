Available versions of the AWS CLI can be found here: https://github.com/aws/aws-cli/blob/v2/CHANGELOG.rst.

## Persistent configuration

The remote user's `~/.aws` is a symlink to `/var/lib/dnf-features/aws-cli`, backed by a per-dev-container `vsc-features-<devcontainerId>-awscli-config` volume. Config, credentials and SSO tokens persist across rebuilds and are not shared with other dev containers.

## OS Support

- microdnf/dnf/yum package managers, or
- bring your own bash/curl/gpg/unzip
