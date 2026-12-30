#!/usr/bin/env bash
#-------------------------------------------------------------------------------------------------------------
# Derived from devcontainers/features src/nvidia-cuda.
# Copyright (c) Microsoft Corporation. All rights reserved.
# Licensed under the MIT License. See https://go.microsoft.com/fwlink/?linkid=2090316 for license information.
#-------------------------------------------------------------------------------------------------------------

set -euo pipefail

INSTALL_CUDNN="${INSTALLCUDNN:-false}"
INSTALL_CUDNNDEV="${INSTALLCUDNNDEV:-false}"
INSTALL_NVTX="${INSTALLNVTX:-false}"
INSTALL_TOOLKIT="${INSTALLTOOLKIT:-false}"
CUDA_VERSION="${CUDAVERSION:-13.5}"
CUDNN_VERSION="${CUDNNVERSION:-automatic}"

log() {
    echo "(*) $*"
}

fatal() {
    echo "(!) $*" >&2
    exit 1
}

if [ "$(id -u)" -ne 0 ]; then
    fatal "This Feature must be installed as root."
fi

# shellcheck disable=SC1091
. /etc/os-release
if [[ "${ID:-}" != "rhel" && "${ID:-}" != "ubi" && "${ID_LIKE:-}" != *"rhel"* && "${ID_LIKE:-}" != *"fedora"* ]]; then
    fatal "This RHEL edition supports RHEL-compatible images only (detected ID=${ID:-unknown})."
fi

# NVIDIA publishes one repository per EL major version. Only EL 10 is wired up here.
EL_MAJOR="${VERSION_ID%%.*}"
if [ "${EL_MAJOR}" != "10" ]; then
    fatal "This Feature targets RHEL 10 compatible images (detected VERSION_ID=${VERSION_ID:-unknown})."
fi

if command -v dnf >/dev/null 2>&1; then
    PACKAGE_MANAGER="dnf"
elif command -v microdnf >/dev/null 2>&1; then
    PACKAGE_MANAGER="microdnf"
else
    fatal "Neither dnf nor microdnf is installed."
fi

# NVIDIA names the aarch64 (Arm server) repository "sbsa".
case "$(uname -m)" in
    x86_64 | amd64)
        NVIDIA_ARCH="x86_64"
        ;;
    aarch64 | arm64)
        NVIDIA_ARCH="sbsa"
        ;;
    *)
        fatal "NVIDIA CUDA is not supported on architecture $(uname -m) by this Feature."
        ;;
esac

# Dev Container Feature options are strings, so reject anything that could alter
# a package name or the repository definition.
[[ "${CUDA_VERSION}" =~ ^[0-9]+\.[0-9]+$ ]] \
    || fatal "Invalid cudaVersion: ${CUDA_VERSION}. Use a major.minor version such as 13.5."
CUDA_MAJOR="${CUDA_VERSION%%.*}"
CUDA_PKG_SUFFIX="${CUDA_VERSION/./-}"
if [ "${CUDA_MAJOR}" -lt 13 ]; then
    fatal "NVIDIA's RHEL 10 repository only provides CUDA 13.0 and newer (requested CUDA ${CUDA_VERSION})."
fi

if [ "${CUDNN_VERSION}" != "automatic" ]; then
    [[ "${CUDNN_VERSION}" =~ ^9\.[0-9]+\.[0-9]+\.[0-9]+$ ]] \
        || fatal "Invalid cudnnVersion: ${CUDNN_VERSION}. Use automatic or a full cuDNN 9 version such as 9.29.0.40."
fi

REPO_URL="https://developer.download.nvidia.com/compute/cuda/repos/rhel${EL_MAJOR}/${NVIDIA_ARCH}"
REPO_FILE="/etc/yum.repos.d/cuda-rhel${EL_MAJOR}.repo"

log "Installing prerequisites with ${PACKAGE_MANAGER}."
"${PACKAGE_MANAGER}" -y install ca-certificates

log "Configuring the NVIDIA CUDA repository for ${NVIDIA_ARCH}."
cat > "${REPO_FILE}" <<REPO
[cuda-rhel${EL_MAJOR}]
name=NVIDIA CUDA (rhel${EL_MAJOR} ${NVIDIA_ARCH})
baseurl=${REPO_URL}
enabled=1
gpgcheck=1
gpgkey=${REPO_URL}/CDF6BA43.pub
REPO

PACKAGES=("cuda-libraries-${CUDA_PKG_SUFFIX}")

if [ "${INSTALL_CUDNN}" = "true" ]; then
    PACKAGES+=("libcudnn9-cuda-${CUDA_MAJOR}")
fi
if [ "${INSTALL_CUDNNDEV}" = "true" ]; then
    PACKAGES+=("libcudnn9-devel-cuda-${CUDA_MAJOR}")
fi
if [ "${INSTALL_NVTX}" = "true" ]; then
    PACKAGES+=("cuda-nvtx-${CUDA_PKG_SUFFIX}")
fi
if [ "${INSTALL_TOOLKIT}" = "true" ]; then
    # This is the cuda-toolkit metapackage minus cuda-visual-tools. The Nsight
    # Systems and Nsight Compute GUIs it brings in need X11/Qt libraries
    # (libxkbcommon-x11, libxcb-*) that the UBI repositories do not provide, so the
    # metapackage cannot be installed on UBI images.
    PACKAGES+=(
        "cuda-compiler-${CUDA_PKG_SUFFIX}"
        "cuda-libraries-devel-${CUDA_PKG_SUFFIX}"
        "cuda-nvml-devel-${CUDA_PKG_SUFFIX}"
        "cuda-command-line-tools-${CUDA_PKG_SUFFIX}"
        "gds-tools-${CUDA_PKG_SUFFIX}"
    )
fi

# Pin the cuDNN packages to the requested version. The CUDA packages are pinned
# by the version in their name.
INSTALL_SPECS=()
for package in "${PACKAGES[@]}"; do
    if [[ "${package}" == libcudnn9-* && "${CUDNN_VERSION}" != "automatic" ]]; then
        INSTALL_SPECS+=("${package}-${CUDNN_VERSION}")
    else
        INSTALL_SPECS+=("${package}")
    fi
done

log "Installing ${INSTALL_SPECS[*]}."
"${PACKAGE_MANAGER}" -y install "${INSTALL_SPECS[@]}" \
    || fatal "Could not install ${INSTALL_SPECS[*]}. Check that CUDA ${CUDA_VERSION} (and cuDNN ${CUDNN_VERSION}) exist for ${NVIDIA_ARCH} at ${REPO_URL}."

# microdnf can report success for a package it did not find, so confirm.
for package in "${PACKAGES[@]}"; do
    rpm -q "${package}" >/dev/null 2>&1 \
        || fatal "${package} was not installed. Check that CUDA ${CUDA_VERSION} (and cuDNN ${CUDNN_VERSION}) exist for ${NVIDIA_ARCH} at ${REPO_URL}."
done

"${PACKAGE_MANAGER}" clean all >/dev/null 2>&1 || true
rm -rf /var/cache/dnf /var/cache/yum

log "NVIDIA CUDA installation complete."
