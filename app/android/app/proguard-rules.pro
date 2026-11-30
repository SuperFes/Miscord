# Called from Rust over JNI, which R8 can't see.
-keep, includedescriptorclasses class org.rustls.platformverifier.** { *; }
# LiveKit's WebRTC (libs/), found and called from its native code.
-keep class livekit.org.webrtc.** { *; }
