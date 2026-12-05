import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/despacho_agencia_entity.dart';
import '../../../domain/repositories/despacho_agencia_repository.dart';
import '../../components/components.dart';
import '../../providers/clients_provider.dart';
import 'despacho_reporte_widgets.dart' show DespachoAncho, avisar, despachoBorde, revisarSesion;
import 'despacho_ubigeo_picker.dart';

/// Pestañas del registro de agencia.
enum RegistroPestana { general, origen, destino }

/// Abre el registro de agencia de transporte en pantalla completa (sin [agencia], una nueva) en la pestaña pedida.
/// [onCambio] avisa cada vez que se guarda algo, para recargar la lista de donde se abrió.
Future<void> showDespachoAgenciaRegistro(
  BuildContext context, {
  DespachoAgencia? agencia,
  RegistroPestana pestana = RegistroPestana.general,
  required VoidCallback onCambio,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => _RegistroAgenciaPage(agencia: agencia, pestana: pestana, onCambio: onCambio),
  ),
);

/// Encabezado de una pantalla abierta encima (el mismo `AppPageHeader` de los módulos): el cuadro del ícono es la
/// flecha para volver.
class DespachoEncabezadoVolver extends StatelessWidget {
  final String titulo;
  final String? subtitulo;

  const DespachoEncabezadoVolver({super.key, required this.titulo, this.subtitulo});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        AppPageHeader(icon: Icons.arrow_back, title: titulo, subtitle: subtitulo),
        Positioned(
          left: 16,
          top: MediaQuery.paddingOf(context).top + 12,
          width: 48,
          height: 48,
          child: Tooltip(
            message: 'Volver',
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => Navigator.of(context).maybePop(),
                child: Semantics(button: true, label: 'Volver', child: const SizedBox.expand()),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Registro de agencia de transporte (video del cliente "cambio info de agencias"; la web es `registro-agencia.tsx`):
/// una pantalla con tres pestañas. Datos generales (RUC con lupa, razón social y nombre comercial obligatorios;
/// teléfono y página web opcionales; activa), Puntos de envío (sedes de origen: donde dejamos la mercadería) y Puntos
/// de recojo (sedes de destino: donde la recoge el cliente). Los puntos se agregan cuando la agencia ya está guardada.
/// La pantalla mide siempre lo mismo en las tres pestañas (el contenido se desliza).
class _RegistroAgenciaPage extends StatefulWidget {
  final DespachoAgencia? agencia;
  final RegistroPestana pestana;
  final VoidCallback onCambio;

  const _RegistroAgenciaPage({required this.agencia, required this.pestana, required this.onCambio});

  @override
  State<_RegistroAgenciaPage> createState() => _RegistroAgenciaPageState();
}

class _RegistroAgenciaPageState extends State<_RegistroAgenciaPage> {
  final _tabs = AppTabsController();
  final _formKey = GlobalKey<FormState>();
  final _ruc = TextEditingController();
  final _razonSocial = TextEditingController();
  final _nombre = TextEditingController();
  final _telefono = TextEditingController();
  final _web = TextEditingController();
  bool _activo = true;

  DespachoAgencia? _agencia;
  String? _error;
  bool _guardando = false;
  bool _consultando = false;

  /// Busca el RUC solo cuando se deja de escribir con los 11 dígitos (como la web).
  Timer? _espera;
  String? _consultado;

  DespachoAgenciaRepository get _repo => context.read<DespachoAgenciaRepository>();

  @override
  void initState() {
    super.initState();
    final a = widget.agencia;
    _agencia = a;
    _ruc.text = a?.ruc ?? '';
    _razonSocial.text = a?.razonSocial ?? '';
    _nombre.text = a?.nombre ?? '';
    _telefono.text = a?.telefono ?? '';
    _web.text = a?.web ?? '';
    _activo = a?.activo ?? true;
    _consultado = a?.ruc;
    _tabs.select(widget.pestana.index);
    _tabs.addListener(_alCambiarPestana);
  }

  @override
  void dispose() {
    _espera?.cancel();
    _tabs.removeListener(_alCambiarPestana);
    _tabs.dispose();
    for (final c in [_ruc, _razonSocial, _nombre, _telefono, _web]) {
      c.dispose();
    }
    super.dispose();
  }

  void _alCambiarPestana() {
    FocusScope.of(context).unfocus();
    setState(() {});
  }

  void _alEscribirRuc(String v) {
    _espera?.cancel();
    if (v.length == 11 && v != _consultado) {
      _espera = Timer(const Duration(milliseconds: 700), () => _consultarRuc(avisarSiFalta: false));
    }
  }

  /// RENIEC / SUNAT como en el formulario de clientes: trae la razón social. Si no se encuentra, se escribe a mano.
  Future<void> _consultarRuc({bool avisarSiFalta = true}) async {
    _espera?.cancel();
    final numero = _ruc.text.trim();
    if (numero.length != 11) {
      if (avisarSiFalta) avisar(context, 'Escribe un RUC de 11 dígitos para buscar');
      return;
    }
    setState(() => _consultando = true);
    final result = await context.read<ClientsProvider>().lookup(tipo: 'e', number: numero);
    if (!mounted) return;
    setState(() {
      _consultando = false;
      _consultado = numero;
    });
    final nombre = result.isRight ? (result.right.razonSocial ?? '').trim() : '';
    if (nombre.isEmpty) {
      avisar(context, 'No se encontró el documento: escribe el nombre a mano');
      return;
    }
    _razonSocial.text = nombre;
  }

  Future<void> _guardarGeneral() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    final result = await _repo.guardarAgencia(
      DespachoAgenciaForm(
        id: _agencia?.id,
        ruc: _ruc.text,
        razonSocial: _razonSocial.text,
        nombre: _nombre.text,
        telefono: _telefono.text,
        web: _web.text,
        activo: _activo,
      ),
    );
    if (!mounted) return;
    setState(() => _guardando = false);
    result.fold(
      (f) {
        revisarSesion(context, f);
        setState(() => _error = f.message);
      },
      (guardada) {
        // La respuesta no trae las sedes: se conservan las que ya tenía.
        setState(() {
          _agencia = DespachoAgencia(
            id: guardada.id,
            nombre: guardada.nombre,
            ruc: guardada.ruc,
            razonSocial: guardada.razonSocial,
            telefono: guardada.telefono,
            web: guardada.web,
            activo: guardada.activo,
            sucursales: _agencia?.sucursales ?? const [],
          );
        });
        avisar(context, 'Agencia guardada');
        widget.onCambio();
        _tabs.select(RegistroPestana.origen.index);
      },
    );
  }

  /// Vuelve a pedir la agencia (con sus sedes) después de agregar, editar o eliminar un punto.
  Future<void> _recargar() async {
    widget.onCambio();
    final id = _agencia?.id;
    if (id == null) return;
    final result = await _repo.getAgencias();
    if (!mounted) return;
    result.fold((f) => revisarSesion(context, f), (lista) {
      final a = lista.where((x) => x.id == id).firstOrNull;
      if (a != null) setState(() => _agencia = a);
    });
  }

  Future<void> _formularioPunto(TipoSede tipo, [DespachoSucursal? punto]) async {
    final agenciaId = _agencia?.id;
    if (agenciaId == null) return;
    final guardado = await showDespachoPuntoForm(context, agenciaId: agenciaId, tipo: tipo, punto: punto);
    if (guardado == true && mounted) {
      avisar(context, punto == null ? 'Punto agregado' : 'Punto guardado');
      _recargar();
    }
  }

  Future<void> _eliminarPunto(DespachoSucursal s) async {
    final ok = await showAppConfirm(
      context,
      title: '¿Eliminar el punto?',
      message: '${s.nombre} (${s.ubicacionCorta}). Un punto que ya se usó en un despacho no se puede eliminar.',
      icon: Icons.delete_outline,
      confirmLabel: 'Eliminar',
    );
    if (!ok || !mounted) return;
    final result = await _repo.eliminarSucursal(s.id);
    if (!mounted) return;
    result.fold(
      (f) {
        revisarSesion(context, f);
        avisar(context, f.message);
      },
      (_) {
        avisar(context, 'Punto eliminado');
        _recargar();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final agencia = _agencia;
    final tabs = [
      AppTabItem(label: 'Datos generales', icon: Icons.apartment_outlined, child: _general()),
      AppTabItem(
        label: TipoSede.origen.titulo,
        icon: Icons.local_shipping_outlined,
        badge: agencia?.sedes(TipoSede.origen).length,
        child: _puntos(TipoSede.origen),
      ),
      AppTabItem(
        label: TipoSede.destino.titulo,
        icon: Icons.place_outlined,
        badge: agencia?.sedes(TipoSede.destino).length,
        child: _puntos(TipoSede.destino),
      ),
    ];
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DespachoEncabezadoVolver(
            titulo: agencia == null ? 'Registro de agencia' : 'Agencia ${agencia.nombre}',
            subtitulo: agencia == null ? 'Agencia de transporte nueva' : 'Datos generales y sus puntos',
          ),
          AppTabBar(tabs: tabs, controller: _tabs),
          Expanded(
            child: AppTabsView(tabs: tabs, controller: _tabs),
          ),
          _pie(),
        ],
      ),
    );
  }

  /// Anterior / Guardar y continuar / Siguiente / Terminar, como el pie de la ventana de la web.
  Widget _pie() {
    final scheme = Theme.of(context).colorScheme;
    final paso = _tabs.index;
    final Widget principal = switch (RegistroPestana.values[paso]) {
      RegistroPestana.general => FilledButton.icon(
        onPressed: _guardando ? null : _guardarGeneral,
        icon: _guardando
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
              )
            : const Icon(Icons.arrow_forward),
        label: const Text('Guardar y continuar'),
      ),
      RegistroPestana.origen => FilledButton.icon(
        onPressed: () => _tabs.select(RegistroPestana.destino.index),
        icon: const Icon(Icons.arrow_forward),
        label: const Text('Siguiente'),
      ),
      RegistroPestana.destino => FilledButton(
        onPressed: () => Navigator.of(context).maybePop(),
        child: const Text('Terminar'),
      ),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: DespachoAncho(
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: OutlinedButton(
                    style: despachoBorde(context).copyWith(minimumSize: const WidgetStatePropertyAll(Size(0, 52))),
                    onPressed: paso > 0 ? () => _tabs.select(paso - 1) : () => Navigator.of(context).maybePop(),
                    child: Text(paso > 0 ? 'Anterior' : (_agencia == null ? 'Cancelar' : 'Cerrar')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(flex: 3, child: SizedBox(height: 52, child: principal)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _general() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const gap = SizedBox(height: 16);
    return Form(
      key: _formKey,
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          DespachoAncho(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) ...[ErrorBanner(message: _error!), gap],
                Text('Información general', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                gap,
                TextFormField(
                  controller: _ruc,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(11)],
                  onChanged: _alEscribirRuc,
                  onFieldSubmitted: (_) => _consultarRuc(),
                  validator: (v) {
                    final t = (v ?? '').trim();
                    if (t.isEmpty) return 'Requerido';
                    return t.length == 11 ? null : 'El RUC tiene 11 dígitos';
                  },
                  decoration: InputDecoration(
                    labelText: 'RUC *',
                    hintText: 'Número de RUC (11 dígitos)',
                    prefixIcon: const Icon(Icons.badge_outlined),
                    suffixIcon: _consultando
                        ? const Padding(
                            padding: EdgeInsets.all(14),
                            child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                          )
                        : IconButton(
                            tooltip: 'Buscar en RENIEC / SUNAT',
                            icon: const Icon(Icons.search),
                            onPressed: _consultarRuc,
                          ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 6, top: 4),
                  child: Text(
                    'Con los 11 dígitos trae la razón social de la SUNAT.',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
                gap,
                TextFormField(
                  controller: _razonSocial,
                  validator: (v) => (v ?? '').trim().isEmpty ? 'Requerido' : null,
                  // Los mismos topes de la web, sin contador (así el campo no cambia de alto).
                  inputFormatters: [LengthLimitingTextInputFormatter(255)],
                  decoration: const InputDecoration(
                    labelText: 'Razón social *',
                    prefixIcon: Icon(Icons.business_outlined),
                  ),
                ),
                gap,
                TextFormField(
                  controller: _nombre,
                  validator: (v) => (v ?? '').trim().isEmpty ? 'Requerido' : null,
                  // Los mismos topes de la web, sin contador (así el campo no cambia de alto).
                  inputFormatters: [LengthLimitingTextInputFormatter(100)],
                  decoration: const InputDecoration(
                    labelText: 'Nombre comercial *',
                    prefixIcon: Icon(Icons.storefront_outlined),
                  ),
                ),
                gap,
                TextFormField(
                  controller: _telefono,
                  keyboardType: TextInputType.phone,
                  // Los mismos topes de la web, sin contador (así el campo no cambia de alto).
                  inputFormatters: [LengthLimitingTextInputFormatter(30)],
                  decoration: const InputDecoration(
                    labelText: 'Teléfono de contacto',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                ),
                gap,
                TextFormField(
                  controller: _web,
                  keyboardType: TextInputType.url,
                  // Los mismos topes de la web, sin contador (así el campo no cambia de alto).
                  inputFormatters: [LengthLimitingTextInputFormatter(255)],
                  decoration: const InputDecoration(
                    labelText: 'Página web / Seguimiento',
                    prefixIcon: Icon(Icons.language),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _activo,
                  onChanged: (v) => setState(() => _activo = v),
                  title: const Text('Agencia activa'),
                  subtitle: const Text('Las inactivas no se ofrecen al confirmar un despacho.'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _puntos(TipoSede tipo) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final agencia = _agencia;
    final filas = agencia?.sedes(tipo) ?? const <DespachoSucursal>[];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        DespachoAncho(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(color: scheme.surfaceContainerHigh, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      tipo == TipoSede.origen ? Icons.local_shipping_outlined : Icons.place_outlined,
                      color: const Color(0xFF0284C7),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tipo.pregunta, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                          Text(
                            tipo.detalle,
                            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (agencia == null)
                // Los puntos se agregan cuando la agencia ya está guardada.
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    children: [
                      Icon(Icons.apartment_outlined, size: 40, color: scheme.onSurfaceVariant),
                      const SizedBox(height: 12),
                      Text(
                        'Primero los datos generales',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Guarda la agencia para agregar sus ${tipo.titulo.toLowerCase()}.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        style: despachoBorde(context),
                        onPressed: () => _tabs.select(RegistroPestana.general.index),
                        icon: const Icon(Icons.arrow_back),
                        label: const Text('Ir a Datos generales'),
                      ),
                    ],
                  ),
                )
              else ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${tipo.titulo} (${filas.length})',
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    OutlinedButton.icon(
                      style: despachoBorde(context),
                      onPressed: () => _formularioPunto(tipo),
                      icon: const Icon(Icons.add),
                      label: const Text('Agregar punto'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (filas.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'Todavía no hay ${tipo.titulo.toLowerCase()}',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  )
                else
                  for (final s in filas)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppListCard(
                        title: s.nombre,
                        lines: [
                          s.ubicacionCorta,
                          s.direccion ?? '—',
                          if (s.telefono != null) 'Teléfono: ${s.telefono}',
                          if (s.horario != null) 'Horario: ${s.horario}',
                        ],
                        actions: [
                          AppActionButton(type: AppActionType.edit, onPressed: () => _formularioPunto(tipo, s)),
                          AppActionButton(type: AppActionType.delete, onPressed: () => _eliminarPunto(s)),
                        ],
                        onTap: () => _formularioPunto(tipo, s),
                      ),
                    ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Formulario de un punto de envío o de recojo en una ventana de alto fijo (no salta con el teclado ni con los
/// errores). Nombre de sede, ubicación (departamento, provincia y distrito) y dirección obligatorios; teléfono y
/// horario opcionales. Devuelve `true` si se guardó.
Future<bool?> showDespachoPuntoForm(
  BuildContext context, {
  required int agenciaId,
  required TipoSede tipo,
  DespachoSucursal? punto,
}) async {
  final repo = context.read<DespachoAgenciaRepository>();
  final formKey = GlobalKey<FormState>();
  final error = ValueNotifier<String?>(null);
  final nombre = TextEditingController(text: punto?.nombre ?? '');
  final direccion = TextEditingController(text: punto?.direccion ?? '');
  final telefono = TextEditingController(text: punto?.telefono ?? '');
  final horario = TextEditingController(text: punto?.horario ?? '');
  final department = ValueNotifier<String?>(punto?.departmentId);
  final province = ValueNotifier<String?>(punto?.provinceId);
  final district = ValueNotifier<String?>(punto?.districtId);

  Future<void> guardar() async {
    error.value = null;
    final result = await repo.guardarSucursal(
      DespachoSucursalForm(
        id: punto?.id,
        agenciaId: agenciaId,
        tipo: tipo,
        nombre: nombre.text,
        direccion: direccion.text,
        departmentId: department.value!,
        provinceId: province.value!,
        districtId: district.value!,
        telefono: telefono.text,
        horario: horario.text,
      ),
    );
    if (result.isLeft) {
      if (context.mounted) revisarSesion(context, result.left);
      error.value = result.left.message;
      // La ventana sigue abierta, con lo escrito y el motivo del servidor.
      throw Exception(result.left.message);
    }
  }

  const gap = SizedBox(height: 16);
  final ok = await showAppModal(
    context,
    title: punto == null ? tipo.nuevo : 'Editar ${punto.nombre}',
    subtitle: tipo.pregunta,
    icon: tipo == TipoSede.origen ? Icons.local_shipping_outlined : Icons.place_outlined,
    formKey: formKey,
    error: error,
    fixedHeight: true,
    primaryLabel: punto == null ? 'Agregar' : 'Guardar',
    onPrimary: guardar,
    // Los controladores se liberan cuando la ventana termina de cerrarse (sigue dibujada durante la salida).
    child: AppDisposer(
      onDispose: [
        nombre.dispose,
        direccion.dispose,
        telefono.dispose,
        horario.dispose,
        department.dispose,
        province.dispose,
        district.dispose,
        error.dispose,
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: nombre,
            maxLength: 100,
            decoration: InputDecoration(labelText: 'Nombre de sede *', hintText: tipo.ejemplo),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Requerido' : null,
          ),
          const SizedBox(height: 4),
          DespachoUbigeoPicker(department: department, province: province, district: district, required: true),
          gap,
          TextFormField(
            controller: direccion,
            maxLength: 255,
            decoration: const InputDecoration(labelText: 'Dirección *', hintText: 'Av. / Jr. / Calle y número'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Requerido' : null,
          ),
          const SizedBox(height: 4),
          TextFormField(
            controller: telefono,
            maxLength: 30,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Teléfono', hintText: 'Opcional'),
          ),
          const SizedBox(height: 4),
          TextFormField(
            controller: horario,
            maxLength: 100,
            decoration: const InputDecoration(labelText: 'Horario', hintText: 'Opcional (Lun. a Sáb. 8:00 – 18:00)'),
          ),
        ],
      ),
    ),
  );
  return ok;
}
