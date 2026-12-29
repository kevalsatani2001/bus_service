plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.smarttravel.saas"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.smarttravel.saas"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildFeatures {
        resValues = true
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }

    flavorDimensions += "role"
    productFlavors {
        // NOTE: All flavors share `com.smarttravel.saas` so `google-services.json` works
        // immediately out of the box. To install multiple flavors side-by-side on one phone,
        // register `.passenger` / `.driver` / `.agency` / `.admin` in Firebase Console
        // and add `applicationIdSuffix` per flavor.
        create("all") {
            dimension = "role"
            resValue("string", "app_name", "Yatra Pulse (All)")
        }
        create("passenger") {
            dimension = "role"
            resValue("string", "app_name", "Yatra Pulse")
        }
        create("driver") {
            dimension = "role"
            resValue("string", "app_name", "Yatra Crew")
        }
        create("branch") {
            dimension = "role"
            resValue("string", "app_name", "Yatra Branch")
        }
        create("agency") {
            dimension = "role"
            resValue("string", "app_name", "Yatra Agency")
        }
        create("admin") {
            dimension = "role"
            resValue("string", "app_name", "Yatra Admin")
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}
