import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Release signing is described by a `key.properties` file that never enters
// the repository: `android/key.properties` of this checkout, or else the file
// named by the `memesManager.keyProperties` Gradle property. Setting that one
// in `~/.gradle/gradle.properties` makes every checkout sign with the same key.
val keystorePropertiesFile =
    sequenceOf(
        rootProject.file("key.properties"),
        providers.gradleProperty("memesManager.keyProperties").orNull?.let(::File),
    ).filterNotNull().firstOrNull { it.exists() }
val keystoreProperties = Properties()
keystorePropertiesFile?.inputStream()?.use { keystoreProperties.load(it) }

android {
    namespace = "top.lilua.memes_manager"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "top.lilua.memes_manager"
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        // Release signing comes from the CI environment, or from a
        // `key.properties` file. Without either, release builds fall back to
        // the debug keys so `flutter run --release` keeps working.
        if (System.getenv("ANDROID_KEYSTORE_PATH") != null) {
            create("release") {
                storeFile = file(System.getenv("ANDROID_KEYSTORE_PATH"))
                keyAlias = System.getenv("ANDROID_KEYSTORE_ALIAS")
                keyPassword = System.getenv("ANDROID_KEYSTORE_PRIVATE_KEY_PASSWORD")
                storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
            }
        } else if (keystoreProperties.getProperty("storeFile") != null) {
            create("release") {
                // Relative to the properties file, so both can be moved together.
                storeFile =
                    keystorePropertiesFile!!.parentFile.resolve(
                        keystoreProperties.getProperty("storeFile"),
                    )
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    flavorDimensions += "default"
    productFlavors {
        create("production") {
            dimension = "default"
            manifestPlaceholders["appName"] = "Memes Manager"
        }
        create("staging") {
            dimension = "default"
            applicationIdSuffix = ".stg"
            manifestPlaceholders["appName"] = "[STG] Memes Manager"
        }
        create("development") {
            dimension = "default"
            applicationIdSuffix = ".dev"
            manifestPlaceholders["appName"] = "[DEV] Memes Manager"
        }
    }

    buildTypes {
        release {
            signingConfig =
                signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
            isMinifyEnabled = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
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
