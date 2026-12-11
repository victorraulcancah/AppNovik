import 'dart:async';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import '../../core/constants/app_constants.dart';
import '../../theme/app_theme.dart';
import 'app_master_detail.dart';
import 'app_tabs.dart';
import 'error_banner.dart';

/// Tono del modal: define el color de la franja de cabecera y del botón principal.
enum AppModalTone {
  /// Acciones normales (crear, editar, ver detalle): azul pizarra de la marca.
  normal,

  /// Acciones destructivas (eliminar).
  danger,

  /// Acciones delicadas pero reversibles o de cierre (anular).
  warning,

  /// Cabecera blanca con el ícono en un recuadro suave (diseños del cliente para Despachos). El botón principal
  /// toma el color del tema.
  claro,
}

extension on AppModalTone {
  List<Color> get headerColors => switch (this) {
        AppModalTone.normal || AppModalTone.claro => const [AppTheme.brandDark, AppTheme.brandDarkAlt],
        AppModalTone.danger => const [Color(0xFF7F1D1D), Color(0xFF991B1B)],
        AppModalTone.warning => const [Color(0xFF78350F), Color(0xFF92400E)],
      };

  /// Color del botón principal; en oscuro se aclara para que se distinga del fondo.
  Color buttonColor(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    return switch (this) {
      AppModalTone.normal || AppModalTone.claro => AppTheme.strongFill(brightness),
      AppModalTone.danger =>
        dark ? const Color(0xFFDC2626) : const Color(0xFFB91C1C),
      AppModalTone.warning =>
        dark ? const Color(0xFFD97706) : const Color(0xFFB45309),
    };
  }
}

/// Modal estándar de la app (ver detalle, crear, editar, anular, importar...).
///
/// Cabecera con fondo de color: ícono, título y subtítulo (una línea cada uno).
/// Cuerpo con scroll y pie con dos botones: el secundario (Cancelar, Cerrar...)
/// y el principal. No tiene botón de cerrar: en celular sube como hoja inferior
/// con asa y se cierra deslizando hacia abajo; en tablet es un diálogo
/// centrado que también se cierra tocando fuera.
///
/// Devuelve `true` si se confirmó la acción principal, `null` si se cerró.
///
/// - [onPrimary] puede ser asíncrono: mientras corre, el botón muestra carga.
///   Si lanza una excepción, el modal sigue abierto; si termina bien, se cierra.
/// - [formKey]: si se pasa, el cuerpo se envuelve en un `Form` y la acción
///   principal solo corre si el formulario es válido.
/// - [primaryEnabled]: habilita o deshabilita el botón principal desde dentro
///   del cuerpo (por ejemplo, hasta elegir un archivo).
/// - Con [primaryLabel] `null` no hay botón principal (solo se puede cerrar).
/// - [tabs]: cuando hay muchos campos, en lugar de [child] se pasan pestañas;
///   la barra queda fija bajo la cabecera. Pasa un [tabsController] para
///   validar formularios por pestaña (`AppTabsController.validate`).
/// - [error]: mensaje de error que se muestra fijo sobre el cuerpo (por
///   ejemplo, la respuesta del servidor al guardar).
/// - [pane]: en pantallas con dos paneles (tablet) el modal no se abre: se dibuja en el panel
///   de detalle (`AppMasterDetail`), con el mismo contenido y la misma respuesta. [paneId]
///   identifica al elemento para resaltarlo en la lista. Sin panel o con poco ancho, se abre
///   como siempre.
/// - [keepPaneOpen]: en el panel, la acción principal (por ejemplo "Editar") no vacía el panel:
///   responde `true` y el detalle sigue a la vista mientras se abre el formulario encima.
/// - [fixedHeight]: la ventana tiene un alto fijo (no crece ni se encoge con el contenido ni se
///   mueve con el teclado, que queda encima). Para buscadores, cuya lista cambia al escribir.
/// - [theme]: cambia el tema solo dentro del modal (el de Despachos).
Future<bool?> showAppModal(
  BuildContext context, {
  required String title,
  String? subtitle,
  IconData? icon,
  AppModalTone tone = AppModalTone.normal,
  Widget? child,
  List<AppTabItem>? tabs,
  AppTabsController? tabsController,
  String? primaryLabel = 'Guardar',
  String secondaryLabel = 'Cancelar',
  FutureOr<void> Function()? onPrimary,
  GlobalKey<FormState>? formKey,
  ValueListenable<bool>? primaryEnabled,
  ValueListenable<String?>? error,
  AppPaneController? pane,
  Object? paneId,
  bool keepPaneOpen = false,
  bool fixedHeight = false,
  ThemeData Function(ThemeData base)? theme,
}) {
  assert(child != null || (tabs != null && tabs.isNotEmpty), 'Pasa child o tabs');
  final isTablet =
      MediaQuery.sizeOf(context).width >= AppConstants.tabletBreakpoint;

  Widget build(
    BuildContext ctx, {
    required bool handle,
    bool fill = false,
    bool underKeyboard = false,
    void Function([bool? result])? onClose,
  }) {
    final content = _AppModalContent(
      title: title,
      subtitle: subtitle,
      icon: icon,
      tone: tone,
      primaryLabel: primaryLabel,
      secondaryLabel: secondaryLabel,
      onPrimary: onPrimary,
      formKey: formKey,
      primaryEnabled: primaryEnabled,
      error: error,
      tabs: tabs,
      tabsController: tabsController,
      showHandle: handle,
      fill: fill,
      underKeyboard: underKeyboard,
      onClose: onClose,
      child: child,
    );
    return theme == null ? content : Theme(data: theme(Theme.of(ctx)), child: content);
  }

  // Dos paneles: el detalle va a la derecha, sin abrir nada encima.
  if (pane != null && pane.isWide) {
    return pane.present(
      id: paneId,
      keepOnPrimary: keepPaneOpen,
      builder: (close) => Builder(
        builder: (ctx) => build(ctx, handle: false, fill: true, onClose: close),
      ),
    );
  }

  if (isTablet) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: fixedHeight
              ? SizedBox(
                  height: MediaQuery.sizeOf(ctx).height * 0.8,
                  child: build(ctx, handle: false, fill: true),
                )
              : build(ctx, handle: false),
        ),
      ),
    );
  }

  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      if (fixedHeight) {
        // Alto fijo (el 85 % de la pantalla): el teclado se dibuja encima sin empujar ni achicar la
        // ventana, así no salta al buscar. El cuerpo con scroll sí termina donde empieza el teclado, para
        // que el campo en el que se escribe nunca quede tapado.
        final size = MediaQuery.sizeOf(ctx);
        return SizedBox(
          height: size.height * 0.85,
          child: build(ctx, handle: true, fill: true, underKeyboard: true),
        );
      }
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: build(ctx, handle: true),
      );
    },
  );
}

/// Confirmación sencilla (eliminar, anular): mismo modal, con un mensaje.
/// Devuelve `true` solo si el usuario confirma.
Future<bool> showAppConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String? subtitle,
  IconData? icon,
  String confirmLabel = 'Confirmar',
  AppModalTone tone = AppModalTone.danger,
}) async {
  final result = await showAppModal(
    context,
    title: title,
    subtitle: subtitle,
    icon: icon,
    tone: tone,
    primaryLabel: confirmLabel,
    child: Text(message),
  );
  return result ?? false;
}

class _AppModalContent extends StatefulWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final AppModalTone tone;
  final String? primaryLabel;
  final String secondaryLabel;
  final FutureOr<void> Function()? onPrimary;
  final GlobalKey<FormState>? formKey;
  final ValueListenable<bool>? primaryEnabled;
  final ValueListenable<String?>? error;
  final List<AppTabItem>? tabs;
  final AppTabsController? tabsController;
  final bool showHandle;

  /// En el panel de detalle ocupa todo el alto (el pie queda abajo).
  final bool fill;

  /// El teclado se dibuja encima de la ventana (alto fijo): el cuerpo se acorta para quedar por encima.
  final bool underKeyboard;

  /// Cierra el contenido; sin él (modal normal) se cierra la ruta.
  final void Function([bool? result])? onClose;
  final Widget? child;

  const _AppModalContent({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.tone,
    required this.primaryLabel,
    required this.secondaryLabel,
    required this.onPrimary,
    required this.formKey,
    required this.primaryEnabled,
    required this.error,
    required this.tabs,
    required this.tabsController,
    required this.showHandle,
    required this.fill,
    required this.underKeyboard,
    required this.onClose,
    required this.child,
  });

  @override
  State<_AppModalContent> createState() => _AppModalContentState();
}

class _AppModalContentState extends State<_AppModalContent> {
  bool _busy = false;
  AppTabsController? _ownTabs;
  final _scroll = ScrollController();
  int _lastTab = 0;

  /// Alto del pie (divisor, márgenes y botones): es lo primero que tapa el teclado.
  static const _footerHeight = 85.0;

  /// Cuánto del cuerpo queda debajo del teclado en una ventana de alto fijo.
  double _coveredByKeyboard(BuildContext context) {
    if (!widget.underKeyboard) return 0;
    final covered = MediaQuery.viewInsetsOf(context).bottom - _footerHeight - MediaQuery.paddingOf(context).bottom;
    return covered > 0 ? covered : 0;
  }

  AppTabsController? get _tabs {
    if (widget.tabs == null) return null;
    return widget.tabsController ?? (_ownTabs ??= AppTabsController());
  }

  @override
  void initState() {
    super.initState();
    final tabs = _tabs;
    if (tabs != null) {
      _lastTab = tabs.index;
      tabs.addListener(_onTabChanged);
    }
  }

  /// Al cambiar de pestaña se vuelve arriba: todas miden lo mismo (la más alta), así que, si se venía
  /// desplazado en una larga, una corta quedaría arriba de lo que se ve y la ventana parecería vacía.
  void _onTabChanged() {
    final index = _tabs?.index ?? 0;
    if (index == _lastTab) return;
    _lastTab = index;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _tabs?.removeListener(_onTabChanged);
    _scroll.dispose();
    _ownTabs?.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final form = widget.formKey?.currentState;
    if (form != null && !form.validate()) return;

    setState(() => _busy = true);
    try {
      await widget.onPrimary?.call();
      if (mounted) {
        _close(true);
        // En un panel que se queda abierto el botón vuelve a estar disponible.
        if (mounted && widget.onClose != null) setState(() => _busy = false);
      }
    } catch (_) {
      // El modal sigue abierto; quien llama muestra el error.
      if (mounted) setState(() => _busy = false);
    }
  }

  void _close([bool? result]) {
    final onClose = widget.onClose;
    if (onClose != null) {
      onClose(result);
    } else {
      Navigator.of(context).pop(result);
    }
  }

  Widget _primaryButton(Brightness brightness, bool enabled) {
    return FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        // En el tono claro manda el tema (el azul de Despachos).
        backgroundColor: widget.tone == AppModalTone.claro ? null : widget.tone.buttonColor(brightness),
        foregroundColor: Colors.white,
      ),
      onPressed: (_busy || !enabled) ? null : _confirm,
      child: _busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
            )
          : Text(widget.primaryLabel!),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasPrimary = widget.primaryLabel != null;
    final claro = widget.tone == AppModalTone.claro;
    final titulo = claro ? scheme.onSurface : Colors.white;

    final tabs = _tabs;
    Widget body = tabs != null
        ? AppTabsView(tabs: widget.tabs!, controller: tabs)
        : widget.child!;
    if (widget.formKey != null) {
      body = Form(key: widget.formKey, child: body);
    }

    return Material(
      color: scheme.surfaceContainerLowest,
      child: Column(
        mainAxisSize: widget.fill ? MainAxisSize.max : MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Cabecera con fondo: asa, ícono, título, subtítulo y cierre.
          Container(
            padding: EdgeInsets.fromLTRB(16, widget.showHandle ? 8 : 14, 8, 14),
            decoration: claro
                ? BoxDecoration(
                    color: scheme.surfaceContainerLowest,
                    border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
                  )
                : BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: widget.tone.headerColors,
                    ),
                  ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.showHandle)
                  Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: claro ? scheme.outlineVariant : Colors.white.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (widget.icon != null) ...[
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: claro ? scheme.surfaceContainerHigh : Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(widget.icon, color: claro ? scheme.onSurfaceVariant : Colors.white),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Una línea: los nombres largos se cortan con "…".
                          Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: titulo,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (widget.subtitle != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: claro ? scheme.onSurfaceVariant : Colors.white.withValues(alpha: 0.78),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                ),
              ],
            ),
          ),
          if (tabs != null) AppTabBar(tabs: widget.tabs!, controller: tabs),
          if (widget.error != null)
            ValueListenableBuilder<String?>(
              valueListenable: widget.error!,
              builder: (context, message, _) => message == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                      child: ErrorBanner(message: message),
                    ),
            ),
          Flexible(
            fit: widget.fill ? FlexFit.tight : FlexFit.loose,
            child: Padding(
              // Con el teclado encima (alto fijo), la lista termina donde empieza el teclado; así Flutter
              // lleva a la vista el campo en el que se escribe.
              padding: EdgeInsets.only(bottom: _coveredByKeyboard(context)),
              child: SingleChildScrollView(
                controller: _scroll,
                // Al deslizar la lista el teclado baja y deja ver más.
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.all(20),
                child: body,
              ),
            ),
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: OutlinedButton(
                      style: claro
                          ? OutlinedButton.styleFrom(minimumSize: const Size(0, 52))
                          : OutlinedButton.styleFrom(
                              foregroundColor: scheme.onSurface,
                              side: BorderSide(color: scheme.outline),
                              minimumSize: const Size(0, 52),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(AppTheme.radius),
                              ),
                            ),
                      onPressed: _busy ? null : () => _close(),
                      child: Text(widget.secondaryLabel),
                    ),
                  ),
                  if (hasPrimary) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 3,
                      child: widget.primaryEnabled == null
                          ? _primaryButton(theme.brightness, true)
                          : ValueListenableBuilder<bool>(
                              valueListenable: widget.primaryEnabled!,
                              builder: (context, enabled, _) =>
                                  _primaryButton(theme.brightness, enabled),
                            ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
