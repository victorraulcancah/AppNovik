import 'package:flutter/material.dart';

/// El azul de los botones y de lo elegido en el PDF del cliente ("despacho c.pdf").
const despachoAzulBoton = Color(0xFF3173CF);

/// El estilo de las pantallas de despacho, copiado del PDF del cliente (video del 10/12): fondo blanco separado con
/// líneas, campos blancos con borde y redondeados, y azul para lo elegido y para el botón principal. Solo para
/// Despachos: el resto de la app sigue con su tema.
ThemeData despachoTema(ThemeData base) {
  final dark = base.brightness == Brightness.dark;
  final azul = dark ? const Color(0xFF93C5FD) : despachoAzulBoton;
  final fondo = dark ? const Color(0xFF16181D) : Colors.white;
  final linea = dark ? const Color(0xFF3A414D) : const Color(0xFFDDE3EC);
  final scheme = base.colorScheme.copyWith(
    primary: azul,
    onPrimary: dark ? const Color(0xFF0F172A) : Colors.white,
    primaryContainer: dark ? const Color(0xFF1E3A5F) : const Color(0xFFEFF6FF),
    onPrimaryContainer: dark ? const Color(0xFFBFDBFE) : const Color(0xFF1D4ED8),
    secondaryContainer: dark ? const Color(0xFF1E3A5F) : const Color(0xFFEFF6FF),
    onSecondaryContainer: dark ? const Color(0xFFBFDBFE) : const Color(0xFF1D4ED8),
    surface: fondo,
    onSurface: dark ? const Color(0xFFF4F4F5) : const Color(0xFF1F2937),
    onSurfaceVariant: dark ? const Color(0xFFA7B0BF) : const Color(0xFF55606E),
    surfaceContainerLowest: fondo,
    surfaceContainerLow: dark ? const Color(0xFF1B1E25) : const Color(0xFFF8FAFC),
    surfaceContainer: dark ? const Color(0xFF20242C) : const Color(0xFFF5F7FA),
    surfaceContainerHigh: dark ? const Color(0xFF252A33) : const Color(0xFFF1F4F8),
    surfaceContainerHighest: dark ? const Color(0xFF2B313B) : const Color(0xFFEDF1F6),
    outline: dark ? const Color(0xFF6B7484) : const Color(0xFF8A94A6),
    outlineVariant: linea,
  );

  OutlineInputBorder borde(Color color, [double ancho = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(26),
    borderSide: BorderSide(color: color, width: ancho),
  );
  final boton = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  final letraBoton = base.textTheme.labelLarge?.copyWith(fontSize: 15, fontWeight: FontWeight.w700);

  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: fondo,
    // La letra de los campos, algo más chica: así miden como los del PDF.
    textTheme: base.textTheme.copyWith(bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 15)),
    dividerTheme: DividerThemeData(color: linea),
    // La rayita para arrastrar las hojas, clara como en el PDF.
    bottomSheetTheme: base.bottomSheetTheme.copyWith(dragHandleColor: linea),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: fondo,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
      hintStyle: TextStyle(color: scheme.onSurfaceVariant, fontWeight: FontWeight.w400),
      border: borde(linea),
      enabledBorder: borde(linea),
      disabledBorder: borde(linea),
      focusedBorder: borde(azul, 1.4),
      errorBorder: borde(scheme.error),
      focusedErrorBorder: borde(scheme.error, 1.4),
      prefixIconColor: scheme.onSurfaceVariant,
      suffixIconColor: scheme.onSurfaceVariant,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: despachoAzulBoton,
        foregroundColor: Colors.white,
        // Sin ancho mínimo infinito: hay botones dentro de filas y de ventanas.
        minimumSize: const Size(64, 48),
        shape: boton,
        textStyle: letraBoton,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.onSurface,
        side: BorderSide(color: linea),
        shape: boton,
        textStyle: letraBoton,
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: azul)),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) {
        final color = s.contains(WidgetState.selected)
            ? despachoAzulBoton
            : (dark ? const Color(0xFF4B5563) : const Color(0xFFCBD5E1));
        return s.contains(WidgetState.disabled) ? color.withValues(alpha: 0.5) : color;
      }),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: azul),
  );
}

/// Envuelve una pantalla de despacho con [despachoTema].
class DespachoTema extends StatelessWidget {
  final Widget child;
  const DespachoTema({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Theme(data: despachoTema(Theme.of(context)), child: child);
}

/// El nombre de un campo, en gris y encima de él (así son los formularios del PDF).
class DespachoCampo extends StatelessWidget {
  final String etiqueta;
  final IconData? icono;
  final Widget child;

  /// A la derecha del nombre (el resultado de buscar el DNI): no ocupa una línea más.
  final Widget? nota;
  const DespachoCampo({super.key, required this.etiqueta, this.icono, this.nota, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final estilo = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 4),
          child: Row(
            children: [
              if (icono != null) ...[
                Icon(icono, size: 15, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: 6),
              ],
              if (nota == null)
                Expanded(child: Text(etiqueta, maxLines: 1, overflow: TextOverflow.ellipsis, style: estilo))
              else ...[
                Text(etiqueta, maxLines: 1, style: estilo),
                const SizedBox(width: 8),
                Expanded(child: nota!),
              ],
            ],
          ),
        ),
        child,
      ],
    );
  }
}

/// Selector de "Iniciar traslado" del PDF: pista gris y la elegida en una pastilla blanca con borde y texto azul.
class DespachoSelector<T> extends StatelessWidget {
  final List<({T valor, String titulo})> opciones;
  final T valor;
  final ValueChanged<T>? onChanged;
  const DespachoSelector({super.key, required this.opciones, required this.valor, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          for (final o in opciones)
            Expanded(child: _opcion(theme, o, o.valor == valor)),
        ],
      ),
    );
  }

  Widget _opcion(ThemeData theme, ({T valor, String titulo}) o, bool elegida) {
    final scheme = theme.colorScheme;
    final color = elegida ? scheme.primary : scheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: elegida,
      child: Material(
        color: elegida ? scheme.surfaceContainerLowest : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
          side: BorderSide(color: elegida ? scheme.primary.withValues(alpha: 0.45) : Colors.transparent),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: onChanged == null ? null : () => onChanged!(o.valor),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              // En una sola línea (el cliente no quiere dos): en un teléfono angosto se achica.
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    o.titulo,
                    maxLines: 1,
                    style: theme.textTheme.labelLarge?.copyWith(color: color, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
