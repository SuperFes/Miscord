//! `cfg(voice)`: the platforms calls have sound on, Linux and Android.

fn main() {
    println!("cargo::rustc-check-cfg=cfg(voice)");
    let os = std::env::var("CARGO_CFG_TARGET_OS").unwrap_or_default();
    if os == "linux" || os == "android" {
        println!("cargo::rustc-cfg=voice");
    }
}
