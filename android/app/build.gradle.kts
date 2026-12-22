import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}
val releaseSigningKeys = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
val hasReleaseSigning = keystorePropertiesFile.exists() &&
    releaseSigningKeys.all { !keystoreProperties.getProperty(it).isNullOrBlank() }
val releaseBuildRequested =
    gradle.startParameter.taskNames.any { it.contains("release", ignoreCase = true) }
// Explicitly requested test releases can coexist with an installed Play copy.
val allowDebugSigning = providers.gradleProperty("allowDebugSigning").orNull.toBoolean()
val previewBuild = !hasReleaseSigning && allowDebugSigning

android {
    namespace = "com.blackringsecurity.nabby"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    buildFeatures {
        resValues = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.blackringsecurity.nabby"
        resValue("string", "app_name", "Nabby")
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            keyAlias = keystoreProperties["keyAlias"] as String?
            keyPassword = keystoreProperties["keyPassword"] as String?
            storeFile = keystoreProperties["storeFile"]?.let { file(it) }
            storePassword = keystoreProperties["storePassword"] as String?
        }
    }

    buildTypes {
        release {
            if (releaseBuildRequested && !hasReleaseSigning && !allowDebugSigning) {
                throw GradleException(
                    "Release signing is not configured: android/key.properties is missing or " +
                        "incomplete (storeFile, storePassword, keyAlias and keyPassword are required). " +
                        "Create it, or build a debug variant."
                )
            }
            if (previewBuild) {
                applicationIdSuffix = ".preview"
                resValue("string", "app_name", "Nabby Preview")
            }
            // Aggregate tasks like 'assemble' must never fall back to the
            // debug key for the production application ID.
            signingConfig = signingConfigs.getByName(if (previewBuild) "debug" else "release")
        }
    }

    // Required so libproot.so etc. are extracted to nativeLibraryDir and
    // can be execve()'d (Android 10+ W^X blocks exec from filesDir).
    packaging {
        jniLibs {
            useLegacyPackaging = true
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
