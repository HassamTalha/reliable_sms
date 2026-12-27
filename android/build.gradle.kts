// Flutter adds Kotlin to this project, so there is no Kotlin plugin here.
plugins {
    id("com.android.library")
}

group = "com.hassamtalha.reliable_sms"
version = "1.0"

android {
    namespace = "com.hassamtalha.reliable_sms"
    compileSdk = 36

    defaultConfig {
        minSdk = 24
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.17.0")
}
