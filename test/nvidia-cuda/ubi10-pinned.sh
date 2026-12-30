#!/usr/bin/env bash

set -e
source dev-container-features-test-lib

check "CUDA 13.0 is installed" test -d /usr/local/cuda-13.0
check "cuda symlink points at the requested version" test "$(readlink -f /usr/local/cuda)" = "/usr/local/cuda-13.0"
check "cuDNN is pinned" sh -c "rpm -q libcudnn9-cuda-13 | grep -q '9.28.1.4'"
check "NVTX is installed" rpm -q cuda-nvtx-13-0
check "toolkit was not installed" sh -c "! rpm -q cuda-nvcc-13-0"

reportResults
