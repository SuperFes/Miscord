package app.miscord.miscord

import android.app.Application

class MiscordApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        // Before any Rust code makes an HTTPS request, in the app or in a
        // background notification check.
        System.loadLibrary("miscord_bridge")
        initTls()
    }

    // Hands Android's certificate verifier to Rust (miscord_bridge's android.rs).
    private external fun initTls()
}
