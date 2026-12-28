import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android Gradle plugin.
    id("dev.flutter.flutter-gradle-plugin")
}

// android/own.properties (not in git) can hold your own app id and signing key:
//   package=com.example.sorted
//   storeFile=/path/to/key.p12
//   passwordFile=/path/to/password
//   keyAlias=app
// Android only updates an installed app when its id and signing key stay the same, so keep both.
val own = Properties().apply { rootProject.file("own.properties").takeIf { it.exists() }?.inputStream()?.use { load(it) } }
val id: String = own.getProperty("package") ?: "app.sorted"
require(Regex("[a-z][a-z0-9_]*(\\.[a-z][a-z0-9_]*)+").matches(id)) { "Not a valid package name: $id" }

android {
    // The classes move along with the id, so that Android keeps the permissions it gave them.
    namespace = id
    compileSdk = flutter.compileSdkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = id
        minSdk = 26
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        own.getProperty("storeFile")?.let { key ->
            create("own") {
                val secret = file(own.getProperty("passwordFile")).readText().trim()
                storeFile = file(key)
                storePassword = secret
                keyAlias = own.getProperty("keyAlias") ?: "app"
                keyPassword = secret
            }
        }
    }

    buildTypes {
        release { signingConfig = signingConfigs.findByName("own") ?: signingConfigs.getByName("debug") }
    }

    if (id != "app.sorted") {
        sourceSets.getByName("main").java.setSrcDirs(listOf(layout.buildDirectory.dir("own-java").get().asFile))
    }
}

if (id != "app.sorted") {
    val moved = tasks.register<Sync>("moveClasses") {
        into(layout.buildDirectory.dir("own-java"))
        filteringCharset = "UTF-8"
        from("src/main/java/app/sorted") {
            into(id.replace('.', '/'))
            filter { line: String -> line.replace(Regex("\\bapp\\.sorted\\b"), id) }
        }
        // Flutter writes its list of plugins here.
        from("src/main/java/io") { into("io") }
    }
    tasks.named("preBuild") { dependsOn(moved) }
}

flutter {
    source = "../.."
}

dependencies {
    // Lends the camera app a place for a photo.
    implementation("androidx.core:core:1.13.1")
    // Reads scanned statements on the phone. The model is in the app.
    implementation("com.google.mlkit:text-recognition:16.0.1")
}
