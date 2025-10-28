plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.cat_detection"
    compileSdk = flutter.compileSdkVersion

    // ✅ Use highest required NDK version
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "com.example.cat_detection"
        minSdk = 21 // ✅ TensorFlow Lite requires at least API 21
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // ✅ Ensure TFLite native libs load correctly
        ndk {
            abiFilters += listOf("armeabi-v7a", "arm64-v8a", "x86_64")
        }
    }

    buildTypes {
        getByName("release") {
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    // ✅ Ensure model assets are included
    sourceSets {
        getByName("main") {
            assets.srcDirs("src/main/assets", "../../assets/models")
        }
    }
}

flutter {
    source = "../.."
}

// ✅ Automatically fix namespace issue for camera_android plugin
subprojects {
    afterEvaluate {
        if (name == "camera_android") {
            val androidExt = extensions.findByName("android")
            if (androidExt != null) {
                try {
                    val method = androidExt.javaClass.getMethod("setNamespace", String::class.java)
                    method.invoke(androidExt, "io.flutter.plugins.camera")
                    println("✅ Namespace manually set for camera_android plugin")
                } catch (e: Exception) {
                    println("⚠️ Failed to set namespace for camera_android: ${e.message}")
                }
            }
        }
    }
}
