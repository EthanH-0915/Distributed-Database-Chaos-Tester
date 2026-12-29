use std::ffi::CString;

use anyhow::Context as _;
use aya::programs::{SchedClassifier, TcAttachType, tc};
// Nothing is shared yet; the drop-rule key type will go in this crate.
use chaos_agent_common as _;
use clap::Parser;
use log::{info, warn};
use tokio::{
    io::{Interest, unix::AsyncFd},
    signal,
};

#[derive(Debug, Parser)]
struct Opt {
    /// Interface to attach to: the host end of a pod's veth pair
    #[clap(short, long, default_value = "veth-host")]
    iface: String,
}

#[tokio::main]
async fn main() -> anyhow::Result<()> {
    let Opt { iface } = Opt::parse();
    env_logger::init();
    let ifname = CString::new(iface.as_str())?;

    // build.rs compiled the eBPF program; embed it in this binary and load it.
    let mut ebpf = aya::Ebpf::load(aya::include_bytes_aligned!(concat!(
        env!("OUT_DIR"),
        "/chaos-agent"
    )))?;

    // Forward info!() calls made by the eBPF program to this process's log.
    match aya_log::EbpfLogger::init(&mut ebpf) {
        // This happens if the eBPF program contains no log statements.
        Err(e) => warn!("eBPF logger not started: {e}"),
        Ok(logger) => {
            // SAFETY: the logger owns its file descriptor, which stays open and
            // unchanged while the AsyncFd owns the logger. We only flush it.
            let mut logger =
                unsafe { AsyncFd::register_with_interest(logger, Interest::READABLE) }?;
            tokio::spawn(async move {
                loop {
                    let mut guard = logger.readable_mut().await.unwrap();
                    guard.get_inner_mut().flush();
                    guard.clear_ready();
                }
            });
        }
    }

    // Older kernels (before 6.6) need this qdisc. It fails harmlessly if the
    // qdisc already exists; if it really was needed, attach() below fails.
    let _ = tc::qdisc_add_clsact(&ifname);

    let program: &mut SchedClassifier = ebpf
        .program_mut("chaos_agent")
        .context("eBPF program not found")?
        .try_into()?;
    program.load()?;
    // Ingress on the host end of the veth is traffic leaving the pod.
    program
        .attach(&ifname, TcAttachType::Ingress)
        .with_context(|| format!("failed to attach to {iface}"))?;

    info!("attached to {iface}");
    println!("Waiting for Ctrl-C...");
    signal::ctrl_c().await?;
    Ok(())
}
