// Wear OS companion (#49): a tile and a complication showing our next match. Phone relay only: the watch never
// signs in or talks to the server; the phone app sends it a summary through the Wear Data Layer (WearRelay.kt).
// The Data Layer only connects apps with the same applicationId and signing key, so this matches :app.
// Build:  gradlew :wear:assembleDebug   (or assembleRelease with the same key.properties as the phone app)
import java.io.File
import java.util.Properties

plugins {
    id("com.android.application")
}

val keystoreProperties = Properties()
rootProject.file("key.properties").takeIf { it.exists() }?.inputStream()?.use { keystoreProperties.load(it) }

android {
    namespace = "com.obsidianscout.obsidianscout_app.wear"
    compileSdk = 37

    defaultConfig {
        applicationId = "com.obsidianscout.obsidianscout_app"
        minSdk = 30
        targetSdk = 35
        versionCode = (project.findProperty("wearVersionCode") as String?)?.toIntOrNull() ?: 1
        versionName = (project.findProperty("wearVersionName") as String?) ?: "1.0"
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    signingConfigs {
        create("release") {
            val storePath = keystoreProperties.getProperty("storeFile") ?: System.getenv("ANDROID_KEYSTORE_PATH")
            val storePass = keystoreProperties.getProperty("storePassword") ?: System.getenv("ANDROID_KEYSTORE_PASSWORD")
            // Resolve a relative path the way the phone app does (from android/app), so both are signed with the
            // same key: the Wear Data Layer only pairs apps with matching signatures.
            val file = when {
                storePath.isNullOrBlank() -> rootProject.file("app/release.keystore")
                File(storePath).isAbsolute -> File(storePath)
                else -> rootProject.file("app/$storePath")
            }
            if (file.exists() && !storePass.isNullOrBlank()) {
                storeFile = file
                storePassword = storePass
                keyAlias = keystoreProperties.getProperty("keyAlias") ?: System.getenv("ANDROID_KEY_ALIAS") ?: "obsidianscout"
                keyPassword = keystoreProperties.getProperty("keyPassword") ?: System.getenv("ANDROID_KEY_PASSWORD") ?: storePass
            }
        }
    }

    buildTypes {
        release {
            val s = signingConfigs.getByName("release")
            signingConfig = if (s.storeFile?.exists() == true) {
                s
            } else {
                logger.warn("Wear release build: no release keystore found, signing with the debug key. It won't pair with a release phone app.")
                signingConfigs.getByName("debug")
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    implementation("com.google.android.gms:play-services-wearable:19.0.0")
    implementation("androidx.wear.tiles:tiles:1.4.1")
    implementation("androidx.wear.protolayout:protolayout:1.2.1")
    implementation("androidx.wear.watchface:watchface-complications-data-source-ktx:1.2.1")
    implementation("com.google.guava:guava:33.3.1-android")
    implementation("androidx.core:core:1.13.1")
}
