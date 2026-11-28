import 'dart:async';

import 'package:flutter/material.dart';

import '../core/app_theme.dart';

/// Centraliza la presentación de mensajes temporales.
/// Muestra avisos de éxito o error con un estilo uniforme.
/// Permite informar el resultado de las operaciones a la persona usuaria.
class AppMessage {
  static OverlayEntry? _currentEntry;
  static Timer? _timer;

  /// Registra el origen de los avisos de error para localizar fallos de Firebase.
  /// Incluye la pila de llamadas que llegó hasta el punto común de notificación.
  /// No cambia el mensaje ni el comportamiento visual de la aplicación.
  static void _traceError(String message) {
    debugPrint('========== DECLARAHORARIO APP MESSAGE ERROR ==========');
    debugPrint('Mensaje: $message');
    debugPrintStack(label: 'Origen del aviso de error', stackTrace: StackTrace.current);
    debugPrint('======================================================');
  }

  /// Muestra la información relacionada con show.
  /// Prepara los datos necesarios para completar la operación.
  /// Devuelve el resultado en el formato que requiere el resto del sistema.
  static void show(BuildContext context, String message, {bool isError = false}) {
    if (isError) _traceError(message);
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) {
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger != null) showOnMessenger(messenger, message, isError: isError);
      return;
    }

    _timer?.cancel();
    _currentEntry?.remove();
    _currentEntry = OverlayEntry(
      builder: (overlayContext) {
        final width = MediaQuery.of(overlayContext).size.width;
        return Positioned(
          top: MediaQuery.of(overlayContext).padding.top + 14,
          left: 16,
          right: 16,
          child: IgnorePointer(
            child: SafeArea(
              bottom: false,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: width >= 500 ? 380 : width),
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                      decoration: BoxDecoration(
                        color: isError ? AppPalette.danger : AppPalette.primary,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: const [BoxShadow(color: Color(0x26000000), blurRadius: 16, offset: Offset(0, 5))],
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(isError ? Icons.error_outline : Icons.check_circle_outline, color: Colors.white, size: 20),
                        const SizedBox(width: 10),
                        Flexible(child: Text(message, style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.3))),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    overlay.insert(_currentEntry!);
    _timer = Timer(const Duration(seconds: 3), () {
      _currentEntry?.remove();
      _currentEntry = null;
    });
  }

  /// Muestra la información relacionada con show On Messenger.
  /// Prepara los datos necesarios para completar la operación.
  /// Devuelve el resultado en el formato que requiere el resto del sistema.
  static void showOnMessenger(ScaffoldMessengerState messenger, String message, {bool isError = false, double? width}) {
    if (isError) _traceError(message);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(isError ? Icons.error_outline : Icons.check_circle_outline, color: Colors.white, size: 20),
        const SizedBox(width: 10),
        Flexible(child: Text(message, style: const TextStyle(color: Colors.white, fontSize: 12.5, height: 1.3))),
      ]),
      behavior: SnackBarBehavior.floating,
      backgroundColor: isError ? AppPalette.danger : AppPalette.primary,
      elevation: 4,
      duration: const Duration(seconds: 3),
      width: width,
      margin: width == null ? const EdgeInsets.fromLTRB(12, 0, 12, 14) : null,
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ));
  }
}
