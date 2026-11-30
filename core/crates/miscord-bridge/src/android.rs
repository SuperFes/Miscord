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

/// `CallService.hangUp()`: leaves the call when Dart can't, from the
/// notification's Disconnect or with the app swiped away.
#[unsafe(no_mangle)]
pub extern "system" fn Java_app_miscord_miscord_CallService_hangUp<'caller>(
    _env: EnvUnowned<'caller>,
    _service: JObject<'caller>,
) {
    crate::api::calls::hang_up_from_android();
}
