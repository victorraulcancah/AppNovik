import 'package:flutter/material.dart';

import '../../../core/utils/format.dart';
import '../../../domain/entities/despacho_almacen_entity.dart';
import 'despacho_almacen_comun.dart';

/// La verificación adicional de un pedido, con el diseño del cliente (16/12): solo se verifica la cantidad de cada
/// producto, tocándolo. El avance se guarda solo con cada toque; con todos contados, "Finalizar verificación" la
/// registra en el Seguimiento.
class DespachoRecuentoView extends StatefulWidget {
  final DespachoPreparacion data;
  final DespachoRecuento recuento;
  final bool enviando;
  final ValueChanged<List<int>> onAvance;
  final ValueChanged<List<int>> onFinalizar;

  const DespachoRecuentoView({
    super.key,
    required this.data,
    required this.recuento,
    required this.enviando,
    required this.onAvance,
    required this.onFinalizar,
  });

  @override
  State<DespachoRecuentoView> createState() => _DespachoRecuentoViewState();
}

/// Los tonos de la pantalla: celeste en la segunda (como en el diseño); en las demás, los de su color.
({Color texto, Color check, Color barra}) _tonos(BuildContext context, int numero) {
  final base = despachoColorVerificacion(context, numero);
  if (numero != 2) return (texto: base, check: base, barra: base);
  return Theme.of(context).brightness == Brightness.dark
      ? (texto: const Color(0xFF7DD3FC), check: const Color(0xFF38BDF8), barra: const Color(0xFF38BDF8))
      : (texto: const Color(0xFF0369A1), check: const Color(0xFF0EA5E9), barra: const Color(0xFF38BDF8));
}

class _DespachoRecuentoViewState extends State<DespachoRecuentoView> {
  late final Set<int> _contados = {...widget.recuento.productos};

  List<int> get _ids => [
    for (final p in widget.data.productos)
      if (_contados.contains(p.productSaleId)) p.productSaleId,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final gris = scheme.onSurfaceVariant;
    final oscuro = theme.brightness == Brightness.dark;
    final productos = widget.data.productos;
    final tonos = _tonos(context, widget.recuento.numero);
    final contados = _ids.length;
    final todos = productos.isNotEmpty && contados == productos.length;
    final unidades = widget.data.totalUnidades;
    final linea = Divider(height: 1, color: scheme.outlineVariant.withValues(alpha: 0.6));

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                decoration: BoxDecoration(
                  color: tonos.barra.withValues(alpha: oscuro ? 0.14 : 0.09),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(Icons.assignment_turned_in_outlined, size: 28, color: tonos.texto),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.recuento.titulo,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: tonos.texto,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                widget.recuento.numero == 2
                                    ? 'Control previo al despacho'
                                    : 'Control adicional, si es necesario',
                                style: theme.textTheme.bodySmall?.copyWith(color: gris),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$contados/${productos.length}',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: tonos.texto,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: productos.isEmpty ? 0 : contados / productos.length,
                        minHeight: 6,
                        color: tonos.barra,
                        backgroundColor: tonos.barra.withValues(alpha: 0.15),
                        semanticsLabel: 'Productos contados',
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 16, 0, 18),
                child: DefaultTextStyle.merge(
                  style: theme.textTheme.bodySmall?.copyWith(color: gris),
                  child: const Row(
                    children: [
                      Expanded(child: Text('Producto')),
                      Text('Cantidad'),
                      SizedBox(width: 14),
                      SizedBox(
                        width: 44,
                        child: FittedBox(fit: BoxFit.scaleDown, child: Text('Check')),
                      ),
                    ],
                  ),
                ),
              ),
              linea,
              for (final p in productos) ...[_fila(context, p, tonos.check), linea],
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${productos.length} producto${productos.length == 1 ? '' : 's'}',
                        style: theme.textTheme.bodyMedium?.copyWith(color: gris),
                      ),
                    ),
                    Text(
                      '$unidades unidad${unidades == 1 ? '' : 'es'}',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: todos && !widget.enviando ? () => widget.onFinalizar(_ids) : null,
                child: const Text('Finalizar verificación'),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _fila(BuildContext context, DespachoProductoPreparacion p, Color color) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final contado = _contados.contains(p.productSaleId);
    return Semantics(
      checked: contado,
      child: InkWell(
        key: ValueKey('recuento-producto-${p.productSaleId}'),
        onTap: widget.enviando
            ? null
            : () {
                setState(() => contado ? _contados.remove(p.productSaleId) : _contados.add(p.productSaleId));
                widget.onAvance(_ids);
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.codigo, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      p.categoria ?? 'Sin categoría',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${formatQuantity(p.cantidad)} und.',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 18),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: contado ? color.withValues(alpha: 0.12) : null,
                  border: Border.all(color: contado ? color : scheme.outlineVariant, width: 2),
                ),
                child: contado ? Icon(Icons.check, size: 24, color: color) : null,
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }
}
