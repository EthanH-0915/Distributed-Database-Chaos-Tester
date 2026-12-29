//! Compiles the eBPF crate so that main.rs can embed the result in the agent.

use anyhow::{Context as _, anyhow};
use aya_build::Toolchain;
// Unused, but makes cargo rerun this script; see Cargo.toml.
#[rustfmt::skip]
use chaos_agent_ebpf as _;

fn main() -> anyhow::Result<()> {
    let metadata = cargo_metadata::MetadataCommand::new()
        .no_deps()
        .exec()
        .context("MetadataCommand::exec")?;
    let ebpf_package = metadata
        .packages
        .into_iter()
        .find(|package| package.name.as_str() == "chaos-agent-ebpf")
        .ok_or_else(|| anyhow!("chaos-agent-ebpf package not found"))?;
    let root_dir = ebpf_package
        .manifest_path
        .parent()
        .ok_or_else(|| anyhow!("no parent for {}", ebpf_package.manifest_path))?;
    let package = aya_build::Package {
        name: ebpf_package.name.as_str(),
        root_dir: root_dir.as_str(),
        ..Default::default()
    };
    aya_build::build_ebpf([package], Toolchain::default())
}
