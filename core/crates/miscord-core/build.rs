//! `cfg(voice)`: the platforms calls have sound on, Linux, Android and Windows.

fn main() {
    println!("cargo::rustc-check-cfg=cfg(voice)");
    let os = std::env::var("CARGO_CFG_TARGET_OS").unwrap_or_default();
    if os == "linux" || os == "android" || os == "windows" {
        println!("cargo::rustc-cfg=voice");
    }
}
