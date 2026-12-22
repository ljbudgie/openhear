plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "org.openhear.companion"
    compileSdk = 35

    defaultConfig {
        applicationId = "org.openhear.companion"
        // Android 8.0. Foreground service types are handled by version checks.
        minSdk = 26
        targetSdk = 35
        versionCode = 1
        versionName = "0.1.0-draft"
    }

    buildTypes {
        release {
            isMinifyEnabled = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    androidResources {
        // The YAMNet model is already compressed poorly; keep it stored so
        // MediaPipe can memory-map it from the assets.
        noCompress += "tflite"
    }
}

dependencies {
    implementation(project(":core"))
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.activity:activity-ktx:1.9.3")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.7")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.1")
    // On-device YAMNet audio classification.
    implementation("com.google.mediapipe:tasks-audio:0.10.21")
}
