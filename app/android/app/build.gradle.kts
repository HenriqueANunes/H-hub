plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.hman.my_platform"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.hman.my_platform"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Chave de release vem por variável de ambiente (no CI, dos secrets do GitHub). Ela
    // precisa ser sempre a mesma: o Android só instala uma versão nova por cima da antiga
    // se as duas tiverem a mesma assinatura — com a chave de debug de cada runner, todo
    // APK novo exigiria desinstalar o anterior (e perder o login salvo).
    // Sem as variáveis (build local), cai na chave de debug.
    val releaseKeystore = System.getenv("ANDROID_KEYSTORE_PATH")

    signingConfigs {
        if (releaseKeystore != null) {
            create("release") {
                storeFile = file(releaseKeystore)
                // PKCS12 usa a mesma senha pro arquivo e pra chave.
                storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
                keyPassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("ANDROID_KEY_ALIAS")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(
                if (releaseKeystore != null) "release" else "debug"
            )
        }
    }
}

flutter {
    source = "../.."
}
