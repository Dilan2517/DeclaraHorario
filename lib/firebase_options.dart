// ARCHIVO TEMPORAL DE CONFIGURACIÓN.
// En el modo local no se utiliza.
// Para conectar Firebase, ejecute:
// flutterfire configure --out=lib/firebase_options.dart
// Guarde el archivo generado por FlutterFire en esta misma ruta.

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

/// Contiene la configuración de Firebase para las plataformas definidas.
/// Selecciona las opciones correspondientes al entorno de ejecución.
/// Permite inicializar Firebase desde el punto de entrada.
class DefaultFirebaseOptions {
  /// Selecciona las opciones de Firebase para la plataforma actual.
  /// Distingue entre las plataformas que admite la configuración.
  /// Devuelve los parámetros para inicializar los servicios de Firebase.
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    throw UnsupportedError('Este proyecto está preparado para Flutter Web.');
  }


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
