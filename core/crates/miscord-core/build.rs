//! `cfg(voice)`: the platforms calls have sound on, Linux, Android, Windows and iOS.
//!
//! On Android, the C++ runtime's ABI half (`operator new`, `__cxa_*`, type
//! info) for OpenH264, whose standard library is linked statically there
//! (`CXXSTDLIB_*` in core/.cargo/config.toml) rather than needing a
//! libc++_shared.so the APK doesn't have.

fn main() {
    println!("cargo::rustc-check-cfg=cfg(voice)");
    let os = std::env::var("CARGO_CFG_TARGET_OS").unwrap_or_default();
    if os == "linux" || os == "android" || os == "windows" || os == "ios" {
        println!("cargo::rustc-cfg=voice");
    }
    if os == "android" {
        println!("cargo::rustc-link-lib=c++abi");
    }
}
