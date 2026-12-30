
# NVIDIA CUDA (RHEL) (nvidia-cuda)

Installs shared libraries for NVIDIA CUDA from NVIDIA's RHEL 10 package repository.

## Example Usage

```json
"features": {
    "ghcr.io/faangbait/dnf-features/nvidia-cuda:1": {}
}
```

## Options

| Options Id | Description | Type | Default Value |
|-----|-----|-----|-----|
| installCudnn | Additionally install CUDA Deep Neural Network (cuDNN) shared library | boolean | false |
| installCudnnDev | Additionally install CUDA Deep Neural Network (cuDNN) development libraries and headers | boolean | false |
| installNvtx | Additionally install NVIDIA Tools Extension (NVTX) | boolean | false |
| installToolkit | Additionally install NVIDIA CUDA Toolkit | boolean | false |
| cudaVersion | Version of CUDA to install | string | 13.5 |
| cudnnVersion | Version of cuDNN to install (automatic, or a full cuDNN 9 version such as 9.29.0.40) | string | automatic |

## Installation source

CUDA, cuDNN, and NVTX are installed from NVIDIA's RHEL 10 package repository (`https://developer.download.nvidia.com/compute/cuda/repos/rhel10/`) with signature checking enabled. The repository definition is written to `/etc/yum.repos.d/cuda-rhel10.repo` and left in place so further CUDA packages can be installed later. Arm images (`aarch64`) use NVIDIA's `sbsa` repository.

NVIDIA's RHEL 10 repository only provides CUDA 13.0 and newer, so `cudaVersion` accepts `13.0` through the newest 13.x release. Older versions, including the CUDA 11 and 12 releases the upstream Feature offers, are rejected. cuDNN 9 is the only cuDNN generation published for RHEL 10, so `cudnnVersion` accepts `automatic` or a full cuDNN 9 version such as `9.29.0.40`; the cuDNN packages are chosen to match the major version of `cudaVersion`.

`installToolkit` installs the contents of NVIDIA's `cuda-toolkit` package (compiler, development libraries, NVML headers, command-line profiling and debugging tools, GPUDirect Storage tools) without `cuda-visual-tools`. That package contains the Nsight Systems and Nsight Compute GUIs, which need X11/Qt libraries that the UBI repositories do not provide, so the `cuda-toolkit` metapackage itself cannot be installed on UBI images. Install the Nsight packages separately on an image that carries the extra repositories.

The CUDA toolkit is installed under `/usr/local/cuda-<version>`, with `/usr/local/cuda` pointing at it. `nvcc` is not added to `PATH`; use `/usr/local/cuda/bin/nvcc` or add `/usr/local/cuda/bin` yourself. The toolkit is large (about 5 GB), so enable it only when you need to compile CUDA code.

## Compatibility

This Feature adds shared libraries for NVIDIA CUDA and is only useful for devcontainers that run on a host machine with an NVIDIA GPU. Within your devcontainer, use the `nvidia-smi` command to ensure that your GPU is available for CUDA.

If the `nvidia-smi` command is not available within your devcontainer, you may need to complete the following steps:

### Install the NVIDIA Container Toolkit

Follow [NVIDIA's instructions to install the NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/overview.html) on your host machine. The NVIDIA Container Toolkit is available on a variety of Linux distributions. Make sure you have installed the NVIDIA driver for your Linux distribution before installing the NVIDIA Container Toolkit.

### Enable GPU passthrough

Enable GPU passthrough to your devcontainer by using `hostRequirements`. Here's an example of a devcontainer with this property:

```json
{
  "hostRequirements": {
    "gpu": "optional"
  }
}
```

> Note: Setting `gpu` property's value to `true` will work with GPU machine types, but fail with CPUs. Hence, setting it to `optional` works in both cases. See [schema](https://containers.dev/implementors/json_schema/#base-schema) for more configuration details.

## OS Support

RHEL 10 compatible images with `dnf` or `microdnf` on `x86_64` or `aarch64`, such as `registry.access.redhat.com/ubi10/ubi` and `registry.access.redhat.com/ubi10/ubi-minimal`.


---

_Note: This file was auto-generated from the [devcontainer-feature.json](https://github.com/faangbait/dnf-features/blob/main/src/nvidia-cuda/devcontainer-feature.json).  Add additional notes to a `NOTES.md`._
