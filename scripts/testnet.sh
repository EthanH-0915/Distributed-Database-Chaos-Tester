#!/usr/bin/env bash
# A fake pod: one network namespace joined to the host by a veth pair, which is
# the same wiring Kubernetes gives a real pod.
#
#   host (veth-host, 10.0.0.1)  <---->  "pod" namespace (eth0, 10.0.0.2)
#
# The agent attaches to veth-host. Seen from there, traffic LEAVING the pod is
# ingress and traffic going TO the pod is egress.
set -euo pipefail

NS=pod
HOST_IF=veth-host

up() {
  if ip link show "$HOST_IF" >/dev/null 2>&1; then
    echo "already up"
    return
  fi
  sudo ip netns add "$NS"
  sudo ip link add "$HOST_IF" type veth peer name eth0 netns "$NS"
  sudo ip addr add 10.0.0.1/24 dev "$HOST_IF"
  sudo ip link set "$HOST_IF" up
  sudo ip -n "$NS" addr add 10.0.0.2/24 dev eth0
  sudo ip -n "$NS" link set eth0 up
  sudo ip -n "$NS" link set lo up
  echo "up: try 'bash scripts/testnet.sh exec ping 10.0.0.1'"
}

down() {
  # Remove both explicitly; the kernel may delay cleaning up a deleted namespace.
  sudo ip link del "$HOST_IF" 2>/dev/null || true
  sudo ip netns del "$NS" 2>/dev/null || true
  echo "down"
}

case "${1:-}" in
  up) up ;;
  down) down ;;
  exec) shift; exec sudo ip netns exec "$NS" "$@" ;;
  *) echo "usage: $0 up | down | exec <command...>" >&2; exit 1 ;;
esac
