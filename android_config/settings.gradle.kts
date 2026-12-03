// android/settings.gradle.kts  (projetos Flutter 3.29+ usam Kotlin DSL)
// Mostra SÓ o bloco `plugins` que precisa conter as duas linhas do Firebase.
// O `flutterfire configure` normalmente insere essas linhas sozinho; se ele
// escrever versões mais novas, mantenha as dele.

plugins {
    id("dev.flutter.flutter-plugin-loader") version "1.0.0"
    id("com.android.application") version "8.7.3" apply false   // mantenha a versão gerada pelo seu Flutter
    id("org.jetbrains.kotlin.android") version "2.1.0" apply false // idem

    // START: FlutterFire Configuration
    id("com.google.gms.google-services") version "4.4.2" apply false
    id("com.google.firebase.crashlytics") version "3.0.2" apply false
    // END: FlutterFire Configuration
}

include(":app")
