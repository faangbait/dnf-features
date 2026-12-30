#!/usr/bin/env bash

set -e
source dev-container-features-test-lib

check "microdnf base image is in use" sh -c "command -v microdnf && ! command -v dnf"
check "libcudart is installed" test -n "$(find /usr/local/cuda/ -name 'libcudart.so.13' | head -n1)"
check "libcudnn is installed" sh -c "ldconfig -p | grep -q libcudnn.so.9"
check "cudnn.h is installed" test -f /usr/include/cudnn.h
check "NVTX headers are installed" test -d /usr/local/cuda/targets/x86_64-linux/include/nvtx3 -o -d /usr/local/cuda/targets/sbsa-linux/include/nvtx3
check "nvcc is installed" test -x /usr/local/cuda/bin/nvcc
check "nvcc runs" /usr/local/cuda/bin/nvcc --version
check "CUDA headers are installed" test -f /usr/local/cuda/include/cuda_runtime.h

reportResults
