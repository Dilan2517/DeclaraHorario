// ARCHIVO TEMPORAL DE CONFIGURACIÓN.
// En el modo local no se utiliza.
// Para conectar Firebase, ejecute:
// flutterfire configure --out=lib/firebase_options.dart
// Guarde el archivo generado por FlutterFire en esta misma ruta.

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

/// Opciones temporales que permiten compilar antes de enlazar un proyecto real.
/// FlutterFire debe reemplazar estas opciones por las de su proyecto.
class DefaultFirebaseOptions {
  /// Devuelve la configuración de la plataforma web.
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    throw UnsupportedError('Este proyecto está preparado para Flutter Web.');
  }

  /// Valores de marcador, no corresponden a un proyecto real de Firebase.

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyAnN1tn78zPErZjkTZKa7gnuroOBCSeELk',
    appId: '1:1000297939955:web:b07f0af81ecab1ef2f0886',
    messagingSenderId: '1000297939955',
    projectId: 'declarahorario-ucr',
    authDomain: 'declarahorario-ucr.firebaseapp.com',
    storageBucket: 'declarahorario-ucr.firebasestorage.app',
    measurementId: 'G-1DFND0XZDG',
  );
}
