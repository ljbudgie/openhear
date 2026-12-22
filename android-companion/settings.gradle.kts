// OpenHear Android companion (draft). A separate app from the mobile/ scaffold,
// which is left untouched.
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "openhear-android-companion"

// Pure Kotlin/JVM logic: packet building, label mapping, gating and the
// reconnect policy. It has no Android dependency, so its tests run on any JVM.
include(":core")
// The Android app: microphone, YAMNet, foreground service, Bluetooth and screen.
include(":app")
