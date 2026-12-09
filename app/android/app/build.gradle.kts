plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "dev.pixelvault.pixelvault"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "dev.pixelvault.pixelvault"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

// libpv_bridge.so links the NDK's shared C++ runtime (openh264 is C++), which
// Android does not provide: ship it next to the engine, or the app hangs on the
// splash screen (dlopen fails in RustLib.init). Checked by tool/apk.sh.
val cxxSharedDir = layout.buildDirectory.dir("cxx-shared").get().asFile
android.sourceSets["main"].jniLibs.srcDir(cxxSharedDir)
android.packaging.jniLibs.pickFirsts += "**/libc++_shared.so"
val copyCxxShared by tasks.registering {
    outputs.dir(cxxSharedDir)
    doLast {
        val prebuilt = android.ndkDirectory.resolve("toolchains/llvm/prebuilt").listFiles()!!.single()
        val triples = mapOf(
            "arm64-v8a" to "aarch64-linux-android",
            "armeabi-v7a" to "arm-linux-androideabi",
            "x86_64" to "x86_64-linux-android",
            "x86" to "i686-linux-android",
        )
        for ((abi, triple) in triples) {
            copy {
                from(prebuilt.resolve("sysroot/usr/lib/$triple/libc++_shared.so"))
                into(cxxSharedDir.resolve(abi))
            }
        }
    }
}
tasks.named("preBuild") { dependsOn(copyCxxShared) }

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
