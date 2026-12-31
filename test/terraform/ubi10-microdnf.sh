#!/usr/bin/env bash

set -e
source dev-container-features-test-lib

check "microdnf base image is in use" sh -c "command -v microdnf"
check "Terraform 1.17.3 is installed" sh -c "terraform version -json | grep -q '\"terraform_version\": \"1.17.3\"'"
check "Terraform tf alias is configured" grep -Fxq "alias tf=terraform" /etc/profile.d/tf-alias.sh
check "TFLint 0.66.0 is installed" sh -c "tflint --version | grep -q 'TFLint version 0.66.0'"
check "Terraform MCP Server 1.4.1 is installed" sh -c "terraform-mcp-server --version | grep -q '1.4.1'"

reportResults
