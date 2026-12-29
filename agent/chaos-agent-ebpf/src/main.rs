#![no_std]
#![no_main]

use aya_ebpf::{bindings::TC_ACT_PIPE, macros::classifier, programs::TcContext};
use aya_log_ebpf::info;

/// Runs for every packet on the attached interface. For now it logs the packet
/// and lets it through; returning TC_ACT_SHOT instead would drop it.
#[classifier]
pub fn chaos_agent(ctx: TcContext) -> i32 {
    info!(&ctx, "packet: {} bytes", ctx.len());
    TC_ACT_PIPE
}

#[cfg(not(test))]
#[panic_handler]
fn panic(_info: &core::panic::PanicInfo) -> ! {
    loop {}
}

// The kernel only allows some helper functions in GPL-compatible programs.
#[unsafe(link_section = "license")]
#[unsafe(no_mangle)]
static LICENSE: [u8; 13] = *b"Dual MIT/GPL\0";
