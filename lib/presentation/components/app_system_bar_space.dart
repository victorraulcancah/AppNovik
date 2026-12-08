import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_theme.dart';

/// Deja libre la barra de navegación del teléfono (los tres botones o la de gestos) en toda la app. Desde Android 15
/// las apps se dibujan también debajo de ella y tapaba el final de las pantallas y de las hojas de abajo.
///
/// La franja va del color de la navegación de la app, así bajo el menú principal se ve como una sola barra. Con el
/// teclado abierto no ocupa nada.
class AppSystemBarSpace extends StatelessWidget {
  final Widget child;
  const AppSystemBarSpace({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        systemNavigationBarColor: AppTheme.brandDark,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarContrastEnforced: false,
      ),
      child: ColoredBox(
        color: AppTheme.brandDark,
        child: SafeArea(top: false, left: false, right: false, child: child),
      ),
    );
  }
}
