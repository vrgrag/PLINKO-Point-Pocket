import java.util.Properties
import java.io.FileInputStream

// ============================================================
// Point Pocket — Android app module
// ============================================================
// applicationId is committed to `com.pointpock.pointpocket` — must
// stay in sync with:
//   • lib/vault_core/pocket_profile.dart → bundleTag + marketplaceTag
//   • android/app/google-services.json (once added) → package_name
//   • android/app/src/main/kotlin/com/pointpock/pointpocket/MainActivity.kt
// ============================================================

plugins {
    id("com.android.application")
    id("kotlin-android")
    // Flutter plugin must be applied AFTER Android + Kotlin.
    id("dev.flutter.flutter-gradle-plugin")
}

// Attach Google Services only when google-services.json is present, so
// the app still builds while the manager delivers Firebase credentials.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

// Optional release signing config loaded from android/key.properties.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasKeystore = keystorePropertiesFile.exists()
if (hasKeystore) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.pointpock.pointpocket"

    // targetSdk = 35, minSdk = 30 per TZ.  compileSdk stays at 36 so
    // plugin transitive deps that require API 36 do not abort
    // CheckAarMetadata (see gray_part_pitfalls.md §2).
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Required by flutter_local_notifications 19.x → java.time.*.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.pointpock.pointpocket"
        minSdk = 30
        targetSdk = 35
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (hasKeystore) {
                keyAlias = keystoreProperties["keyAlias"] as String?
                keyPassword = keystoreProperties["keyPassword"] as String?
                storeFile = keystoreProperties["storeFile"]?.let { file(it) }
                storePassword = keystoreProperties["storePassword"] as String?
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            signingConfig = if (hasKeystore) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
        }
    }

    packaging {
        resources {
            excludes += setOf(
                "META-INF/AL2.0",
                "META-INF/LGPL2.1",
                "META-INF/*.kotlin_module",
            )
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
