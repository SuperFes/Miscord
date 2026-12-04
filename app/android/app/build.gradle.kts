plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "app.miscord.miscord"
    // flutter_local_notifications 23 compiles against 37, above Flutter's default.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications uses java.time, which older Androids lack.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "app.miscord.miscord"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Android 9: calls open AAudio streams for voice (echo cancellation,
        // routing), which needs it.
        minSdk = 28
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Release builds are signed with the key named by these variables (CI
    // fills them from repository secrets). Without them, the debug key is
    // used, so `flutter run --release` still works locally.
    val keystore = System.getenv("MISCORD_KEYSTORE")?.takeIf { it.isNotEmpty() }
    signingConfigs {
        if (keystore != null) {
            create("release") {
                storeFile = file(keystore)
                storePassword = System.getenv("MISCORD_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("MISCORD_KEY_ALIAS")
                keyPassword = System.getenv("MISCORD_KEY_PASSWORD")?.takeIf { it.isNotEmpty() }
                    ?: System.getenv("MISCORD_KEYSTORE_PASSWORD")
            }
        }
    }

    // Native libraries compressed in the APK: the Rust core shrinks to about
    // a third, for a much smaller download; Android unpacks them on install.
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    // No dependency list in the APK's signing block: it's encrypted with
    // Google's key, for the Play Store, which Miscord isn't on.
    dependenciesInfo {
        includeInApk = false
        includeInBundle = false
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (keystore != null) "release" else "debug")
            proguardFiles("proguard-rules.pro")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

// Rust's HTTPS checks certificates with Android's verifier through this
// Kotlin library, which must be the version Cargo.lock picked for
// rustls-platform-verifier-android.
abstract class RustlsVersion : ValueSource<String, RustlsVersion.Params> {
    interface Params : ValueSourceParameters {
        val lockFile: RegularFileProperty
    }

    override fun obtain(): String {
        val lines = parameters.lockFile.get().asFile.readLines()
        val name = lines.indexOfFirst { it.trim() == "name = \"rustls-platform-verifier-android\"" }
        return lines.drop(name + 1).firstOrNull { it.startsWith("version = ") }
            ?.substringAfter('"')?.substringBefore('"')
            ?.takeIf { name >= 0 }
            ?: error("rustls-platform-verifier-android not found in Cargo.lock")
    }
}

val rustlsPlatformVerifierVersion = providers.of(RustlsVersion::class.java) {
    parameters.lockFile.set(rootProject.layout.projectDirectory.file("../../core/Cargo.lock"))
}

repositories {
    maven {
        url = uri("https://raw.githubusercontent.com/rustls/rustls-platform-verifier/maven-archive/android-release-support/maven/")
        content { includeGroup("org.rustls") }
    }
}

dependencies {
    implementation(rustlsPlatformVerifierVersion.map { "org.rustls:rustls-platform-verifier:$it" })
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // LiveKit's WebRTC in Java (livekit.org.webrtc), which its native side
    // in miscord_bridge calls: the libwebrtc.jar webrtc-sys downloads with
    // its build. Replace it with the one from the new build whenever
    // webrtc-sys (the livekit crate) moves to another WebRTC.
    implementation(files("libs/livekit-webrtc-a545de4.jar"))
    // UnifiedPush's connector wants Tink 1.24 as `tink`, flutter_secure_storage
    // brings `tink-android`: the same classes twice. Keep the Android build,
    // at the version the connector needs.
    implementation("com.google.crypto.tink:tink-android:1.24.0")
    // Direct Share shortcuts and reading shared files (Incoming.kt), at the
    // version the plugins already bring.
    implementation("androidx.core:core-ktx:1.17.0")
}

configurations.all {
    exclude(group = "com.google.crypto.tink", module = "tink")
}
