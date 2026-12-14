//! `cfg(voice)`: the platforms calls have sound on, Linux, Android, Windows and iOS;
//! `cfg(desktop_voice)`: Linux alone, where other apps can be turned down.
//!
//! On Android, also WebRTC's JNI functions (`Java_livekit_org_webrtc_*`),
//! which its Java classes call: webrtc-sys asks the linker to keep and
//! export them, but its link arguments only reach its own targets, not the
//! library they end up in, so this asks again for ours.

fn main() {
    println!("cargo::rustc-check-cfg=cfg(voice)");
    println!("cargo::rustc-check-cfg=cfg(desktop_voice)");
    let os = std::env::var("CARGO_CFG_TARGET_OS").unwrap_or_default();
    if os == "linux" || os == "android" || os == "windows" || os == "ios" {
        println!("cargo::rustc-cfg=voice");
    }
    if os == "linux" {
        println!("cargo::rustc-cfg=desktop_voice");
    }
    if os == "linux" || os == "android" {
        println!("cargo::rustc-link-arg-cdylib=-Wl,-Bsymbolic");
    }
    if os == "android" {
        webrtc_sys_build::configure_jni_symbols().expect("WebRTC's JNI functions");
    }
}
