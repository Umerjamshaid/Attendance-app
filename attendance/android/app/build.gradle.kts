import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val productionSigning = providers.gradleProperty("attendanceProductionSigning").orNull == "true"

android {
    namespace = "com.example.attendance"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.attendance"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    if (productionSigning) {
        val signingFile = rootProject.file("key.properties")
        require(signingFile.isFile) { "Production signing requires android/key.properties." }
        val signing = Properties().apply { signingFile.inputStream().use { load(it) } }
        fun signingValue(name: String): String =
            signing.getProperty(name)?.takeIf { it.isNotBlank() }
                ?: error("Production signing requires $name in android/key.properties.")

        signingConfigs.create("production") {
            storeFile = rootProject.file(signingValue("storeFile")).also {
                require(it.isFile) { "The production keystore file does not exist." }
            }
            storePassword = signingValue("storePassword")
            keyAlias = signingValue("keyAlias")
            keyPassword = signingValue("keyPassword")
        }
    }

    buildTypes {
        release {
            // Retain signing compatibility with existing sideloaded tester builds.
            signingConfig = signingConfigs.getByName(
                if (productionSigning) "production" else "debug"
            )
        }
    }
}

flutter {
    source = "../.."
}
