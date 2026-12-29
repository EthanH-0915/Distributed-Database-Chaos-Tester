#!/usr/bin/env bash
# Install the development tools on Ubuntu (WSL2 or a normal machine).
#
#   bash scripts/setup-ubuntu.sh              tools for milestone 1 (Rust, Aya, Go)
#   bash scripts/setup-ubuntu.sh --with-k8s   also Docker Engine, kind and kubectl
#
# Safe to run again: anything already installed is left alone.
set -euo pipefail

GO_VERSION=1.27.5
KIND_VERSION=v0.33.0
KUBECTL_VERSION=v1.38.0
BPF_LINKER_VERSION=0.13.0  # update the checksums below too

say() { printf '\n==> %s\n' "$*"; }
die() { printf 'error: %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

with_k8s=false
case "${1:-}" in
  '') ;;
  --with-k8s) with_k8s=true ;;
  *) die "unknown option: $1 (the only option is --with-k8s)" ;;
esac

have apt-get || die "this script needs Ubuntu"
[ "$(id -u)" -ne 0 ] || die "run this as your normal user; it calls sudo when needed"
[ -r /sys/kernel/btf/vmlinux ] || die "this kernel has no BTF, which the eBPF tools need"

arch=$(dpkg --print-architecture)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

say "System packages"
sudo apt-get update -q
sudo apt-get install -y -q \
  build-essential ca-certificates curl git iperf3 iproute2 iputils-ping pkg-config tcpdump zstd

say "Rust"
if ! have rustup && [ ! -x "$HOME/.cargo/bin/rustup" ]; then
  curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal
fi
export PATH="$HOME/.cargo/bin:$PATH"
rustup toolchain install stable --profile minimal --component clippy,rustfmt
# The eBPF half is built with nightly because it needs -Z build-std.
rustup toolchain install nightly --profile minimal --component rust-src,rustfmt

say "bpf-linker"
# Use the prebuilt binary: `cargo install` needs one specific LLVM version.
if ! have bpf-linker; then
  case "$arch" in
    amd64) target=x86_64 sum=0e9b2b30f68898177f1cb6f0ecbfa909a82479473a49a0ef66529fd088e3e410 ;;
    arm64) target=aarch64 sum=248e25f5c6a7242b054bd8f705470abb7a5a79b2b7c07df347c5d7049b783452 ;;
    *) die "no prebuilt bpf-linker for $arch" ;;
  esac
  tarball="bpf-linker-$target-unknown-linux-musl.tar.zst"
  curl -fsSL -o "$tmp/$tarball" \
    "https://github.com/aya-rs/bpf-linker/releases/download/v$BPF_LINKER_VERSION/$tarball"
  echo "$sum  $tmp/$tarball" | sha256sum -c -
  mkdir "$tmp/bpf-linker"
  tar -C "$tmp/bpf-linker" -xf "$tmp/$tarball"
  install -m 0755 "$(find "$tmp/bpf-linker" -type f -name bpf-linker)" "$HOME/.cargo/bin/bpf-linker"
fi

say "Go"
if ! have go && [ ! -x /usr/local/go/bin/go ]; then
  tarball="go${GO_VERSION}.linux-${arch}.tar.gz"
  curl -fsSL -o "$tmp/$tarball" "https://dl.google.com/go/$tarball"
  sum=$(curl -fsSL "https://dl.google.com/go/$tarball.sha256")
  echo "$sum  $tmp/$tarball" | sha256sum -c -
  sudo tar -C /usr/local -xzf "$tmp/$tarball"
fi
if ! grep -qs '/usr/local/go/bin' "$HOME/.profile"; then
  echo 'export PATH="$PATH:/usr/local/go/bin:$HOME/go/bin"' >> "$HOME/.profile"
fi
export PATH="$PATH:/usr/local/go/bin"

if $with_k8s; then
  say "Docker Engine"
  if ! have docker; then
    sudo install -m 0755 -d /etc/apt/keyrings
    sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
    sudo chmod a+r /etc/apt/keyrings/docker.asc
    codename=$(. /etc/os-release && echo "$VERSION_CODENAME")
    echo "deb [arch=$arch signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $codename stable" |
      sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
    sudo apt-get update -q
    sudo apt-get install -y -q docker-ce docker-ce-cli containerd.io
  elif [[ "$(docker info --format '{{.OperatingSystem}}' 2>/dev/null)" == *"Docker Desktop"* ]]; then
    die "docker here is Docker Desktop. Turn off its WSL integration for this distro, then run this again"
  fi
  sudo usermod -aG docker "$(id -un)"

  say "kind"
  if ! have kind; then
    curl -fsSL -o "$tmp/kind-linux-$arch" "https://kind.sigs.k8s.io/dl/$KIND_VERSION/kind-linux-$arch"
    curl -fsSL -o "$tmp/kind.sha256" "https://kind.sigs.k8s.io/dl/$KIND_VERSION/kind-linux-$arch.sha256sum"
    (cd "$tmp" && sha256sum -c kind.sha256)
    sudo install -m 0755 "$tmp/kind-linux-$arch" /usr/local/bin/kind
  fi

  say "kubectl"
  if ! have kubectl; then
    url="https://dl.k8s.io/release/$KUBECTL_VERSION/bin/linux/$arch/kubectl"
    curl -fsSL -o "$tmp/kubectl" "$url"
    echo "$(curl -fsSL "$url.sha256")  $tmp/kubectl" | sha256sum -c -
    sudo install -m 0755 "$tmp/kubectl" /usr/local/bin/kubectl
  fi
fi

say "Installed"
uname -r
rustc --version
bpf-linker --version
go version
if $with_k8s; then
  docker --version
  kind --version
  kubectl version --client
fi

echo
echo "Open a new login shell so the PATH changes apply (in WSL: 'exit', then reopen Ubuntu)."
if $with_k8s; then
  echo "To use docker without sudo, run 'wsl --shutdown' in PowerShell first, or log out and in."
fi
case "$PWD" in
  /mnt/*) echo "Warning: you are under /mnt. Clone the repo into your Linux home; builds are much faster there." ;;
esac
