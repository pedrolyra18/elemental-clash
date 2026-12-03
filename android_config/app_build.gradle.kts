// android/app/build.gradle.kts
// Trechos que importam para o Firebase/Crashlytics. Mantenha o resto do
// arquivo como o `flutter create` gerou.

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")      // lê android/app/google-services.json
    id("com.google.firebase.crashlytics")     // envia mapeamentos e habilita o NDK/crash nativo
    // END: FlutterFire Configuration
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.elemental_clash"
    compileSdk = flutter.compileSdkVersion

    defaultConfig {
        applicationId = "com.example.elemental_clash" // deve bater com o app registrado no Firebase
        minSdk = 23                                   // firebase_auth exige no mínimo 23
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}
