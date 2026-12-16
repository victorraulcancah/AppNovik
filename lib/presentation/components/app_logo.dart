import 'package:flutter/material.dart';
import '../../core/constants/app_constants.dart';

/// Marca de Novik: la "N" azul (la del inicio de sesión y del ícono de la app) y,
/// opcionalmente, el nombre debajo.
class AppLogo extends StatelessWidget {
  final double size;
  final bool showName;

  /// Color del nombre; sobre fondo oscuro se pasa blanco.
  final Color? nameColor;

  const AppLogo({
    super.key,
    this.size = 64,
    this.showName = true,
    this.nameColor,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Semantics(
      label: AppConstants.appName,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/images/logo_n.png',
            width: size,
            height: size,
            fit: BoxFit.contain,
            excludeFromSemantics: true,
          ),
          if (showName) ...[
            const SizedBox(height: 14),
            Text(
              AppConstants.appName,
              style: TextStyle(
                color: nameColor ?? scheme.onSurface,
                fontSize: 28,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
