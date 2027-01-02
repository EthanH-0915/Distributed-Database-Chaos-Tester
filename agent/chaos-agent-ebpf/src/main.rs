#![no_std]
#![no_main]

use core::ffi::c_long;

use aya_ebpf::{
    bindings::{TC_ACT_PIPE, TC_ACT_SHOT},
    macros::classifier,
    programs::TcContext,
};
use aya_log_ebpf::info;

// Where each field sits, counted in bytes from the start of the packet.
const ETH_TYPE: usize = 12;
const ETH_HEADER_LEN: usize = 14;
const IP_SRC: usize = ETH_HEADER_LEN + 12;
const IP_DST: usize = ETH_HEADER_LEN + 16;

const ETH_TYPE_IPV4: u16 = 0x0800;

// The one pair to drop, from the test network: pod -> host.
// TODO(milestone 1): look the pair up in a BPF map instead.
const DROP_SRC: u32 = u32::from_be_bytes([10, 0, 0, 2]);
const DROP_DST: u32 = u32::from_be_bytes([10, 0, 0, 1]);

/// Runs for every packet on the attached interface and decides its fate.
#[classifier]
pub fn chaos_agent(ctx: TcContext) -> i32 {
    // If a packet is too short to read, let it through: only drop on a match.
    filter(&ctx).unwrap_or(TC_ACT_PIPE)
}

fn filter(ctx: &TcContext) -> Result<i32, c_long> {
    // Fields arrive in network byte order (big-endian), so convert each one.
    if u16::from_be(ctx.load(ETH_TYPE)?) != ETH_TYPE_IPV4 {
        return Ok(TC_ACT_PIPE); // ARP, IPv6, ...
    }
    let src = u32::from_be(ctx.load(IP_SRC)?);
    let dst = u32::from_be(ctx.load(IP_DST)?);

    if src == DROP_SRC && dst == DROP_DST {
        info!(ctx, "DROP {:i} -> {:i}", src, dst);
        return Ok(TC_ACT_SHOT);
    }
    info!(ctx, "pass {:i} -> {:i}", src, dst);
    Ok(TC_ACT_PIPE)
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
