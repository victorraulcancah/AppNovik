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
import '../../utils/download_file.dart';
import 'despacho_acciones.dart';
import 'despacho_agencias_view.dart';
import 'despacho_almacen_comun.dart' show nombrePropio;
import 'despacho_incidencia_sheet.dart';
import 'despacho_info_sheet.dart';
import 'despacho_orden.dart';
import 'despacho_preparacion_page.dart';
import 'despacho_reparto.dart';
import 'despacho_reportes_view.dart';

export 'despacho_almacen_comun.dart' show nombrePropio;

/// Roles de la web (`GestionDespachosController`): los privilegiados hacen todo; almacén prepara; el chofer reparte;
/// contabilidad y los demás roles solo miran (pedido del cliente, 10/12).
const _rolesPrivilegiados = ['Admin Global', 'Ceo Empresa', 'Admin Empresa', 'JEFE COMERCIAL'];
const _rolesAlmacen = ['jefe de almacén', 'auxiliar almacen', 'Almacenero'];
const _rolChofer = 'CHOFER';

bool _privilegiado(SessionContextEntity? s) => s != null && _rolesPrivilegiados.any(s.hasRole);

/// Pestaña Reportes: privilegiados, contabilidad (solo la mira) y jefe de almacén (como la web).
bool despachosConReportes(SessionContextEntity? s) =>
    _privilegiado(s) || (s?.hasRole('Contador') ?? false) || (s?.hasRole('jefe de almacén') ?? false);

/// Pestaña Ajustes (agencias de envío): privilegiados, jefe de almacén y vendedor que no es de almacén ni chofer (como
/// la web).
bool despachosConAjustes(SessionContextEntity? s) =>
    s != null &&
    (_privilegiado(s) ||
        s.hasRole('jefe de almacén') ||
        (s.hasRole('Vendedor') && !(_rolesAlmacen.any(s.hasRole) || s.hasRole(_rolChofer))));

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
  final _search = TextEditingController();
  Timer? _debounce;
  Timer? _teclado;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<DespachosProvider>();
      _search.text = provider.buscar;
      provider.alEntrar();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _teclado?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearchChanged(String text) {
    _debounce?.cancel();
    _teclado?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      if (!mounted) return;
      final provider = context.read<DespachosProvider>();
      await provider.setBuscar(text);
      if (!mounted || _search.text != text || text.trim().isEmpty) return;
      // Con resultados, el teclado se baja para verlos (video del cliente del 13/12), pero solo si se dejó de
      // escribir: así no se cierra a media palabra.
      _teclado = Timer(const Duration(milliseconds: 700), () {
        if (mounted && _search.text == text && provider.filtradas.isNotEmpty) _bajarTeclado();
      });
    });
  }

  void _bajarTeclado() => FocusManager.instance.primaryFocus?.unfocus();

  void _onScanned(String code) {
    _debounce?.cancel();
    _teclado?.cancel();
    // Lo leído con la cámara no necesita teclado.
    _bajarTeclado();
    _search.text = code;
    context.read<DespachosProvider>().setBuscar(code);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const AppPageHeader(
          icon: Icons.local_shipping_outlined,
          title: 'Despachos',
          subtitle: 'Pedidos por despachar y su seguimiento',
          trailing: AppAccountMenu(),
        ),
        Expanded(
          child: _DespachosLista(search: _search, onSearchChanged: _onSearchChanged, onScanned: _onScanned),
        ),
      ],
    );
  }
}

/// Búsqueda y filtros (fijos) y, debajo, las tarjetas de estado y los pedidos, que se deslizan juntos para ver más
/// pedidos (pedido del cliente, como en Reportes). Reportes y Ajustes van en "Acciones", según el rol.
class _DespachosLista extends StatelessWidget {
  final TextEditingController search;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onScanned;

  const _DespachosLista({required this.search, required this.onSearchChanged, required this.onScanned});

  static final _dia = DateFormat('dd/MM/yy');

  List<AppActiveFilter> _activos(DespachosProvider p) {
    final f = p.filtros;
    return [
      if (f.anulados)
        AppActiveFilter(
          id: 'anulados',
          label: 'Solo anulados',
          onRemove: () => p.setFiltros(f.copyWith(anulados: false)),
        ),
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
    final session = context.watch<AuthProvider>().session;
    final activos = _activos(p);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Stack(
          children: [
            Column(
              children: [
                AppSearchBar(
                  controller: search,
                  onChanged: onSearchChanged,
                  onFilter: () => showFiltrosDespachos(context),
                  filterCount: activos.length,
                  onScanned: onScanned,
                ),
                AppActiveFilters(filters: activos, onClear: () => p.setFiltros(const FiltrosDespachos())),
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
                  if (despachosConReportes(session))
                    AppSpeedDialAction(
                      label: 'Reportes',
                      icon: Icons.bar_chart_outlined,
                      color: const Color(0xFF7C3AED),
                      onPressed: () => showDespachoReportes(context),
                    ),
                  if (despachosConAjustes(session))
                    AppSpeedDialAction(
                      label: 'Ajustes',
                      icon: Icons.settings_outlined,
                      color: const Color(0xFF475569),
                      onPressed: () => showDespachoAgencias(context),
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
    final estados = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _EstadosTiles(provider: p),
        _ChipsVista(provider: p),
        if (p.data != null && p.conPestanas) DespachoPestanas(provider: p),
      ],
    );
    final data = p.data;
    if (data == null) {
      return Column(
        children: [
          estados,
          Expanded(
            child: p.error != null
                ? AppEmptyState(
                    icon: Icons.cloud_off_outlined,
                    title: 'No se pudieron cargar los despachos',
                    message: p.error,
                    action: AppButton(label: 'Reintentar', icon: Icons.refresh, onPressed: p.refresh),
                  )
                : const AppSkeletonList(),
          ),
        ],
      );
    }
    final filas = p.filas;
    return AppCardList<FilaDespacho>(
      header: estados,
      items: filas,
      emptyIcon: Icons.local_shipping_outlined,
      emptyTitle: p.conIncidencias
          ? 'Sin pedidos en incidencia'
          : p.conPestanas && p.pestana != null
          ? 'Sin pedidos de ${p.pestana!.lista.toLowerCase()}'
          : p.estado == EstadoDespacho.enCamino
          ? 'Sin pedidos en camino'
          : p.estado != null
          ? 'Sin pedidos en ${p.estado!.titulo.toLowerCase()}'
          : 'No hay pedidos por despachar',
      emptyMessage: p.buscar.isNotEmpty || p.filtros.cuantos > 0
          ? 'Prueba con otra búsqueda o quita los filtros.'
          : (p.filtros.fechas == null ? 'Se ven los pedidos en curso y los entregados de hoy.' : null),
      onRefresh: p.refresh,
      bottomPadding: 96,
      itemBuilder: (context, f, _) => _DespachoCard(
        fila: f,
        lista: data,
        estadoFiltro: p.conIncidencias ? null : p.estado,
        conDestino: p.pestana != null,
      ),
    );
  }
}

/// Las 6 tarjetas de estado con su cuenta (lo filtrado), en una grilla de 3 × 2 (diseño del cliente, 05/12): tocar una
/// filtra la lista por ese estado; tocarla de nuevo vuelve a "Todos". Sin pedidos, "—". Alto fijo: nada se mueve al
/// cambiar los números.
class _EstadosTiles extends StatelessWidget {
  final DespachosProvider provider;
  const _EstadosTiles({required this.provider});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final cargando = provider.data == null;
    // Alto fijo para el tamaño de letra del teléfono: los números cambian sin que nada se mueva.
    final alto = 24 + MediaQuery.textScalerOf(context).scale(46);

    Widget tarjeta(EstadoDespacho e) {
      final elegido = provider.estado == e && !provider.conIncidencias;
      final cuenta = cargando ? 0 : provider.conteo(e);
      return Material(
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
                    Icon(e.icono, size: 20, color: e.color),
                    const Spacer(),
                    Text(
                      cuenta > 0 ? '$cuenta' : '—',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: cuenta > 0 ? e.color : scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                // Con letra grande o pantalla angosta se achica en vez de cortarse ("Por con…").
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(e.titulo, maxLines: 1, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget fila(List<EstadoDespacho> estados) => SizedBox(
      height: alto,
      child: Row(
        children: [
          for (var i = 0; i < estados.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: tarjeta(estados[i])),
          ],
        ],
      ),
    );

    const t = EstadoDespacho.tarjetas;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Column(
        children: [
          fila(t.sublist(0, 3)),
          const SizedBox(height: 8),
          fila(t.sublist(3)),
        ],
      ),
    );
  }
}

/// Sobre la lista (diseño del cliente): lo que se ve con su cuenta ("Por confirmar (5)", "Todos (18)") y, a la
/// derecha, "⚠ Incidencias (2)" (los pedidos en "Incidencia"). Con un estado o las incidencias elegidas, la ✕ vuelve
/// a "Todos".
class _ChipsVista extends StatelessWidget {
  final DespachosProvider provider;
  const _ChipsVista({required this.provider});

  @override
  Widget build(BuildContext context) {
    final p = provider;
    final cargando = p.data == null;
    final abiertas = cargando ? 0 : p.incidenciasAbiertas;
    final scheme = Theme.of(context).colorScheme;
    // Más oscuro en claro, como en el diseño del cliente: se lee mejor sobre el fondo.
    final ambar = Theme.of(context).brightness == Brightness.dark ? const Color(0xFFD97706) : const Color(0xFFB45309);
    final filtrado = p.estado != null || p.conIncidencias;
    final titulo = p.conIncidencias ? 'Incidencias' : (p.estado?.titulo ?? 'Todos');

    Widget enlace(String texto, Color color, VoidCallback? onTap, {IconData? icono, bool elegido = false}) => InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: elegido
            ? BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(999))
            : null,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icono != null) ...[Icon(icono, size: 17, color: color), const SizedBox(width: 4)],
            Text(texto, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13.5)),
          ],
        ),
      ),
    );

    return SizedBox(
      height: 44,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 10, 4),
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      // En Listos y En camino, todos los del estado aunque se vea una pestaña (diseño del cliente).
                      cargando ? titulo : '$titulo (${p.contar(p.conPestanas ? p.delEstado : p.filas)})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  // Volver a "Todos" (también se vuelve tocando de nuevo la tarjeta elegida).
                  if (filtrado && !cargando)
                    Tooltip(
                      message: 'Ver todos',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: p.verTodos,
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Icon(Icons.close, size: 18, color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            enlace(
              cargando ? 'Incidencias' : 'Incidencias ($abiertas)',
              ambar,
              cargando ? null : p.alternarIncidencias,
              icono: Icons.warning_amber_rounded,
              elegido: p.conIncidencias,
            ),
          ],
        ),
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

/// Un pedido de la lista, con el diseño del cliente (07/12): documento con la fecha y el ⋮; el cliente; el ejecutivo
/// comercial (el vendedor) con el ícono de persona y su nombre e inicial del apellido (no para el chofer), y a la
/// derecha la modalidad (con el destino si no es Delivery). En medio, el avance de la preparación y el responsable
/// (con los bultos y "Por cobrar": al filtrar En camino o Entregados, y siempre para el chofer). Abajo, la orden de
/// despacho (D001), el estado (en "Todos"), ⚠ incidencias y "Devuelto", y el botón de lo que toca: Completar datos,
/// Preparar, Continuar, Resolver, Detalle o Ver detalle. El número del documento abre la venta (como en la web, menos
/// para el chofer, el auxiliar y el jefe de almacén). Filtrando Listos o En camino, lo del medio son las tres filas de
/// [DespachoDatosReparto].
class _DespachoCard extends StatelessWidget {
  final FilaDespacho fila;
  final ListaDespachos lista;

  /// Estado elegido en las tarjetas (las columnas de la web dependen de él).
  final EstadoDespacho? estadoFiltro;

  /// En Listos o En camino con una pestaña de modalidad: se muestra el distrito o la agencia.
  final bool conDestino;
  const _DespachoCard({required this.fila, required this.lista, required this.estadoFiltro, required this.conDestino});

  bool get _reparto => estadoFiltro == EstadoDespacho.listo || estadoFiltro == EstadoDespacho.enCamino;

  static final _fecha = DateFormat('dd/MM/yy');

  void _snack(BuildContext context, String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  bool get _bloqueado => fila.estado == EstadoDespacho.porConfirmar && !lista.puedeAbrir;

  /// Ojito de la web: por confirmar abre la Información de despacho (solo quien la llena); en "Incidencia", sus
  /// incidencias para resolverlas; lo demás, los productos.
  Future<void> _abrir(BuildContext context) async {
    final p = context.read<DespachosProvider>();
    final f = fila;
    // Anulado: no se abre; se dice cuándo y quién.
    if (f.anulado != null) {
      return showDocumentoAnulado(context, documento: f.documento, anulacion: f.anulado!, estado: f.etapa ?? f.estado);
    }
    if (_bloqueado) return _snack(context, 'Falta que el vendedor confirme el despacho');
    if (f.estado == EstadoDespacho.incidencia) return _verIncidencias(context);
    final cambio = f.estado == EstadoDespacho.porConfirmar
        ? await showDespachoInfo(context, saleId: f.saleId, documento: f.documento)
        : await openDespachoPreparacion(context, saleId: f.saleId, documento: f.documento);
    if (cambio) await p.refresh();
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
      case 'verificar':
        if (await openDespachoPreparacion(context, saleId: f.saleId, documento: f.documento, verificar: true)) {
          await p.refresh();
        }
      case 'incidencia':
        await showRegistrarIncidencia(context, saleId: f.saleId, documento: f.documento);
        // Como la web: se recarga siempre, por si se registró una (el pedido pasa a "Incidencias").
        await p.refresh();
      case 'devolver':
        if (await showDevolverCorreccion(context, saleId: f.saleId, documento: f.documento)) await p.refresh();
      case 'regresar':
        if (await showRegresarListo(context, saleId: f.saleId, documento: f.documento)) await p.refresh();
    }
  }

  bool get _conIncidencia =>
      (lista.puedePreparar &&
          const [EstadoDespacho.preparando, EstadoDespacho.listo, EstadoDespacho.enCamino].contains(fila.estado)) ||
      (lista.esChofer && fila.estado == EstadoDespacho.enCamino);

  /// Lo del ⋮, como en la web: Registrar incidencia, y Devolver para corrección o Regresar a Listo según el estado.
  /// Sin "Información de despacho" ni "Ver productos": repetían lo que abre el ojito (pedido del cliente).
  List<AccionPedido> get _acciones => [
    // Volver a contar los productos antes de que salga (pedido del cliente, 16/12).
    if (lista.puedePreparar &&
        fila.anulado == null &&
        !fila.verificacionesCompletas &&
        const [EstadoDespacho.listo, EstadoDespacho.enCamino].contains(fila.estado))
      AccionPedido.verificar,
    if (_conIncidencia) AccionPedido.incidencia,
    if (lista.puedePreparar && fila.estado == EstadoDespacho.enCamino) AccionPedido.regresar,
    if (lista.puedePreparar && fila.estado == EstadoDespacho.porPreparar) AccionPedido.devolver,
  ];

  /// Waze y Google Maps, solo En camino.
  bool get _conRuta => fila.estado == EstadoDespacho.enCamino && fila.ruta != null;

  /// El ⋮ abre el mismo panel en todos los estados (captura del cliente del 13/12).
  Future<void> _panel(BuildContext context) async {
    final key = await showAccionesPedido(
      context,
      documento: fila.documento,
      cliente: fila.cliente,
      acciones: _acciones,
      ruta: _conRuta,
    );
    if (key != null && context.mounted) await _accion(context, key);
  }

  static Color _azul(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? const Color(0xFF93C5FD) : const Color(0xFF2563EB);

  Widget _enlace(BuildContext context, IconData icon, String texto, VoidCallback onTap) {
    // En un anulado, la orden va en gris (PDF del cliente del 14/12).
    final color = fila.anulado == null ? _azul(context) : Theme.of(context).colorScheme.onSurfaceVariant;
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                texto,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// "26/88 und.", la barra y el porcentaje de lo verificado.
  Widget _avance(BuildContext context, AvancePreparacion a) {
    final theme = Theme.of(context);
    final parte = (a.verificadas / a.unidades).clamp(0.0, 1.0);
    const cifras = [FontFeature.tabularFigures()];
    return Tooltip(
      message: '${a.verificadas} de ${a.unidades} unidades verificadas (avance guardado)',
      child: Row(
        children: [
          Text(
            '${a.verificadas}/${a.unidades} und.',
            style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600, fontFeatures: cifras),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: LinearProgressIndicator(
              value: parte,
              minHeight: 8,
              borderRadius: BorderRadius.circular(999),
              color: _azul(context),
              backgroundColor: theme.colorScheme.surfaceContainerHigh,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '${(parte * 100).round()}%',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: _azul(context),
              fontWeight: FontWeight.w700,
              fontFeatures: cifras,
            ),
          ),
        ],
      ),
    );
  }

  /// El botón de la tarjeta (diseño del cliente: "Completar datos", "Preparar"): lo que abre el ojito de la web, con
  /// el nombre de lo que toca hacer. Relleno si le toca a quien lo ve; si no, suave. Sin botón si aún no se puede abrir.
  ({String texto, bool principal})? _boton() {
    final f = fila;
    // Del anulado solo queda "Detalle" En camino, como en el PDF del cliente; como la tarjeta, avisa que se anuló.
    if (f.anulado != null) {
      return f.estado == EstadoDespacho.enCamino ? (texto: 'Detalle', principal: false) : null;
    }
    if (_bloqueado) return null;
    return switch (f.estado) {
      EstadoDespacho.porConfirmar => (texto: 'Completar datos', principal: true),
      EstadoDespacho.incidencia => lista.puedeResolver
          ? (texto: 'Resolver', principal: true)
          : (texto: 'Ver incidencias', principal: false),
      EstadoDespacho.porPreparar when lista.puedePreparar => (texto: 'Preparar', principal: true),
      EstadoDespacho.preparando when lista.puedePreparar => (texto: 'Continuar', principal: true),
      // En camino dice "Detalle"; Listos y el resto, "Ver detalle" (diseños del cliente).
      _ => (texto: estadoFiltro == EstadoDespacho.enCamino ? 'Detalle' : 'Ver detalle', principal: false),
    };
  }

  @override
  Widget build(BuildContext context) {
    final f = fila;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tenue = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    // "Por cobrar", como la columna de la web: al filtrar En camino o Entregados, y siempre para el chofer.
    final conCobro =
        lista.esChofer || estadoFiltro == EstadoDespacho.enCamino || estadoFiltro == EstadoDespacho.entregado;
    final cobra = f.cobrar && f.importe != null;
    final cobro = !conCobro
        ? null
        : cobra
        ? 'Por cobrar ${f.simbolo} ${NumberFormat('#,##0.00', 'en_US').format(f.importe)}'
        // Por agencia no se cobra: no se dice nada (pedido del cliente, 17/12).
        : (f.modalidad != null && f.modalidad != ModalidadDespacho.agencia ? 'No cobrar' : null);
    final boton = _boton();
    final ejecutivo = !lista.esChofer && f.ejecutivo != null ? nombrePropio(nombreEInicial(f.ejecutivo!)) : null;
    // Diseño del cliente (11/12): a la derecha solo la modalidad y, debajo, dos filas con el destino: la agencia y a
    // dónde llega, o en Delivery el distrito. En tienda sigue "Retiro · almacén"; sin el dato de la agencia (un
    // servidor sin actualizar), el destino queda junto a la modalidad como antes.
    final destinos = <(IconData, String)>[
      if (f.modalidad == ModalidadDespacho.agencia && f.agenciaNombre != null) ...[
        (f.modalidad!.icono, nombrePropio(f.agenciaNombre!)),
        if (f.agenciaDestino != null) (Icons.location_on_outlined, nombrePropio(f.agenciaDestino!)),
      ] else if (f.modalidad == ModalidadDespacho.delivery && f.destino != null)
        (Icons.location_on_outlined, nombrePropio(f.destino!)),
    ];
    final modalidad = [
      if (f.modalidad != null) f.modalidad!.lista,
      if (f.modalidad != ModalidadDespacho.delivery && destinos.isEmpty) ?f.destino,
    ].join(' · ');
    // 0 bultos: va dentro del paquete de otro pedido del mismo cliente (pedido del cliente, 15/12).
    final bultos = f.incluidoEn != null
        ? 'En ${f.incluidoEn}'
        : f.bultos == null
        ? null
        : '${f.bultos} bulto${f.bultos == 1 ? '' : 's'}';
    final detalle = [?f.responsable, ?bultos].join(' · ');
    // Un anulado no muestra el avance de la preparación: solo "Anulado".
    final avance = f.anulado == null && f.estado == EstadoDespacho.preparando && (f.avance?.unidades ?? 0) > 0 ? f.avance : null;
    final dato = theme.textTheme.bodyMedium;
    const linea = Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider(height: 1));

    return AppPressScale(
      scale: 0.985,
      child: Material(
        color: scheme.surfaceContainerLowest,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        child: InkWell(
          onTap: () => _abrir(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 4, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Documento, fecha y ⋮.
                Row(
                  children: [
                    Expanded(
                      child: lista.puedeAbrir
                          ? _DocumentoVenta(saleId: f.saleId, documento: f.documento)
                          : Text(
                              f.documento,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              // Chico: lo que resalta es el cliente (video del 10/12).
                              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                            ),
                    ),
                    if (f.anulado != null) ...[
                      // En lugar de la fecha, "Anulado", sin cambiar el alto de la fila. Listos y En camino llevan
                      // además el ⋮ (PDF del cliente), que explica por qué no se hace nada.
                      const SizedBox(height: 48, child: Center(child: _Anulado())),
                      if (f.estado == EstadoDespacho.listo || f.estado == EstadoDespacho.enCamino)
                        IconButton(
                          tooltip: 'Documento anulado',
                          icon: const Icon(Icons.more_vert),
                          onPressed: () => _abrir(context),
                        )
                      else
                        const SizedBox(width: 12),
                    ] else ...[
                      if (f.fecha != null) Text(_fecha.format(f.fecha!), style: tenue),
                      IconButton(
                        tooltip: 'Más acciones',
                        icon: const Icon(Icons.more_vert),
                        // Sin nada que hacer (un vendedor sin dirección de ruta), apagado.
                        onPressed: _acciones.isNotEmpty || _conRuta ? () => _panel(context) : null,
                      ),
                    ],
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (f.cliente != null)
                        Text(
                          nombrePropio(f.cliente!),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      // Listos y En camino (diseño del cliente): también el chofer ve el nombre del ejecutivo.
                      if (_reparto)
                        DespachoDatosReparto(
                          fila: f,
                          ejecutivo: f.ejecutivo == null ? null : nombrePropio(nombreEInicial(f.ejecutivo!)),
                          conDestino: conDestino,
                        ),
                      // El ejecutivo comercial (el vendedor) con el ícono de persona; la modalidad a la derecha.
                      if (!_reparto && (ejecutivo != null || modalidad.isNotEmpty))
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Row(
                            children: [
                              if (ejecutivo != null) ...[
                                Icon(Icons.person_outline, size: 18, color: scheme.onSurfaceVariant),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 2,
                                  child: Text(ejecutivo, maxLines: 1, overflow: TextOverflow.ellipsis, style: dato),
                                ),
                              ],
                              // El carrito y la modalidad, pegados al borde derecho (pedido del cliente).
                              if (modalidad.isNotEmpty)
                                Expanded(
                                  flex: 3,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      const SizedBox(width: 8),
                                      if (f.modalidad != null) ...[
                                        Icon(f.modalidad!.icono, size: 18, color: scheme.onSurfaceVariant),
                                        const SizedBox(width: 8),
                                      ],
                                      Flexible(
                                        child: Text(
                                          modalidad,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: dato,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      if (!_reparto)
                        for (final (icono, texto) in destinos)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Row(
                              children: [
                                Icon(icono, size: 18, color: scheme.onSurfaceVariant),
                                const SizedBox(width: 8),
                                Expanded(child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: dato)),
                              ],
                            ),
                          ),
                      // El avance de la preparación y quién la lleva.
                      if (!_reparto && (avance != null || detalle.isNotEmpty || cobro != null)) ...[
                        linea,
                        if (avance != null) _avance(context, avance),
                        if (detalle.isNotEmpty || cobro != null)
                          Padding(
                            padding: EdgeInsets.only(top: avance == null ? 0 : 10),
                            child: Row(
                              children: [
                                if (detalle.isNotEmpty) ...[
                                  Icon(
                                    f.responsable != null ? Icons.how_to_reg_outlined : Icons.inventory_2_outlined,
                                    size: 18,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                Expanded(
                                  child: Text(detalle, maxLines: 1, overflow: TextOverflow.ellipsis, style: dato),
                                ),
                                if (cobro != null) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    cobro,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: cobra ? const Color(0xFFB45309) : const Color(0xFF15803D),
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                      ],
                      // La orden de despacho, el estado (en "Todos" o en Incidencias), ⚠ y "Devuelto"; el botón a la
                      // derecha. En pantallas angostas o con letra grande, el botón baja a su propia fila.
                      // De un anulado sin orden que mostrar, nada: su estado es solo "Anulado" (pedido del cliente, 15/12).
                      if (f.anulado == null || f.despacho != null) linea,
                      if (f.anulado == null || f.despacho != null)
                      LayoutBuilder(
                        builder: (context, c) {
                          final insignias = Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                if (f.despacho != null)
                                  _enlace(
                                    context,
                                    Icons.receipt_long_outlined,
                                    f.despacho!,
                                    () => showOrdenDespacho(context, saleId: f.saleId, despacho: f.despacho!),
                                  ),
                                // Preparando ya se ve en la barra de avance.
                                if (estadoFiltro == null && avance == null && f.anulado == null)
                                  EstadoDespachoBadge(estado: f.estado, avance: f.avance),
                                if (f.incidencias > 0 && f.anulado == null)
                                  Tooltip(
                                    message: '${f.incidencias} incidencia${f.incidencias == 1 ? '' : 's'} sin resolver',
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(999),
                                      onTap: () => _verIncidencias(context),
                                      child: AppStatusBadge(label: '⚠ ${f.incidencias}', tone: AppBadgeTone.warning),
                                    ),
                                  ),
                                if (f.devuelto != null && f.anulado == null)
                                  Tooltip(
                                    message: 'Devuelto por almacén para corrección: ${f.devuelto}',
                                    triggerMode: TooltipTriggerMode.tap,
                                    child: const Icon(Icons.undo, size: 16, color: Color(0xFFF97316)),
                                  ),
                              ],
                            );
                          if (boton == null) return insignias;
                          final btn = _BotonTarjeta(
                            texto: boton.texto,
                            principal: boton.principal,
                            onPressed: () => _abrir(context),
                          );
                          // En Listos y En camino va al lado de la orden aun con letra grande.
                          if (c.maxWidth < MediaQuery.textScalerOf(context).scale(_reparto ? 220 : 260)) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Align(alignment: Alignment.centerLeft, child: insignias),
                                const SizedBox(height: 8),
                                Align(alignment: Alignment.centerRight, child: btn),
                              ],
                            );
                          }
                          return Row(
                            children: [Expanded(child: insignias), const SizedBox(width: 8), btn],
                          );
                        },
                      ),
                      // El que estaba en Incidencias avisa según la etapa donde quedó el pedido.
                      if (f.anulado != null) _AvisoAnulado(anulacion: f.anulado!, estado: f.etapa ?? f.estado),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// La etiqueta roja "Anulado" de la tarjeta.
class _Anulado extends StatelessWidget {
  const _Anulado();

  @override
  Widget build(BuildContext context) {
    final rojo = Theme.of(context).colorScheme.error;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: rojo.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.block, size: 15, color: rojo),
          const SizedBox(width: 6),
          Text('Anulado', style: TextStyle(color: rojo, fontWeight: FontWeight.w700, fontSize: 13)),
        ],
      ),
    );
  }
}

/// Abajo de la tarjeta de un anulado: cuándo y qué no hacer, según la etapa en la que estaba.
class _AvisoAnulado extends StatelessWidget {
  final AnulacionDocumento anulacion;
  final EstadoDespacho estado;

  const _AvisoAnulado({required this.anulacion, required this.estado});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rojo = theme.colorScheme.error;
    final fecha = anulacion.fecha;
    final aviso = switch (estado) {
      EstadoDespacho.porConfirmar => 'No confirmar despacho',
      EstadoDespacho.porPreparar => 'No iniciar preparación',
      EstadoDespacho.preparando => 'Detener preparación',
      EstadoDespacho.listo => 'No entregar. Reubicar productos.',
      EstadoDespacho.enCamino => 'No entregar. Retornar a almacén.',
      _ => 'Documento anulado',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider(height: 1)),
        Row(
          children: [
            Expanded(
              child: Text(
                'Fecha de anulación',
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
            Text(
              fecha == null ? '—' : '${DateFormat('dd/MM').format(fecha)} · ${horaDespacho(fecha)}',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: rojo.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
          child: Row(
            children: [
              Icon(Icons.error_outline, size: 18, color: rojo),
              const SizedBox(width: 8),
              Expanded(
                child: Text(aviso, style: TextStyle(color: rojo, fontWeight: FontWeight.w600, fontSize: 13)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// El número del documento como enlace: abre la venta (nota de venta, factura o boleta).
class _DocumentoVenta extends StatefulWidget {
  final int saleId;
  final String documento;
  const _DocumentoVenta({required this.saleId, required this.documento});

  @override
  State<_DocumentoVenta> createState() => _DocumentoVentaState();
}

class _DocumentoVentaState extends State<_DocumentoVenta> {
  bool _abriendo = false;

  /// Los toques repetidos mientras carga no abren dos veces (ni caen en la tarjeta).
  Future<void> _abrir() async {
    if (_abriendo) return;
    _abriendo = true;
    await abrirDocumentoDespacho(context, saleId: widget.saleId);
    _abriendo = false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Tooltip(
        message: 'Ver documento',
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: _abrir,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              widget.documento,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    );
  }
}

/// El botón de la tarjeta del pedido: relleno ("Completar datos", "Preparar") o suave ("Ver detalle"), con ›.
class _BotonTarjeta extends StatelessWidget {
  final String texto;
  final bool principal;
  final VoidCallback onPressed;
  const _BotonTarjeta({required this.texto, required this.principal, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    // Azul, como en el diseño del cliente: relleno para lo que toca hacer, celeste suave para ver.
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fondo = principal ? const Color(0xFF2563EB) : (dark ? const Color(0xFF1E3A8A) : const Color(0xFFDBEAFE));
    final colorTexto = principal ? Colors.white : (dark ? const Color(0xFFBFDBFE) : const Color(0xFF1E40AF));
    final estilo = ButtonStyle(
      backgroundColor: WidgetStatePropertyAll(fondo),
      foregroundColor: WidgetStatePropertyAll(colorTexto),
      // El tema hace los botones de todo el ancho; este va al lado de la orden de despacho.
      minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
      padding: const WidgetStatePropertyAll(EdgeInsets.fromLTRB(18, 0, 10, 0)),
      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
    );
    final hijo = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            texto,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
        ),
        const SizedBox(width: 2),
        const Icon(Icons.chevron_right, size: 18),
      ],
    );
    return FilledButton(style: estilo, onPressed: onPressed, child: hijo);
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
          // Arriba de todo, para encontrarlos rápido (pedido del cliente: en el filtro, no en una tarjeta).
          const AppSectionTitle('Documentos'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Todos'),
                selected: !f.anulados,
                onSelected: (_) => draft.value = f.copyWith(anulados: false),
              ),
              ChoiceChip(
                avatar: const Icon(Icons.block, size: 18),
                label: const Text('Anulados'),
                selected: f.anulados,
                onSelected: (_) => draft.value = f.copyWith(anulados: true),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Los anulados hoy se ven hasta la medianoche.',
            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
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

/// "GEORGE BECERRA" → "GEORGE B.": el nombre y la inicial del apellido (pedido del cliente, como el Responsable).
String nombreEInicial(String nombre) {
  final partes = nombre.trim().split(RegExp(r'\s+'));
  if (partes.length < 2) return nombre.trim();
  return '${partes.first} ${partes[1].characters.first}.';
}
