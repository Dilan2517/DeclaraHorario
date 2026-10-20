import 'package:flutter/material.dart';

/// Muestra avisos pequeños dentro de la aplicación, sin una barra gris ancha.
class AppMessage {
  /// Muestra un mensaje de éxito o error usando el ScaffoldMessenger actual.
  static void show(
    BuildContext context,
    String message, {
    bool isError = false,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final screenWidth = MediaQuery.maybeOf(context)?.size.width ?? 900;
    showOnMessenger(
      messenger,
      message,
      isError: isError,
      width: screenWidth >= 500 ? 380 : null,
    );
  }

  /// Permite mostrar el aviso luego de cerrar un diálogo sin usar su contexto.
  static void showOnMessenger(
    ScaffoldMessengerState messenger,
    String message, {
    bool isError = false,
    double? width,
  }) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.check_circle_outline,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  height: 1.3,
                ),
              ),
            ),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: isError
            ? const Color(0xFFAD3F3F)
            : const Color(0xFF176B68),
        elevation: 4,
        duration: const Duration(seconds: 3),
        width: width,
        margin: width == null
            ? const EdgeInsets.fromLTRB(12, 0, 12, 14)
            : null,
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }
}
