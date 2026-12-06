plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    // END: FlutterFire Configuration
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.vivekjasani.bead_bloom"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.vivekjasani.bead_bloom"
        // Android 8 and up (docs/PLAN.md → Platforms).
        minSdk = 26
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Two builds, each talking to its own Firebase project:
    //   flutter run --flavor dev    → beadbloom-dev, installs as ".dev"
    //   flutter run --flavor prod   → beadbloom-prod (the store build)
    // Each flavor has its own google-services.json in src/<flavor>/.
    // AdMob app IDs (docs/ADS_SETUP.md). Dev always uses Google's test app;
    // prod uses it too until the real ID from the AdMob console is here.
    val admobTestAppId = "ca-app-pub-3940256099942544~3347511713"
    flavorDimensions += "env"
    productFlavors {
        create("dev") {
            dimension = "env"
            applicationIdSuffix = ".dev"
            resValue("string", "app_name", "Bead Bloom Dev")
            manifestPlaceholders["admobAppId"] = admobTestAppId
        }
        create("prod") {
            dimension = "env"
            resValue("string", "app_name", "Bead Bloom")
            // TODO(owner): the real AdMob app ID (ca-app-pub-…~…).
            manifestPlaceholders["admobAppId"] = admobTestAppId
        }
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

// Kotlin 2.3+ form of the old `kotlinOptions { jvmTarget = "17" }`.
// (Kotlin 2.3 is needed to read Firebase's Android libraries.)
kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}
