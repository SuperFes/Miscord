//! Android start-up that has to come from the Java side.

use jni::objects::JObject;
use jni::EnvUnowned;

/// `MiscordApplication.initTls()`: HTTPS checks certificates with Android's
/// own verifier, which needs the app's context before the first request.
#[unsafe(no_mangle)]
pub extern "system" fn Java_app_miscord_miscord_MiscordApplication_initTls<'caller>(
    mut env: EnvUnowned<'caller>,
    application: JObject<'caller>,
) {
    env.with_env(|env| rustls_platform_verifier::android::init_with_env(env, application))
        .resolve::<jni::errors::ThrowRuntimeExAndDefault>()
}

/// `MiscordApplication.initCalls()`: LiveKit's WebRTC needs the JVM and the
/// app's context before the first call.
#[unsafe(no_mangle)]
pub extern "system" fn Java_app_miscord_miscord_MiscordApplication_initCalls<'caller>(
    mut env: EnvUnowned<'caller>,
    application: JObject<'caller>,
) {
    env.with_env(|env| -> jni::errors::Result<()> {
        let vm = env.get_java_vm()?;
        // SAFETY: the VM is this process's, and `application` lives through this call.
        unsafe { miscord_core::calls::init_android(vm.get_raw().cast(), application.as_raw().cast()) };
        Ok(())
    })
    .resolve::<jni::errors::ThrowRuntimeExAndDefault>()
}

/// `CallService.hangUp()`: leaves the call when Dart can't, from the
/// notification's Disconnect or with the app swiped away.
#[unsafe(no_mangle)]
pub extern "system" fn Java_app_miscord_miscord_CallService_hangUp<'caller>(
    _env: EnvUnowned<'caller>,
    _service: JObject<'caller>,
) {
    crate::api::calls::hang_up_from_android();
}

/// `ScreenSound.heard(buffer, bytes)`: the phone's sound, recorded while
/// the screen is shared, 48 kHz mono 16-bit in a direct ByteBuffer.
#[unsafe(no_mangle)]
pub extern "system" fn Java_app_miscord_miscord_ScreenSound_heard<'caller>(
    env: EnvUnowned<'caller>,
    _class: JObject<'caller>,
    buffer: JObject<'caller>,
    bytes: jni::sys::jint,
) {
    let raw = env.as_raw();
    // SAFETY: a direct ByteBuffer of the recorder's, valid for this call,
    // allocated by Java and so aligned for its shorts.
    let samples = unsafe {
        let functions = &**raw;
        let address = (functions.v1_4.GetDirectBufferAddress)(raw, buffer.as_raw());
        let len = (functions.v1_4.GetDirectBufferCapacity)(raw, buffer.as_raw());
        if address.is_null() || bytes <= 0 || i64::from(bytes) > len {
            return;
        }
        std::slice::from_raw_parts(address.cast::<i16>(), bytes as usize / 2)
    };
    crate::screen_sound::heard(samples);
}

/// `CallService.setMuted(muted)`: the call notification's Mute, when Dart
/// isn't there to take it.
#[unsafe(no_mangle)]
pub extern "system" fn Java_app_miscord_miscord_CallService_setMuted<'caller>(
    _env: EnvUnowned<'caller>,
    _service: JObject<'caller>,
    muted: jni::sys::jboolean,
) {
    crate::api::calls::set_muted(muted);
}

/// `CallService.setDeafened(deafened)`: likewise its Deafen.
#[unsafe(no_mangle)]
pub extern "system" fn Java_app_miscord_miscord_CallService_setDeafened<'caller>(
    _env: EnvUnowned<'caller>,
    _service: JObject<'caller>,
    deafened: jni::sys::jboolean,
) {
    crate::api::calls::set_deafened(deafened);
}
