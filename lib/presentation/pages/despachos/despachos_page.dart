import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/despacho_entity.dart';
import '../../../domain/entities/document_entity.dart' show DownloadedFile;
import '../../../domain/entities/session_context_entity.dart';
import '../../components/components.dart';
import '../../providers/auth_provider.dart';
import '../../providers/despachos_provider.dart';
import '../../providers/reports_provider.dart';
import '../receipt_page.dart';
import '../../utils/download_file.dart';
import 'despacho_acciones.dart';
import 'despacho_agencias_view.dart';
import 'despacho_incidencia_sheet.dart';
import 'despacho_info_sheet.dart';
import 'despacho_orden.dart';
import 'despacho_preparacion_page.dart';
import 'despacho_reportes_view.dart';

/// Roles de la web (`GestionDespachosController`): los privilegiados ven todo; almacén prepara; el chofer reparte.
const _rolesPrivilegiados = ['Admin Global', 'Ceo Empresa', 'Admin Empresa', 'Contador', 'JEFE COMERCIAL'];
const _rolesAlmacen = ['jefe de almacén', 'auxiliar almacen', 'Almacenero'];
const _rolChofer = 'CHOFER';

bool _privilegiado(SessionContextEntity? s) => s != null && _rolesPrivilegiados.any(s.hasRole);

/// Pestaña Reportes: privilegiados y jefe de almacén (como la web).
bool despachosConReportes(SessionContextEntity? s) => _privilegiado(s) || (s?.hasRole('jefe de almacén') ?? false);

/// Pestaña Ajustes (agencias de envío): privilegiados y quien no es de almacén ni chofer (como la web).
bool despachosConAjustes(SessionContextEntity? s) =>
    s != null && (_privilegiado(s) || !(_rolesAlmacen.any(s.hasRole) || s.hasRole(_rolChofer)));

/// Módulo Gestión de despachos (en la web, "Gestión Despachos"): los pedidos a despachar en sus 6 estados (por
/// confirmar, por preparar, preparando, listo, en camino, entregado). Las tarjetas de estado cuentan y filtran; se
/// busca por documento, despacho o cliente (o escaneando); filtros de fechas, modalidad, ejecutivo y cliente; cada
/// pedido abre su Información de despacho (vendedor) o su preparación (almacén y chofer), y su ⋮ tiene incidencias,
/// devolver, regresar a Listo, la ruta y la orden de despacho. Pestañas Reportes y Ajustes según el rol.
class DespachosPage extends StatefulWidget {
  const DespachosPage({super.key});

  @override
  State<DespachosPage> createState() => _DespachosPageState();
}

class _DespachosPageState extends State<DespachosPage> {
  final _tabs = AppTabsController();
  final _search = TextEditingController();
  Timer? _debounce;

  /// Las pestañas Reportes y Ajustes piden sus datos la primera vez que se abren.
  final _abiertas = <int>{0};

  @override
  void initState() {
    super.initState();
    _tabs.addListener(_onTab);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<DespachosProvider>();
      _search.text = provider.buscar;
      provider.ensureLoaded();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _tabs.removeListener(_onTab);
    _tabs.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onTab() => setState(() => _abiertas.add(_tabs.index));

  void _onSearchChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) context.read<DespachosProvider>().setBuscar(text);
    });
  }

  void _onScanned(String code) {
    _debounce?.cancel();
    _search.text = code;
    context.read<DespachosProvider>().setBuscar(code);
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AuthProvider>().session;
    final conReportes = despachosConReportes(session);
    final conAjustes = despachosConAjustes(session);

    final tabs = <AppTabItem>[
      const AppTabItem(label: 'Despachos', icon: Icons.local_shipping_outlined, child: SizedBox.shrink()),
      if (conReportes) const AppTabItem(label: 'Reportes', icon: Icons.bar_chart_outlined, child: SizedBox.shrink()),
      if (conAjustes) const AppTabItem(label: 'Ajustes', icon: Icons.settings_outlined, child: SizedBox.shrink()),
    ];
    // Índice de cada pestaña según las que se ven.
    final iReportes = conReportes ? 1 : -1;
    final iAjustes = conAjustes ? (conReportes ? 2 : 1) : -1;
    // Si cambió el rol y ya no está la pestaña elegida, se vuelve a Despachos (después de dibujar).
    if (_tabs.index >= tabs.length) WidgetsBinding.instance.addPostFrameCallback((_) => _tabs.select(0));

    return Column(
      children: [
        const AppPageHeader(
          icon: Icons.local_shipping_outlined,
          title: 'Despachos',
          subtitle: 'Pedidos por despachar y su seguimiento',
          trailing: AppAccountMenu(),
        ),
        if (tabs.length > 1) AppTabBar(tabs: tabs, controller: _tabs),
        Expanded(
          child: ListenableBuilder(
            listenable: _tabs,
            builder: (context, _) => Stack(
              fit: StackFit.expand,
              children: [
                Visibility(
                  visible: _tabs.index == 0,
                  maintainState: true,
                  child: _DespachosTab(search: _search, onSearchChanged: _onSearchChanged, onScanned: _onScanned),
                ),
                if (iReportes >= 0 && _abiertas.contains(iReportes))
                  Visibility(
                    visible: _tabs.index == iReportes,
                    maintainState: true,
                    child: const DespachoReportesView(),
                  ),
                if (iAjustes >= 0 && _abiertas.contains(iAjustes))
                  Visibility(
                    visible: _tabs.index == iAjustes,
                    maintainState: true,
                    child: const DespachoAgenciasView(),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// La pestaña Despachos: búsqueda, filtros, tarjetas de estado y la lista de pedidos.
class _DespachosTab extends StatelessWidget {
  final TextEditingController search;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onScanned;

  const _DespachosTab({required this.search, required this.onSearchChanged, required this.onScanned});

  static final _dia = DateFormat('dd/MM/yy');

  List<AppActiveFilter> _activos(DespachosProvider p) {
    final f = p.filtros;
    return [
      if (f.fechas != null)
        AppActiveFilter(
          id: 'fechas',
          label: 'Fechas: ${_dia.format(f.fechas!.start)} – ${_dia.format(f.fechas!.end)}',
          onRemove: () => p.setFiltros(f.copyWith(sinFechas: true)),
        ),
      if (f.modalidad != null)
        AppActiveFilter(
          id: 'modalidad',
          label: 'Modalidad: ${f.modalidad!.lista}',
          onRemove: () => p.setFiltros(f.copyWith(sinModalidad: true)),
        ),
      if (f.ejecutivos.isNotEmpty)
        AppActiveFilter(
          id: 'ejecutivos',
          label: '${f.ejecutivos.length > 1 ? 'Ejecutivos' : 'Ejecutivo'}: ${f.ejecutivos.join(', ')}',
          onRemove: () => p.setFiltros(f.copyWith(ejecutivos: const [])),
        ),
      if (f.clientes.isNotEmpty)
        AppActiveFilter(
          id: 'clientes',
          label: '${f.clientes.length > 1 ? 'Clientes' : 'Cliente'}: ${f.clientes.join(', ')}',
          onRemove: () => p.setFiltros(f.copyWith(clientes: const [])),
        ),
    ];
  }

  Future<void> _exportar(BuildContext context) async {
    final p = context.read<DespachosProvider>();
    final r = await p.exportar();
    if (!context.mounted) return;
    if (r.isLeft) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(r.left.message)));
      return;
    }
    await downloadFile(context, DownloadedFile(name: 'Gestion de despachos.xlsx', bytes: r.right));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<DespachosProvider>();
    final activos = _activos(p);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Stack(
          children: [
            Column(
              children: [
                AppSearchBar(
                  hint: 'Buscar documento, despacho o cliente',
                  controller: search,
                  onChanged: onSearchChanged,
                  onFilter: () => showFiltrosDespachos(context),
                  filterCount: activos.length,
                  onScanned: onScanned,
                ),
                AppActiveFilters(filters: activos, onClear: () => p.setFiltros(const FiltrosDespachos())),
                _EstadosTiles(provider: p),
                _ChipsVista(provider: p),
                Expanded(child: _lista(context, p)),
              ],
            ),
            Positioned(
              right: 16,
              bottom: 16,
              child: AppSpeedDial(
                actions: [
                  AppSpeedDialAction(
                    label: 'Actualizar',
                    icon: Icons.refresh,
                    color: const Color(0xFF2563EB),
                    onPressed: p.loading ? null : p.refresh,
                  ),
                  AppSpeedDialAction(
                    label: p.exporting ? 'Exportando…' : 'Exportar Excel',
                    icon: Icons.description_outlined,
                    color: const Color(0xFF0D9488),
                    onPressed: p.exporting || p.filas.isEmpty ? null : () => _exportar(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _lista(BuildContext context, DespachosProvider p) {
    final data = p.data;
    if (data == null) {
      if (p.error != null) {
        return AppEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'No se pudieron cargar los despachos',
          message: p.error,
          action: AppButton(label: 'Reintentar', icon: Icons.refresh, onPressed: p.refresh),
        );
      }
      return const AppSkeletonList();
    }
    final filas = p.filas;
    return AppCardList<FilaDespacho>(
      items: filas,
      emptyIcon: Icons.local_shipping_outlined,
      emptyTitle: p.conIncidencias
          ? 'Sin incidencias abiertas'
          : p.estado != null
          ? 'Sin pedidos en ${p.estado!.titulo.toLowerCase()}'
          : 'No hay pedidos por despachar',
      emptyMessage: p.buscar.isNotEmpty || p.filtros.cuantos > 0
          ? 'Prueba con otra búsqueda o quita los filtros.'
          : (p.filtros.fechas == null ? 'Se ven los pedidos en curso y los entregados de hoy.' : null),
      onRefresh: p.refresh,
      bottomPadding: 96,
      itemBuilder: (context, f, _) =>
          _DespachoCard(fila: f, lista: data, estadoFiltro: p.conIncidencias ? null : p.estado),
    );
  }
}

/// Las 6 tarjetas de estado con su cuenta (lo filtrado): tocar una filtra la lista por ese estado; tocarla de nuevo
/// vuelve a "Todos". Alto fijo: nada se mueve al cambiar los números.
class _EstadosTiles extends StatelessWidget {
  final DespachosProvider provider;
  const _EstadosTiles({required this.provider});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final cargando = provider.data == null;
    // Alto fijo para el tamaño de letra del teléfono: los números cambian sin que nada se mueva.
    return SizedBox(
      height: 30 + MediaQuery.textScalerOf(context).scale(62),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        itemCount: EstadoDespacho.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final e = EstadoDespacho.values[i];
          final elegido = provider.estado == e && !provider.conIncidencias;
          return SizedBox(
            width: 124,
            child: Material(
              color: elegido ? e.color.withValues(alpha: dark ? 0.22 : 0.10) : scheme.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: elegido ? e.color : scheme.outlineVariant, width: elegido ? 1.5 : 1),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: cargando ? null : () => provider.filtrarEstado(e),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(e.icono, size: 18, color: e.color),
                          const Spacer(),
                          Text(
                            cargando ? '–' : '${provider.conteo(e)}',
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: e.color,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      Text(
                        e.titulo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      Text(
                        e.descripcion,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// "Todos (N)" e "Incidencias abiertas N", sobre la lista.
class _ChipsVista extends StatelessWidget {
  final DespachosProvider provider;
  const _ChipsVista({required this.provider});

  @override
  Widget build(BuildContext context) {
    final p = provider;
    final cargando = p.data == null;
    final abiertas = cargando ? 0 : p.incidenciasAbiertas;
    const ambar = Color(0xFFD97706);
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        children: [
          ChoiceChip(
            visualDensity: VisualDensity.compact,
            labelPadding: const EdgeInsets.symmetric(horizontal: 4),
            label: Text(cargando ? 'Todos' : 'Todos (${p.filtradas.length})'),
            selected: p.estado == null && !p.conIncidencias,
            onSelected: cargando ? null : (_) => p.verTodos(),
          ),
          const SizedBox(width: 8),
          ChoiceChip(
            visualDensity: VisualDensity.compact,
            labelPadding: const EdgeInsets.symmetric(horizontal: 4),
            avatar: Icon(Icons.warning_amber_rounded, size: 18, color: abiertas > 0 ? ambar : null),
            label: Text('Incidencias abiertas${cargando ? '' : ' $abiertas'}'),
            selected: p.conIncidencias,
            selectedColor: ambar.withValues(alpha: 0.18),
            onSelected: cargando ? null : (_) => p.alternarIncidencias(),
          ),
        ],
      ),
    );
  }
}

/// Píldora del estado del pedido, como la de la web: borde y texto del color del estado sobre un fondo suave;
/// "Preparando" lleva el avance guardado (5/10).
class EstadoDespachoBadge extends StatelessWidget {
  final EstadoDespacho estado;
  final AvancePreparacion? avance;
  const EstadoDespachoBadge({super.key, required this.estado, this.avance});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final texto = HSLColor.fromColor(estado.color).withLightness(dark ? 0.72 : 0.30).toColor();
    final a = avance;
    final conAvance = estado == EstadoDespacho.preparando && a != null && a.unidades > 0;
    return Tooltip(
      message: conAvance
          ? '${estado.descripcion}: ${a.verificadas} de ${a.unidades} unidades verificadas (avance guardado)'
          : estado.descripcion,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: estado.color.withValues(alpha: dark ? 0.18 : 0.07),
          border: Border.all(color: estado.color.withValues(alpha: 0.35)),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          estado.etiqueta + (conAvance ? ' ${a.verificadas}/${a.unidades}' : ''),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: texto,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

/// Un pedido de la lista (una fila de la tabla de la web): documento, cliente, fecha, ejecutivo (no para el chofer),
/// modalidad y destino, bultos y responsable; "Por cobrar" al filtrar En camino o Entregados (y siempre para el
/// chofer); el estado con ⚠ incidencias (abre sus incidencias) y "Devuelto". Abajo, los enlaces de la web: el
/// documento de la venta (quien puede abrirlo) y la orden de despacho (D001). El ojito y el ⋮, como en la web.
class _DespachoCard extends StatelessWidget {
  final FilaDespacho fila;
  final ListaDespachos lista;

  /// Estado elegido en las tarjetas (las columnas de la web dependen de él).
  final EstadoDespacho? estadoFiltro;
  const _DespachoCard({required this.fila, required this.lista, required this.estadoFiltro});

  static final _fecha = DateFormat('dd/MM/yy');

  void _snack(BuildContext context, String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  bool get _bloqueado => fila.estado == EstadoDespacho.porConfirmar && !lista.puedeAbrir;

  /// Ojito de la web: por confirmar abre la Información de despacho (solo quien la llena); lo demás, los productos.
  Future<void> _abrir(BuildContext context) async {
    final p = context.read<DespachosProvider>();
    final f = fila;
    if (_bloqueado) return _snack(context, 'Falta que el vendedor confirme el despacho');
    final cambio = f.estado == EstadoDespacho.porConfirmar
        ? await showDespachoInfo(context, saleId: f.saleId, documento: f.documento)
        : await openDespachoPreparacion(context, saleId: f.saleId, documento: f.documento);
    if (cambio) await p.refresh();
  }

  /// El documento de la venta (nota de venta o factura/boleta), como en Documentos.
  Future<void> _verDocumento(BuildContext context) async {
    final navigator = Navigator.of(context);
    final r = await context.read<ReportsProvider>().loadSale(fila.saleId);
    if (!context.mounted) return;
    if (r.isLeft) return _snack(context, r.left.message);
    await navigator.push(MaterialPageRoute<void>(builder: (_) => ReceiptPage(document: r.right)));
  }

  Future<void> _verIncidencias(BuildContext context) async {
    final p = context.read<DespachosProvider>();
    final cambio = await showIncidenciasPedido(
      context,
      saleId: fila.saleId,
      documento: fila.documento,
      puedeResolver: lista.puedeResolver,
    );
    if (cambio) await p.refresh();
  }

  Future<void> _accion(BuildContext context, String key) async {
    final p = context.read<DespachosProvider>();
    final f = fila;
    switch (key) {
      case 'waze':
      case 'maps':
        return abrirRutaDespacho(context, f.ruta!, waze: key == 'waze');
      case 'incidencia':
        await showRegistrarIncidencia(context, saleId: f.saleId, documento: f.documento);
        // Como la web: se recarga siempre, por si se registró una (el contador de "Incidencias abiertas").
        await p.refresh();
      case 'devolver':
        if (await showDevolverCorreccion(context, saleId: f.saleId, documento: f.documento)) await p.refresh();
      case 'regresar':
        if (await showRegresarListo(context, saleId: f.saleId, documento: f.documento)) await p.refresh();
    }
  }

  /// Los tres puntitos de la web: Registrar incidencia, Devolver para corrección, Regresar a Listo y Ver ruta (Waze o
  /// Google Maps). Sin "Información de despacho" ni "Ver productos": repetían lo que abre el ojito (pedido del cliente).
  List<PopupMenuEntry<String>> _menu() {
    final f = fila;
    final enCamino = f.estado == EstadoDespacho.enCamino;
    final conIncidencia =
        (lista.puedePreparar &&
            const [EstadoDespacho.preparando, EstadoDespacho.listo, EstadoDespacho.enCamino].contains(f.estado)) ||
        (lista.esChofer && enCamino);
    PopupMenuItem<String> item(String key, IconData icon, String label, Color color, {bool texto = false}) =>
        PopupMenuItem(
          value: key,
          child: Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label, style: texto ? TextStyle(color: color) : null),
              ),
            ],
          ),
        );
    return [
      if (conIncidencia)
        item('incidencia', Icons.warning_amber_rounded, 'Registrar incidencia', const Color(0xFFF59E0B)),
      if (lista.puedePreparar && f.estado == EstadoDespacho.porPreparar)
        item('devolver', Icons.undo, 'Devolver para corrección', const Color(0xFFEA580C), texto: true),
      if (lista.puedePreparar && enCamino) item('regresar', Icons.undo, 'Regresar a Listo', const Color(0xFF0284C7)),
      if (enCamino && f.ruta != null) ...[
        const PopupMenuDivider(),
        item('waze', Icons.navigation_outlined, 'Ver ruta · Abrir en Waze', const Color(0xFF0EA5E9)),
        item('maps', Icons.map_outlined, 'Ver ruta · Abrir en Google Maps', const Color(0xFF16A34A)),
      ],
    ];
  }

  Widget _enlace(BuildContext context, IconData icon, String texto, VoidCallback onTap) {
    final color = Theme.of(context).brightness == Brightness.dark ? const Color(0xFF7DD3FC) : const Color(0xFF0284C7);
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 4),
            Text(
              texto,
              style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = fila;
    final scheme = Theme.of(context).colorScheme;
    // "Por cobrar", como la columna de la web: al filtrar En camino o Entregados, y siempre para el chofer.
    final conCobro =
        lista.esChofer || estadoFiltro == EstadoDespacho.enCamino || estadoFiltro == EstadoDespacho.entregado;
    final cobra = f.cobrar && f.importe != null;
    final cobro = !conCobro
        ? null
        : cobra
        ? '${f.simbolo} ${NumberFormat('#,##0.00', 'en_US').format(f.importe)}'
        : (f.modalidad != null ? 'No cobrar' : null);
    final menu = _menu();

    final lineas = <String>[
      ?f.cliente,
      [
        if (f.fecha != null) _fecha.format(f.fecha!),
        if (!lista.esChofer && f.ejecutivo != null) f.ejecutivo!,
      ].join(' · '),
      [if (f.modalidad != null) f.modalidad!.lista, ?f.destino].join(' · '),
      [
        if (f.bultos != null) '${f.bultos} bulto${f.bultos == 1 ? '' : 's'}',
        if (f.responsable != null) 'Responsable: ${f.responsable}',
      ].join(' · '),
    ].where((l) => l.isNotEmpty).toList();

    return AppListCard(
      title: f.documento,
      lines: lineas,
      trailingTitle: cobro,
      trailingTitleColor: cobra ? const Color(0xFFB45309) : const Color(0xFF15803D),
      trailingCaption: cobro != null && cobra ? 'Por cobrar' : null,
      trailingCaptionColor: scheme.onSurfaceVariant,
      onTap: () => _abrir(context),
      actions: [
        Tooltip(
          message: _bloqueado
              ? 'Falta que el vendedor confirme el despacho'
              : f.estado == EstadoDespacho.porConfirmar
              ? 'Información de despacho'
              : 'Ver productos',
          child: AppActionButton(type: AppActionType.view, onPressed: _bloqueado ? null : () => _abrir(context)),
        ),
        PopupMenuButton<String>(
          tooltip: 'Más acciones',
          enabled: menu.isNotEmpty,
          icon: const Icon(Icons.more_vert),
          itemBuilder: (_) => menu,
          onSelected: (k) => _accion(context, k),
        ),
      ],
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              EstadoDespachoBadge(estado: f.estado, avance: f.avance),
              if (f.incidencias > 0)
                Tooltip(
                  message: '${f.incidencias} incidencia${f.incidencias == 1 ? '' : 's'} sin resolver',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => _verIncidencias(context),
                    child: AppStatusBadge(label: '⚠ ${f.incidencias}', tone: AppBadgeTone.warning),
                  ),
                ),
              if (f.devuelto != null)
                Tooltip(
                  message: 'Devuelto por almacén para corrección: ${f.devuelto}',
                  triggerMode: TooltipTriggerMode.tap,
                  child: const Icon(Icons.undo, size: 16, color: Color(0xFFF97316)),
                ),
            ],
          ),
          if (lista.puedeAbrir || f.despacho != null)
            Wrap(
              spacing: 14,
              children: [
                if (lista.puedeAbrir)
                  _enlace(context, Icons.description_outlined, 'Ver documento', () => _verDocumento(context)),
                if (f.despacho != null)
                  _enlace(
                    context,
                    Icons.receipt_long_outlined,
                    f.despacho!,
                    () => showOrdenDespacho(context, saleId: f.saleId, despacho: f.despacho!),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Panel de filtros: fechas (sin fechas se ve lo que está en curso y los entregados de hoy), modalidad, ejecutivos
/// (no para el chofer ni el vendedor, que solo ve lo suyo) y clientes.
Future<void> showFiltrosDespachos(BuildContext context) async {
  final p = context.read<DespachosProvider>();
  final draft = ValueNotifier<FiltrosDespachos>(p.filtros);
  final verEjecutivos = !(p.data?.esChofer ?? false) && !(p.data?.soloPropios ?? false);
  final applied = await showAppModal(
    context,
    title: 'Filtros Avanzados',
    subtitle: 'Gestión de despachos',
    icon: Icons.filter_list,
    primaryLabel: 'Aplicar Filtros',
    child: AppDisposer(
      onDispose: [draft.dispose],
      child: _FiltrosBody(
        // "Restablecer" de la web: quita todos los filtros y cierra.
        onRestablecer: (ctx) {
          p.setFiltros(const FiltrosDespachos());
          Navigator.of(ctx).pop();
        },
        draft: draft,
        ejecutivos: p.ejecutivos,
        clientes: p.clientes,
        verEjecutivos: verEjecutivos,
      ),
    ),
  );
  if (applied == true) await p.setFiltros(draft.value);
}

class _FiltrosBody extends StatelessWidget {
  final ValueNotifier<FiltrosDespachos> draft;
  final List<String> ejecutivos;
  final List<String> clientes;
  final bool verEjecutivos;
  final void Function(BuildContext context) onRestablecer;

  const _FiltrosBody({
    required this.onRestablecer,
    required this.draft,
    required this.ejecutivos,
    required this.clientes,
    required this.verEjecutivos,
  });

  static final _dia = DateFormat('dd/MM/yyyy');

  String _resumen(List<String> v, {String Function(String)? nombre}) {
    if (v.isEmpty) return 'Todos';
    if (v.length > 1) return '${v.length} elegidos';
    return nombre == null ? v.first : nombre(v.first);
  }

  Future<List<String>?> _elegir(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<String> opciones,
    required List<String> actuales,
    String Function(String)? nombre,
  }) async {
    final chosen = await showAppMultiSelect(
      context,
      title: title,
      icon: icon,
      options: [for (var i = 0; i < opciones.length; i++) (id: i, name: nombre?.call(opciones[i]) ?? opciones[i])],
      selected: [
        for (var i = 0; i < opciones.length; i++)
          if (actuales.contains(opciones[i])) i,
      ],
    );
    return chosen == null ? null : [for (final i in chosen) opciones[i]];
  }

  /// Los rangos rápidos del selector de fechas de la web (los mismos de Reportes).
  static List<(String, DateTimeRange)> _rapidos() {
    final hoy = DateUtils.dateOnly(DateTime.now());
    final lunes = hoy.subtract(Duration(days: hoy.weekday - 1));
    // "Esta semana" de la web empieza el domingo (dayjs sin isoWeek).
    final domingo = hoy.subtract(Duration(days: hoy.weekday % 7));
    final mes = DateTime(hoy.year, hoy.month);
    return [
      (
        'Última semana',
        DateTimeRange(start: lunes.subtract(const Duration(days: 7)), end: lunes.subtract(const Duration(days: 1))),
      ),
      ('Esta semana', DateTimeRange(start: domingo, end: hoy)),
      (
        'Último mes',
        DateTimeRange(start: DateTime(hoy.year, hoy.month - 1), end: mes.subtract(const Duration(days: 1))),
      ),
      ('Este mes', DateTimeRange(start: mes, end: hoy)),
      ('Último año', DateTimeRange(start: DateTime(hoy.year - 1), end: DateTime(hoy.year - 1, 12, 31))),
      ('Este año', DateTimeRange(start: DateTime(hoy.year), end: hoy)),
    ];
  }

  Future<void> _fechas(BuildContext context, FiltrosDespachos f) async {
    final hoy = DateUtils.dateOnly(DateTime.now());
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: hoy,
      initialDateRange: f.fechas,
      helpText: 'Elegir fechas',
      saveText: 'Aplicar',
    );
    if (picked != null) draft.value = f.copyWith(fechas: picked);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<FiltrosDespachos>(
      valueListenable: draft,
      builder: (context, f, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppPickerField(
            label: 'Rango de Fechas',
            value: f.fechas == null ? 'Todas' : '${_dia.format(f.fechas!.start)} – ${_dia.format(f.fechas!.end)}',
            icon: Icons.date_range_outlined,
            onTap: () => _fechas(context, f),
            onClear: f.fechas == null ? null : () => draft.value = f.copyWith(sinFechas: true),
          ),
          const SizedBox(height: 4),
          Text(
            'Vacío: los pedidos en curso y los entregados hoy.',
            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (nombre, rango) in _rapidos())
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(nombre),
                  selected: f.fechas == rango,
                  onSelected: (_) => draft.value = f.copyWith(fechas: rango),
                ),
            ],
          ),
          const AppSectionTitle('Modalidad'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Todas'),
                selected: f.modalidad == null,
                onSelected: (_) => draft.value = f.copyWith(sinModalidad: true),
              ),
              for (final m in ModalidadDespacho.values)
                ChoiceChip(
                  avatar: Icon(m.icono, size: 18),
                  label: Text(m.titulo),
                  selected: f.modalidad == m,
                  onSelected: (_) => draft.value = f.copyWith(modalidad: m),
                ),
            ],
          ),
          if (verEjecutivos) ...[
            const SizedBox(height: 16),
            AppPickerField(
              label: 'Ejecutivos',
              value: _resumen(f.ejecutivos),
              icon: Icons.badge_outlined,
              onTap: () async {
                final v = await _elegir(
                  context,
                  title: 'Ejecutivos',
                  icon: Icons.badge_outlined,
                  opciones: ejecutivos,
                  actuales: f.ejecutivos,
                );
                if (v != null) draft.value = draft.value.copyWith(ejecutivos: v);
              },
              onClear: f.ejecutivos.isEmpty ? null : () => draft.value = f.copyWith(ejecutivos: const []),
            ),
          ],
          const SizedBox(height: 16),
          AppPickerField(
            label: 'Clientes',
            value: _resumen(f.clientes),
            icon: Icons.person_outline,
            onTap: () async {
              final v = await _elegir(
                context,
                title: 'Clientes',
                icon: Icons.groups_outlined,
                opciones: clientes,
                actuales: f.clientes,
              );
              if (v != null) draft.value = draft.value.copyWith(clientes: v);
            },
            onClear: f.clientes.isEmpty ? null : () => draft.value = f.copyWith(clientes: const []),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: const Color(0xFF16A34A)),
              onPressed: () => onRestablecer(context),
              icon: const Icon(Icons.refresh),
              label: const Text('Restablecer'),
            ),
          ),
        ],
      ),
    );
  }
}
