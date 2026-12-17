import 'package:flutter/material.dart';

import '../../../core/utils/format.dart';
import '../../../domain/entities/despacho_almacen_entity.dart';
import 'despacho_almacen_comun.dart';

/// La verificación adicional de un pedido (pedido del cliente, video del 16/12): se vuelven a contar los productos
/// antes de que salga, tocando cada uno. "Guardar" deja el avance para seguir después; con todos contados, "Finalizar"
/// la registra en el Seguimiento.
class DespachoRecuentoView extends StatefulWidget {
  final DespachoPreparacion data;
  final DespachoRecuento recuento;
  final bool enviando;
  final Future<void> Function(List<int> productos, {required bool finalizar}) onGuardar;
  final VoidCallback onVolver;

  const DespachoRecuentoView({
    super.key,
    required this.data,
    required this.recuento,
    required this.enviando,
    required this.onGuardar,
    required this.onVolver,
  });

  @override
  State<DespachoRecuentoView> createState() => _DespachoRecuentoViewState();
}

class _DespachoRecuentoViewState extends State<DespachoRecuentoView> {
  late final Set<int> _contados = {...widget.recuento.productos};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final productos = widget.data.productos;
    final color = despachoColorVerificacion(context, widget.recuento.numero);
    final contados = productos.where((p) => _contados.contains(p.productSaleId)).toList();
    final unidades = contados.fold(0, (s, p) => s + p.unidades);
    final total = widget.data.totalUnidades;
    final todos = productos.isNotEmpty && contados.length == productos.length;
    final ids = [for (final p in contados) p.productSaleId];

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              Text(
                'Vuelve a contar los productos antes de que salga el pedido.',
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  border: Border.all(color: scheme.outlineVariant),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: DespachoDato(etiqueta: 'Códigos', valor: '${productos.length}', grande: true)),
                        Expanded(child: DespachoDato(etiqueta: 'Unidades', valor: '$total', grande: true)),
                        Expanded(
                          child: DespachoDato(etiqueta: 'Contadas', valor: '$unidades/$total', color: color, grande: true),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: total > 0 ? unidades / total : 0,
                        minHeight: 7,
                        color: color,
                        backgroundColor: scheme.surfaceContainerHighest,
                        semanticsLabel: 'Unidades contadas',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Material(
                color: scheme.surfaceContainerLowest,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: scheme.outlineVariant),
                ),
                child: Column(
                  children: [
                    for (final p in productos) ...[
                      if (!identical(p, productos.first)) Divider(height: 1, color: scheme.outlineVariant),
                      _fila(context, p, color),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        DespachoPie(
          secundario: ids.isEmpty ? 'Volver' : 'Guardar',
          iconoSecundario: Icons.arrow_back,
          onSecundario: widget.enviando
              ? null
              : ids.isEmpty && widget.recuento.productos.isEmpty
              ? widget.onVolver
              : () => widget.onGuardar(ids, finalizar: false),
          principal: 'Finalizar verificación',
          onPrincipal: todos ? () => widget.onGuardar(ids, finalizar: true) : null,
          cargando: widget.enviando,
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
            : () => setState(() => contado ? _contados.remove(p.productSaleId) : _contados.add(p.productSaleId)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              DespachoFotoProducto(img: p.img, codigo: p.codigo, nombre: p.nombre),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.codigo, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                    Text(
                      '${p.categoria ?? 'Sin categoría'} · ${p.marca ?? 'Sin marca'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${formatQuantity(p.cantidad)} und.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 10),
              Icon(
                contado ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 28,
                color: contado ? color : scheme.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
