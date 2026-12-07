import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/despacho_almacen_entity.dart';
import '../../../domain/entities/despacho_entity.dart';
import '../../../domain/repositories/despacho_almacen_repository.dart';
import '../../components/components.dart';
import '../../utils/success_snack.dart';
import 'despacho_almacen_comun.dart';
import 'despacho_detalle_view.dart' show DespachoBotonSalida;

/// "Iniciar traslado" (diseño del cliente, 07/12), al tocar "Marcar en camino": el pedido listo sale del almacén.
/// Almacén dice quién lo lleva: un chofer registrado u otra persona (se escribe su nombre); el chofer que lo marca se
/// lo lleva él. En agencia se anota además el número de seguimiento. Devuelve `true` si salió.
Future<bool> showDespachoEnCamino(BuildContext context, {required DespachoEmbalaje embalaje}) async {
  final repo = context.read<DespachoAlmacenRepository>();
  // La hoja responde con el mensaje del servidor; cerrarla sin marcar devuelve null.
  final mensaje = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerLowest,
    builder: (_) => _IniciarTraslado(repo: repo, embalaje: embalaje),
  );
  if (mensaje == null) return false;
  if (context.mounted) showSuccessSnack(context, mensaje);
  return true;
}

class _IniciarTraslado extends StatefulWidget {
  final DespachoAlmacenRepository repo;
  final DespachoEmbalaje embalaje;
  const _IniciarTraslado({required this.repo, required this.embalaje});

  @override
  State<_IniciarTraslado> createState() => _IniciarTrasladoState();
}

class _IniciarTrasladoState extends State<_IniciarTraslado> {
  final _nombre = TextEditingController();
  final _seguimiento = TextEditingController();

  /// Pestaña "Otra persona"; sin choferes registrados se empieza ahí.
  late bool _otra = widget.embalaje.choferes.isEmpty;

  /// Con un solo chofer registrado ya viene elegido.
  late DespachoChofer? _chofer = widget.embalaje.choferes.length == 1 ? widget.embalaje.choferes.first : null;

  bool _enviando = false;
  String? _error;

  bool get _agencia => widget.embalaje.detalle.modalidad == ModalidadDespacho.agencia;

  @override
  void dispose() {
    _nombre.dispose();
    _seguimiento.dispose();
    super.dispose();
  }

  Future<void> _marcar() async {
    final e = widget.embalaje;
    final nombre = _otra ? _nombre.text.trim() : '';
    // Si el nombre escrito es el de un chofer registrado, se manda su id (el pedido queda a su cargo).
    final chofer = _otra
        ? e.choferes.where((c) => c.name.trim().toLowerCase() == nombre.toLowerCase()).firstOrNull
        : _chofer;
    final seguimiento = _seguimiento.text.trim();
    setState(() {
      _enviando = true;
      _error = null;
    });
    final r = await widget.repo.enCamino(
      e.saleId,
      choferId: e.esChofer ? null : chofer?.id,
      repartidor: e.esChofer || chofer != null || nombre.isEmpty ? null : nombre,
      seguimiento: _agencia && seguimiento.isNotEmpty ? seguimiento : null,
    );
    if (!mounted) return;
    if (r.isLeft) {
      setState(() {
        _enviando = false;
        _error = r.left.message;
      });
      return;
    }
    Navigator.of(context).pop(r.right ?? 'Pedido en camino');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final gris = scheme.onSurfaceVariant;
    final azul = despachoAzul(context);
    final e = widget.embalaje;

    Widget etiqueta(String texto) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(texto, style: theme.textTheme.bodyMedium?.copyWith(color: gris)),
    );

    Widget persona(String texto, {required bool elegida, VoidCallback? onTap}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        selected: elegida,
        child: Material(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.person_outline, color: gris),
                  const SizedBox(width: 12),
                  Expanded(child: Text(texto, style: theme.textTheme.bodyLarge)),
                  SizedBox(width: 22, child: elegida ? Icon(Icons.check, size: 22, color: azul) : null),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    Widget pestana(String texto, bool otra) {
      final elegida = _otra == otra;
      return Expanded(
        child: Semantics(
          button: true,
          selected: elegida,
          child: InkWell(
            onTap: () {
              FocusScope.of(context).unfocus();
              setState(() => _otra = otra);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: elegida ? azul : scheme.outlineVariant, width: 3)),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  texto,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: elegida ? azul : gris,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 8, 16),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: azul.withValues(alpha: theme.brightness == Brightness.dark ? 0.18 : 0.08),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.local_shipping_outlined, color: azul, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Iniciar traslado', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                      Text(e.codigo ?? e.documento, style: theme.textTheme.bodyMedium?.copyWith(color: gris)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Responsable del traslado', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  if (e.esChofer)
                    persona('Tú llevas este pedido', elegida: true)
                  else ...[
                    Row(
                      children: [
                        pestana('Chofer registrado', false),
                        const SizedBox(width: 20),
                        pestana('Otra persona', true),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Las dos pestañas miden lo mismo (la más alta): la hoja no se mueve al cambiar.
                    IndexedStack(
                      index: _otra ? 1 : 0,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            etiqueta('Chofer'),
                            if (e.choferes.isEmpty)
                              Text('No hay choferes registrados.', style: theme.textTheme.bodyMedium)
                            else
                              for (final c in e.choferes)
                                persona(
                                  nombrePropio(c.name),
                                  elegida: _chofer?.id == c.id,
                                  onTap: () => setState(() => _chofer = _chofer?.id == c.id ? null : c),
                                ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            etiqueta('Nombre'),
                            TextField(
                              controller: _nombre,
                              maxLength: 120,
                              textCapitalization: TextCapitalization.characters,
                              decoration: const InputDecoration(
                                hintText: 'Quién lleva el pedido',
                                prefixIcon: Icon(Icons.person_outline),
                                counterText: '',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                  if (_agencia) ...[
                    const SizedBox(height: 12),
                    etiqueta('N° de seguimiento de la agencia (opcional)'),
                    TextField(
                      controller: _seguimiento,
                      maxLength: 60,
                      decoration: InputDecoration(
                        hintText: 'Clave o guía de ${e.detalle.agencia ?? 'la agencia'}',
                        prefixIcon: const Icon(Icons.confirmation_number_outlined),
                        counterText: '',
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (_error != null)
            Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), child: ErrorBanner(message: _error!)),
          DespachoBotonSalida(texto: 'Marcar en camino', cargando: _enviando, onPressed: _marcar),
        ],
      ),
    );
  }
}
