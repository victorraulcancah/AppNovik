import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/despacho_agencia_entity.dart';
import '../../../domain/repositories/despacho_agencia_repository.dart';
import '../../components/components.dart';
import 'despacho_agencia_registro.dart';
import 'despacho_reporte_widgets.dart' show DespachoAncho, DespachoPildora, avisar, revisarSesion;

/// Cuerpo de la pestaña "Ajustes" de la Gestión de despachos (pedido del cliente; la web es `modal-agencias.tsx`): las
/// agencias de transporte con sus sedes de origen y de destino y si están activas. Las inactivas no se ofrecen al
/// confirmar un despacho. "Nueva agencia", editar y tocar una agencia abren el registro (datos generales, puntos de
/// envío y puntos de recojo). No lleva encabezado de página: lo pone la pantalla de Despachos.
class DespachoAgenciasView extends StatefulWidget {
  const DespachoAgenciasView({super.key});

  @override
  State<DespachoAgenciasView> createState() => _DespachoAgenciasViewState();
}

class _DespachoAgenciasViewState extends State<DespachoAgenciasView> {
  @override
  Widget build(BuildContext context) => const _GestionAgencias(titulo: true);
}

/// Las agencias en una pantalla completa con su encabezado y la flecha para volver: desde la Información de
/// despacho, para agregar una agencia (o una sede) sin salir del despacho. Al volver, quien la abrió recarga sus
/// agencias.
Future<void> showDespachoAgencias(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => const Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DespachoEncabezadoVolver(titulo: 'Agencias de transporte', subtitulo: 'Sus puntos de envío y de recojo'),
          Expanded(child: _GestionAgencias(titulo: false)),
        ],
      ),
    ),
  ),
);

/// La lista de agencias con su buscador. Con [titulo], arriba va "Agencias de transporte" (en la pestaña Ajustes); en
/// la pantalla completa ya lo dice el encabezado.
class _GestionAgencias extends StatefulWidget {
  final bool titulo;
  const _GestionAgencias({required this.titulo});

  @override
  State<_GestionAgencias> createState() => _GestionAgenciasState();
}

class _GestionAgenciasState extends State<_GestionAgencias> {
  final _buscar = TextEditingController();
  List<DespachoAgencia>? _agencias;
  String? _error;
  bool _cargando = false;
  String _texto = '';

  /// La agencia que se está activando, desactivando o eliminando.
  int? _ocupada;

  DespachoAgenciaRepository get _repo => context.read<DespachoAgenciaRepository>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _cargar());
  }

  @override
  void dispose() {
    _buscar.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    if (!mounted) return;
    setState(() {
      _cargando = true;
      _error = null;
    });
    final result = await _repo.getAgencias();
    if (!mounted) return;
    result.fold(
      (f) {
        revisarSesion(context, f);
        setState(() {
          _cargando = false;
          _error = f.message;
        });
        if (_agencias != null) avisar(context, f.message);
      },
      (lista) => setState(() {
        _cargando = false;
        _agencias = lista;
      }),
    );
  }

  Future<void> _registro({DespachoAgencia? agencia, RegistroPestana pestana = RegistroPestana.general}) async {
    await showDespachoAgenciaRegistro(context, agencia: agencia, pestana: pestana, onCambio: _cargar);
  }

  /// Solo el estado: el servidor no pide los datos generales, que las agencias antiguas pueden no tener.
  Future<void> _cambiarEstado(DespachoAgencia a) async {
    setState(() => _ocupada = a.id);
    final result = await _repo.cambiarEstadoAgencia(id: a.id, activo: !a.activo);
    if (!mounted) return;
    setState(() => _ocupada = null);
    result.fold(
      (f) {
        revisarSesion(context, f);
        avisar(context, f.message);
      },
      (_) {
        avisar(context, a.activo ? 'Agencia desactivada' : 'Agencia activada');
        _cargar();
      },
    );
  }

  Future<void> _eliminar(DespachoAgencia a) async {
    final ok = await showAppConfirm(
      context,
      title: '¿Eliminar ${a.nombre}?',
      message: 'Se eliminan también sus sucursales.',
      icon: Icons.delete_outline,
      confirmLabel: 'Eliminar',
    );
    if (!ok || !mounted) return;
    setState(() => _ocupada = a.id);
    final result = await _repo.eliminarAgencia(a.id);
    if (!mounted) return;
    setState(() => _ocupada = null);
    result.fold(
      (f) {
        revisarSesion(context, f);
        avisar(context, f.message);
      },
      (_) {
        avisar(context, 'Eliminado');
        _cargar();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final agencias = _agencias;
    final texto = _texto.trim().toLowerCase();
    final lista = [
      for (final a in agencias ?? const <DespachoAgencia>[])
        // Como la web: solo por nombre.
        if (texto.isEmpty || a.nombre.toLowerCase().contains(texto)) a,
    ];

    return DespachoAncho(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: widget.titulo
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Agencias de transporte',
                              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            Text(
                              agencias == null ? 'Cargando…' : '${agencias.length} agencias',
                              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        )
                      : const SizedBox.shrink(),
                ),
                FilledButton.icon(
                  // El tema estira los botones rellenos a todo el ancho: aquí va al lado del título.
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: () => _registro(),
                  icon: const Icon(Icons.add),
                  label: const Text('Nueva agencia'),
                ),
              ],
            ),
          ),
          AppSearchBar(
            hint: 'Buscar agencia...',
            controller: _buscar,
            voice: false,
            onChanged: (v) => setState(() => _texto = v),
          ),
          SizedBox(
            height: 2,
            child: _cargando && agencias != null ? const LinearProgressIndicator(minHeight: 2) : null,
          ),
          // Alto fijo con scroll propio: la pantalla no cambia de tamaño con más o menos agencias.
          Expanded(child: _cuerpo(agencias, lista)),
        ],
      ),
    );
  }

  Widget _cuerpo(List<DespachoAgencia>? agencias, List<DespachoAgencia> lista) {
    if (agencias == null) {
      if (_error != null && !_cargando) {
        return AppEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'No se pudieron cargar las agencias',
          message: _error,
          action: AppButton(label: 'Reintentar', icon: Icons.refresh, onPressed: _cargar),
        );
      }
      return const AppSkeletonList(count: 5);
    }
    return RefreshIndicator(
      onRefresh: _cargar,
      child: lista.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                AppEmptyState(
                  icon: agencias.isEmpty ? Icons.inbox_outlined : Icons.search_off,
                  title: agencias.isEmpty ? 'Todavía no hay agencias' : 'Ninguna agencia coincide',
                  message: agencias.isEmpty ? 'Agrega la primera con "Nueva agencia".' : null,
                ),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              itemCount: lista.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, i) => _tarjeta(lista[i]),
            ),
    );
  }

  Widget _tarjeta(DespachoAgencia a) {
    final ocupada = _ocupada == a.id;
    final origen = a.sedes(TipoSede.origen).length;
    final destino = a.sedes(TipoSede.destino).length;
    return AppListCard(
      title: a.nombre,
      lines: [
        if (a.ruc != null || a.razonSocial != null)
          [if (a.ruc != null) 'RUC ${a.ruc}', ?a.razonSocial].join(' · ')
        else
          'Sin datos generales (agencia antigua)',
        if (a.telefono != null) 'Teléfono: ${a.telefono}',
        if (a.web != null) 'Web: ${a.web}',
      ],
      oneLinePrefixes: const ['Web:'],
      footer: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          DespachoPildora(
            texto: 'Origen ($origen)',
            color: const Color(0xFF0284C7),
            icono: Icons.local_shipping_outlined,
          ),
          DespachoPildora(texto: 'Destino ($destino)', color: const Color(0xFF7C3AED), icono: Icons.place_outlined),
          a.activo
              ? const DespachoPildora(texto: 'Activo', color: Color(0xFF15803D))
              : const DespachoPildora(texto: 'Inactivo', color: Color(0xFF64748B)),
        ],
      ),
      footerOnRight: true,
      actions: [
        AppActionButton(
          type: AppActionType.edit,
          label: 'Editar datos generales',
          onPressed: ocupada ? null : () => _registro(agencia: a),
        ),
        PopupMenuButton<String>(
          tooltip: 'Más acciones',
          enabled: !ocupada,
          icon: ocupada
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.more_vert),
          onSelected: (v) => v == 'estado' ? _cambiarEstado(a) : _eliminar(a),
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'estado',
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(a.activo ? Icons.toggle_off_outlined : Icons.toggle_on_outlined),
                title: Text(a.activo ? 'Desactivar' : 'Activar'),
              ),
            ),
            PopupMenuItem(
              value: 'eliminar',
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
                title: Text('Eliminar', style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            ),
          ],
        ),
      ],
      // Tocar la agencia abre sus sedes (puntos de envío primero), como al desplegarla en la web.
      onTap: ocupada ? null : () => _registro(agencia: a, pestana: RegistroPestana.origen),
    );
  }
}
