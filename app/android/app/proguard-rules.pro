# Called from Rust over JNI, which R8 can't see.
-keep, includedescriptorclasses class org.rustls.platformverifier.** { *; }
# LiveKit's WebRTC (libs/), found and called from its native code: the
# WebRTC classes and jni_zero, the JNI glue they're reached through.
-keep class livekit.org.** { *; }
# Generated alongside a WebRTC build and not in the jar; only one unused
# method refers to it.
-dontwarn livekit.org.jni_zero.JniZeroJni
