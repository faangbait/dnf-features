#!/usr/bin/env python3
"""Move the upstream versions that are pinned in Feature source.

Features that install "latest" at image build time are deliberately not
tracked. Merging a moved pin changes the Feature directory, which makes
prepare-feature-release.sh publish a new patch version.

Usage: check-upstream-versions.py [feature ...]   (default: all tracked)
"""

import gzip
import json
import re
import subprocess
import sys
import urllib.request
import xml.etree.ElementTree as ET
from functools import lru_cache
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SEMVER = r"\d+\.\d+\.\d+"


@lru_cache(maxsize=None)
def fetch(url):
    request = urllib.request.Request(url, headers={"User-Agent": "upstream-version-check"})
    with urllib.request.urlopen(request, timeout=60) as response:
        return response.read(), response.geturl()


def text(url):
    return fetch(url)[0].decode().strip()


def newest(versions, what):
    versions = list(versions)
    if not versions:
        raise RuntimeError(f"no versions found for {what}")
    return max(versions, key=lambda v: [int(n) for n in re.findall(r"\d+", v)])


def checked(version, source):
    """Reject error pages and other junk before it reaches a pin."""
    if not re.fullmatch(r"v?\d+(\.\d+){1,3}([+-][0-9A-Za-z.-]+)?", version):
        raise RuntimeError(f"unexpected version {version!r} from {source}")
    return version


def github_release(repository):
    url = fetch(f"https://github.com/{repository}/releases/latest")[1]
    return url.rsplit("/", 1)[1].removeprefix("v")


def hashicorp(product):
    return json.loads(text(f"https://api.releases.hashicorp.com/v1/releases/{product}/latest"))["version"]


@lru_cache(maxsize=None)
def cuda_packages():
    base = "https://developer.download.nvidia.com/compute/cuda/repos/rhel10/x86_64"
    ns = {"r": "http://linux.duke.edu/metadata/repo", "c": "http://linux.duke.edu/metadata/common"}
    repomd = ET.fromstring(fetch(f"{base}/repodata/repomd.xml")[0])
    href = repomd.find("r:data[@type='primary']/r:location", ns).get("href")
    primary = ET.fromstring(gzip.decompress(fetch(f"{base}/{href}")[0]))
    return [
        (p.findtext("c:name", namespaces=ns), p.find("c:version", ns).get("ver"))
        for p in primary.findall("c:package", ns)
    ]


def cuda():
    return newest(
        (v for n, v in cuda_packages() if re.fullmatch(r"cuda-libraries-\d+-\d+", n)), "CUDA"
    )


def replace(path, pattern, value, section=None):
    """Replace the single capture group of pattern, failing if it never matches."""
    file = ROOT / path
    content = file.read_text()
    scope = content
    if section:
        scope = re.search(rf"^## {section}\n.*?(?=^## |\Z)", content, re.M | re.S)[0]
    updated, count = re.subn(
        pattern, lambda m: m[0][: m.start(1) - m.start()] + value + m[0][m.end(1) - m.start():], scope
    )
    if not count:
        raise RuntimeError(f"pin not found in {path}: {pattern}")
    file.write_text(content.replace(scope, updated))


def move_pin(option, new, feature, variable, files=(), section=None):
    """Move an option's default in source, and the same literal in docs and tests."""
    manifest = f"src/{feature}/devcontainer-feature.json"
    old = json.loads((ROOT / manifest).read_text())["options"][option]["default"]
    if old == new:
        return
    print(f"{feature}: {option} {old} -> {new}")
    literal = rf"(?<![\d.])({re.escape(old)})(?![\d]|\.\d)"
    replace(manifest, literal, new)
    replace(f"src/{feature}/install.sh", rf"{variable}:-({re.escape(old)})\}}", new)
    replace(f"src/{feature}/README.md", literal, new)
    for path in files:
        replace(path, literal, new)
    if section:
        replace("README.md", literal, new, section)


def terraform():
    tests = [f"test/terraform/ubi10-{m}.sh" for m in ("dnf", "microdnf")]
    for option, variable, version in (
        ("terraform", "TERRAFORM", hashicorp("terraform")),
        ("tflint", "TFLINT", github_release("terraform-linters/tflint")),
        ("mcpServer", "MCPSERVER", hashicorp("terraform-mcp-server")),
    ):
        move_pin(option, checked(version, option), "terraform", variable, tests, "Terraform tooling")


def nvidia_cuda():
    tests = ["test/nvidia-cuda/scenarios.json", "test/nvidia-cuda/ubi10-dnf.sh"]
    major_minor = ".".join(checked(cuda(), "cudaVersion").split(".")[:2])
    move_pin("cudaVersion", major_minor, "nvidia-cuda", "CUDAVERSION", tests, "NVIDIA CUDA")


def kubectl_helm_minikube():
    version = checked(text("https://dl.k8s.io/release/stable.txt"), "kubectl")
    move_pin("kubectlFallbackVersion", version, "kubectl-helm-minikube", "KUBECTLFALLBACKVERSION")


def github_cli():
    version = checked(github_release("cli/cli"), "GitHub CLI")
    path = "src/github-cli/install.sh"
    pattern = r'GITHUB_CLI_LAST_KNOWN_VERSION="([^"]*)"'
    old = re.search(pattern, (ROOT / path).read_text())[1]
    if old != version:
        print(f"github-cli: fallback {old} -> {version}")
        replace(path, pattern, version)


FEATURES = {
    "github-cli": github_cli,
    "kubectl-helm-minikube": kubectl_helm_minikube,
    "nvidia-cuda": nvidia_cuda,
    "terraform": terraform,
}


def main(requested):
    failed = False
    for feature in requested or FEATURES:
        try:
            FEATURES[feature]()
        except Exception as error:
            print(f"{feature}: {error}", file=sys.stderr)
            failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
