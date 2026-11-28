# Called from Rust over JNI, which R8 can't see.
-keep, includedescriptorclasses class org.rustls.platformverifier.** { *; }
