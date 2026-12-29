# Distributed Database Chaos Tester

An eBPF-based fault injector and linearizability checker for testing distributed
databases on Kubernetes. It drops packets between pods, runs concurrent
operations against a database, and checks whether the recorded history is
linearizable.

**Status:** early. The agent attaches to an interface and logs packets; it does
not drop anything yet.

## Layout

| Path | What it is | Milestone |
| --- | --- | --- |
| `agent/chaos-agent-ebpf` | eBPF program that runs in the kernel for each packet | 1 |
| `agent/chaos-agent` | Rust program that loads the eBPF program and attaches it | 1 |
| `agent/chaos-agent-common` | Types shared by the two, such as map keys | 1 |
| `controller/` | Go program that turns faults into drop rules (placeholder) | 2 |
| `checker/` | Go linearizability checker (placeholder) | 4 |
| `scripts/` | Tool setup and the local test network | |

## Setup

You need Ubuntu with a recent kernel. WSL2 works, but clone the repo into your
Linux home directory, not under `/mnt/c`.

```bash
bash scripts/setup-ubuntu.sh             # Rust, Aya and Go
bash scripts/setup-ubuntu.sh --with-k8s  # also Docker, kind and kubectl (milestone 2)
```

Then open a new shell.

## Run the agent

The test network is a single fake pod (`10.0.0.2`) connected to the host
(`10.0.0.1`) by a veth pair, the same wiring Kubernetes uses.

```bash
bash scripts/testnet.sh up
cd agent
RUST_LOG=info cargo run --release
```

In a second terminal, from the repo root:

```bash
bash scripts/testnet.sh exec ping 10.0.0.1
```

The agent prints one line for each packet leaving the pod. When you are done,
remove the network with `bash scripts/testnet.sh down`.
