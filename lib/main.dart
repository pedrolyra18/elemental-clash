import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart'; // gerado por `flutterfire configure`
import 'providers/game_controller.dart';
import 'screens/home_screen.dart';
import 'services/auth_service.dart';
import 'services/crashlytics_service.dart';
import 'services/room_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1) Inicializa o Firebase com as chaves do projeto (firebase_options.dart).
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // 2) Coleta habilitada também em debug, para a demonstração em sala.
  //    Em produção, poderia ser `!kDebugMode`.
  await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(true);

  // 3) Erros do FRAMEWORK Flutter (build, layout, render, gestos...).
  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details); // mantém o log vermelho no console
    FirebaseCrashlytics.instance.recordFlutterFatalError(details);
  };

  // 4) Erros ASSÍNCRONOS não tratados fora do framework (Futures, Streams,
  //    callbacks de plataforma). Retornar true = "erro tratado".
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };

  await FirebaseCrashlytics.instance.log('main(): Firebase e Crashlytics inicializados');

  runApp(const ElementalClashApp());
}

class ElementalClashApp extends StatelessWidget {
  const ElementalClashApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => GameController(
        auth: AuthService(),
        rooms: RoomService(),
        crash: CrashlyticsService(),
      )..init(),
      child: MaterialApp(
        title: 'Elemental Clash',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          colorSchemeSeed: Colors.deepOrange,
          scaffoldBackgroundColor: const Color(0xFF15161F),
        ),
        home: const HomeScreen(),
      ),
    );
  }
}
