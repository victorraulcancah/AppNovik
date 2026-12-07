import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../domain/entities/despacho_entity.dart';
import '../../providers/despachos_provider.dart';
import 'despacho_almacen_comun.dart' show nombrePropio;

// "Listos" y "En camino" (videos del cliente del 07/12): pestañas por modalidad, el total de pedidos y bultos (para
// saber cuántos van en el vehículo), el distrito o la agencia, y en cada tarjeta los bultos y el peso. El cobro va
// solo En camino.

Color _azul(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? const Color(0xFF93C5FD) : const Color(0xFF2563EB);

String despachoBultos(int n) => '$n bulto${n == 1 ? '' : 's'}';

/// Las pestañas y, debajo, "3 pedidos · 7 bultos" con "Distritos" o "Agencias" a la derecha (en Retiro, la tienda).
/// El alto no cambia entre pestañas.
class DespachoPestanas extends StatelessWidget {
  final DespachosProvider provider;
  const DespachoPestanas({super.key, required this.provider});

  @override
  Widget build(BuildContext context) {
    final p = provider;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final escala = MediaQuery.textScalerOf(context);
    final delEstado = p.delEstado;
    final filas = p.filas;
    final bultos = filas.fold<int>(0, (suma, f) => suma + (f.bultos ?? 0));
    final lugares = p.lugares;
    final agencias = p.pestana == ModalidadDespacho.agencia;
    final conLugares = agencias || p.pestana == ModalidadDespacho.delivery;
    // En Retiro no hay nada que filtrar: solo se dice en qué tienda se recoge.
    final tiendas = p.pestana == ModalidadDespacho.tienda
        ? {for (final f in p.dePestana) ?f.destino}
        : const <String>{};

    Widget pestana(ModalidadDespacho? m) {
      final elegida = p.pestana == m;
      final cuenta = m == null ? delEstado.length : delEstado.where((f) => f.modalidad == m).length;
      final color = elegida ? _azul(context) : scheme.onSurfaceVariant;
      final texto = '${m?.lista ?? 'Todos'} ($cuenta)';
      return Semantics(
        button: true,
        selected: elegida,
        child: InkWell(
          onTap: () => p.verPestana(m),
          child: Container(
            height: 18 + escala.scale(20),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: elegida ? _azul(context) : Colors.transparent, width: 2.5)),
            ),
            child: Text(
              texto,
              style: TextStyle(color: color, fontSize: 13.5, fontWeight: elegida ? FontWeight.w700 : FontWeight.w500),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          SizedBox(
            height: 18 + escala.scale(20),
            // Repartidas a lo ancho; si no entran, se achican todas por igual.
            child: LayoutBuilder(
              builder: (context, c) => FittedBox(
                fit: BoxFit.scaleDown,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: c.maxWidth),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [pestana(null), for (final m in ModalidadDespacho.values) pestana(m)],
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 20 + escala.scale(20),
            child: Row(
              children: [
                // Si no entra junto a lo de la derecha, se achica: el total no se corta.
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${filas.length} pedido${filas.length == 1 ? '' : 's'} · ${despachoBultos(bultos)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (conLugares)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 190),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: lugares.isEmpty ? null : () => _elegirLugar(context, agencias: agencias),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              agencias ? Icons.apartment_outlined : Icons.location_on_outlined,
                              size: 17,
                              color: _azul(context),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                p.lugar != null ? nombrePropio(p.lugar!) : (agencias ? 'Agencias' : 'Distritos'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: _azul(context), fontSize: 13.5, fontWeight: FontWeight.w600),
                              ),
                            ),
                            Icon(Icons.keyboard_arrow_down, size: 18, color: _azul(context)),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (tiendas.isNotEmpty)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 170),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.storefront_outlined, size: 17, color: scheme.onSurfaceVariant),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              tiendas.length == 1 ? nombrePropio(tiendas.first) : '${tiendas.length} tiendas',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// "Todos los distritos" o "Todas las agencias" y cada uno con su cuenta; el elegido con ✓.
  Future<void> _elegirLugar(BuildContext context, {required bool agencias}) async {
    final p = provider;
    final lugares = p.lugares;
    final elegido = p.lugar;
    // `''` es "todos": cerrar el panel sin elegir devuelve null y no cambia nada.
    final r = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) {
        Widget opcion(String valor, String texto, int cuenta, bool marcada) => ListTile(
          title: Text(texto),
          onTap: () => Navigator.of(context).pop(valor),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('$cuenta', style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(width: 10),
              SizedBox(width: 20, child: marcada ? Icon(Icons.check, size: 20, color: _azul(context)) : null),
            ],
          ),
        );
        return ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 8),
          children: [
            opcion('', agencias ? 'Todas las agencias' : 'Todos los distritos', p.dePestana.length, elegido == null),
            for (final e in lugares.entries) opcion(e.key, nombrePropio(e.key), e.value, e.key == elegido),
          ],
        );
      },
    );
    if (r != null) p.verLugar(r.isEmpty ? null : r);
  }
}

/// El ⋮ de un pedido En camino (diseño del cliente, 07/12): las acciones con su ícono y, en "Navegación", Waze y
/// Google Maps. Devuelve `incidencia`, `regresar`, `waze` o `maps`.
Future<String?> showAccionesEnCamino(
  BuildContext context, {
  required String documento,
  String? cliente,
  required bool incidencia,
  required bool regresar,
  required bool ruta,
}) => showModalBottomSheet<String>(
  context: context,
  showDragHandle: true,
  useSafeArea: true,
  isScrollControlled: true,
  builder: (context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    void elegir(String key) => Navigator.of(context).pop(key);

    Widget accion(String key, IconData icono, String texto, Color color, Color fondo) => InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => elegir(key),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(12)),
              child: Icon(icono, size: 22, color: color),
            ),
            const SizedBox(width: 14),
            Expanded(child: Text(texto, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600))),
            Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );

    Widget navegar(String key, String imagen, String texto) => Expanded(
      child: Material(
        color: scheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => elegir(key),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
            child: Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: Image.asset(imagen, width: 44, height: 44, filterQuality: FilterQuality.medium),
                ),
                const SizedBox(height: 10),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(texto, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final acciones = incidencia || regresar;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(documento, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          if (cliente != null)
            Text(
              nombrePropio(cliente),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          const Divider(height: 24),
          if (incidencia)
            accion(
              'incidencia',
              Icons.warning_amber_rounded,
              'Registrar incidencia',
              const Color(0xFFD97706),
              dark ? const Color(0x33D97706) : const Color(0xFFFFF7ED),
            ),
          if (regresar)
            accion('regresar', Icons.undo, 'Regresar a Listo', scheme.onSurfaceVariant, scheme.surfaceContainerHigh),
          if (ruta) ...[
            if (acciones) const Divider(height: 24),
            Text('Navegación', style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 12),
            Row(
              children: [
                navegar('waze', 'assets/images/waze.png', 'Waze'),
                const SizedBox(width: 12),
                navegar('maps', 'assets/images/google_maps.png', 'Google Maps'),
              ],
            ),
          ],
        ],
      ),
    );
  },
);

/// Lo del medio de la tarjeta en Listos y En camino, en tres filas: el ejecutivo y la modalidad (o el distrito o la
/// agencia, en su pestaña); los bultos y el peso; quién lo lleva (o lo embaló) y, solo En camino, el cobro. En Listos
/// una línea separa la primera fila.
class DespachoDatosReparto extends StatelessWidget {
  final FilaDespacho fila;
  final String? ejecutivo;

  /// Con la pestaña Delivery o Agencia, arriba a la derecha va el distrito o la agencia (en Retiro sigue "Retiro").
  final bool conDestino;

  const DespachoDatosReparto({super.key, required this.fila, required this.ejecutivo, required this.conDestino});

  static final _peso = NumberFormat('#,##0.##', 'en_US');
  static final _importe = NumberFormat('#,##0.00', 'en_US');

  @override
  Widget build(BuildContext context) {
    final f = fila;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final dato = theme.textTheme.bodyMedium;
    final gris = theme.colorScheme.onSurfaceVariant;
    final destino = conDestino && f.destino != null && f.modalidad != ModalidadDespacho.tienda
        ? nombrePropio(f.destino!)
        : f.modalidad?.lista;
    final enCamino = f.estado == EstadoDespacho.enCamino;
    final cobra = f.cobrar && f.importe != null;

    Widget celda(IconData icono, String texto, {bool derecha = false}) => Row(
      mainAxisAlignment: derecha ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        Icon(icono, size: 18, color: gris),
        const SizedBox(width: 8),
        Flexible(child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: dato)),
      ],
    );

    Widget fila3(Widget? izquierda, Widget? derecha) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(child: izquierda ?? const SizedBox.shrink()),
          const SizedBox(width: 8),
          ?derecha,
        ],
      ),
    );

    // La columna derecha toma lo que necesita, hasta algo más de la mitad.
    return LayoutBuilder(
      builder: (context, c) {
        Widget? tope(Widget? w) => w == null
            ? null
            : ConstrainedBox(constraints: BoxConstraints(maxWidth: c.maxWidth * 0.58), child: w);
        return Column(
          children: [
            fila3(
              ejecutivo == null ? null : celda(Icons.person_outline, ejecutivo!),
              tope(destino == null ? null : celda(f.modalidad?.icono ?? Icons.place_outlined, destino, derecha: true)),
            ),
            if (!enCamino) const Padding(padding: EdgeInsets.only(top: 10, bottom: 2), child: Divider(height: 1)),
            fila3(
              celda(Icons.inventory_2_outlined,f.bultos == null ? 'Sin bultos' : despachoBultos(f.bultos!)),
              tope(celda(Icons.scale_outlined, f.peso == null ? 'Sin peso' : '${_peso.format(f.peso)} kg', derecha: true)),
            ),
            fila3(
              celda(enCamino ? Icons.local_shipping_outlined : Icons.how_to_reg_outlined, f.responsable ?? '—'),
              !enCamino
                  ? null
                  : tope(
                      Text(
                        cobra ? 'Cobrar ${f.simbolo} ${_importe.format(f.importe)}' : 'No cobrar',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: dato?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: cobra
                              ? (dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309))
                              : (dark ? const Color(0xFF4ADE80) : const Color(0xFF15803D)),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}
