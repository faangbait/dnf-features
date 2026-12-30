#!/usr/bin/env bash

set -e
source dev-container-features-test-lib

check "dnf base image is in use" sh -c "command -v dnf"
check "CUDA 13.5 is installed" test -d /usr/local/cuda-13.5
check "cuda symlink points at the requested version" test "$(readlink -f /usr/local/cuda)" = "/usr/local/cuda-13.5"
check "libcudart is installed" test -n "$(find /usr/local/cuda-13.5 -name 'libcudart.so.13' | head -n1)"
check "libcublas is installed" test -n "$(find /usr/local/cuda-13.5 -name 'libcublas.so.13' | head -n1)"
check "libcufft is installed" test -n "$(find /usr/local/cuda-13.5 -name 'libcufft.so.12' | head -n1)"
check "libraries are on the linker path" sh -c "ldconfig -p | grep -q libcudart.so.13"
check "NVIDIA repository is configured with signature checks" grep -q '^gpgcheck=1' /etc/yum.repos.d/cuda-rhel10.repo
check "cuDNN was not installed" sh -c "! rpm -q libcudnn9-cuda-13"
check "toolkit was not installed" sh -c "! rpm -q cuda-nvcc-13-5"

reportResults
