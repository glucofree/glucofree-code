import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val uploadKey = Properties()
val uploadKeyFile = rootProject.file("key.properties")
if (uploadKeyFile.isFile) {
    uploadKeyFile.inputStream().use { uploadKey.load(it) }
}

android {
    namespace = "org.glucofree.cgm_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "dev.tracciacgm.cgm_app"
        manifestPlaceholders["cgmAppLabel"] = "GlucoFree"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val diagnosticDefine = Base64.getEncoder()
        .encodeToString("CGM_BLE_DIAGNOSTICS=true".toByteArray(Charsets.UTF_8))
    val diagnostics = providers.gradleProperty("dart-defines").orNull
        ?.split(',')
        ?.contains(diagnosticDefine) == true
    if (diagnostics) {
        sourceSets.getByName("debug").manifest.srcFile("src/bleDiagnostics/AndroidManifest.xml")
        buildTypes.named("debug") {
            applicationIdSuffix = ".diagnostics"
            manifestPlaceholders["cgmAppLabel"] = "GlucoFree - Test BLE"
        }
    }

    if (uploadKeyFile.isFile) {
        val uploadSigning = signingConfigs.create("upload") {
            storeFile = rootProject.file(uploadKey.getProperty("storeFile"))
            storePassword = uploadKey.getProperty("storePassword")
            keyAlias = uploadKey.getProperty("keyAlias")
            keyPassword = uploadKey.getProperty("keyPassword")
        }
        buildTypes.named("release") { signingConfig = uploadSigning }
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
    implementation("com.google.mlkit:text-recognition:16.0.1")
}
