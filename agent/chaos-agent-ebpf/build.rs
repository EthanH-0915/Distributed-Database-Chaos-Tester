use which::which;

/// Rebuild this crate whenever the installed `bpf-linker` changes. Cargo has no
/// way to declare a dependency on a binary, so this is the next best thing.
fn main() {
    let bpf_linker =
        which("bpf-linker").expect("bpf-linker not found; run scripts/setup-ubuntu.sh");
    println!("cargo:rerun-if-changed={}", bpf_linker.to_str().unwrap());
}
