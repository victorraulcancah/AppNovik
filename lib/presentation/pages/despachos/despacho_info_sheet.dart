import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/errors/failures.dart';
import '../../../domain/entities/client_form_entity.dart';
import '../../../domain/entities/despacho_entity.dart';
import '../../../domain/entities/despacho_info_entity.dart';
import '../../../domain/repositories/despacho_info_repository.dart';
import '../../components/components.dart';
import '../../providers/auth_provider.dart';
import '../../providers/clients_provider.dart';
import '../../utils/success_snack.dart';
import 'despacho_agencias_view.dart';
import 'despacho_ubigeo_picker.dart';

/// Información de despacho (pedido del cliente, "hoja 2"; `modal-informacion-despacho.tsx` de la web): el ejecutivo
/// elige cómo se entrega el pedido (delivery, agencia o retiro en tienda), si se cobra y a quién se entrega. Al
/// confirmar, el pedido pasa a "Por preparar" en almacén. Los datos del receptor y la dirección salen del cliente (o
/// de su despacho habitual) y se cambian solo para este pedido.
///
/// Es un modal de alto fijo (regla del cliente): al cambiar de modalidad cambia el contenido, no el tamaño de la
/// ventana. Si almacén ya empezó a prepararlo, se ve en solo lectura. Devuelve `true` si se confirmó (la lista se
/// recarga).
///
/// Con [enIncidencia] la abre el jefe desde "Resolver incidencia" (Cambiar información de despacho): guarda los cambios
/// sin mover el pedido, que sigue en Incidencias hasta resolverla.
Future<bool> showDespachoInfo(
  BuildContext context, {
  required int saleId,
  required String documento,
  bool enIncidencia = false,
}) async {
  final estado = _DespachoInfoState(
    repo: context.read<DespachoInfoRepository>(),
    saleId: saleId,
    onSesionVencida: context.read<AuthProvider>().checkAuthStatus,
  );
  final error = ValueNotifier<String?>(null);
  unawaited(estado.cargar());
  String? mensaje;

  final confirmado = await showAppModal(
    context,
    title: 'Información de despacho',
    subtitle: documento,
    icon: Icons.local_shipping_outlined,
    primaryLabel: enIncidencia ? 'Guardar cambios' : 'Confirmar despacho',
    // Se habilita al cargar y solo si el pedido todavía se puede cambiar.
    primaryEnabled: estado.puedeConfirmar,
    error: error,
    fixedHeight: true,
    child: AppDisposer(
      onDispose: [estado.dispose, error.dispose],
      child: _DespachoInfoBody(estado: estado, error: error),
    ),
    onPrimary: () async {
      error.value = null;
      final datos = estado.validar();
      if (datos == null) {
        error.value = 'Revisa los campos marcados.';
        throw StateError('Formulario incompleto');
      }
      final result = await estado.repo.confirmar(saleId, datos);
      if (result.isLeft) {
        if (result.left is AuthenticationFailure) estado.onSesionVencida();
        // La ventana sigue abierta con lo escrito y el motivo del servidor (validación o "ya está en preparación").
        error.value = result.left.message;
        throw StateError(result.left.message);
      }
      mensaje = result.right;
    },
  );
  if (confirmado == true && context.mounted) {
    showSuccessSnack(context, mensaje ?? 'Despacho confirmado: el pedido pasó a almacén');
  }
  // Si no se pudo cargar, la ventana se cerró sola (como en la web) y aquí se dice por qué.
  final errorCarga = estado.errorCarga;
  if (confirmado != true && errorCarga != null && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(errorCarga)));
  }
  return confirmado == true;
}

// ---------------------------------------------------------------------------------------------

/// Departamentos donde se entrega por delivery (Lima y Callao); el resto va por agencia por defecto.
const _departamentosDelivery = {'15', '07'};

/// El importe con separador de miles, como el de la web cuando no se está escribiendo ("23,484.00").
String _monto(double v) => NumberFormat('#,##0.00', 'en_US').format(v);

/// Redondeado a 2 decimales (`precision={2}` de la web).
double _redondear(double v) => (v * 100).roundToDouble() / 100;

/// Importe mientras se escribe: solo números con punto y hasta 2 decimales (la coma del teclado cuenta como punto).
final _importeFormatter = TextInputFormatter.withFunction((anterior, nuevo) {
  final texto = nuevo.text.replaceAll(',', '.');
  if (!RegExp(r'^\d*\.?\d{0,2}$').hasMatch(texto)) return anterior;
  return nuevo.copyWith(text: texto);
});

/// RUC / DNI: solo se quitan los espacios de los extremos (como el `trim()` de la web).
final _documentoFormatter = TextInputFormatter.withFunction((_, nuevo) {
  final texto = nuevo.text.trim();
  if (texto == nuevo.text) return nuevo;
  final inicio = nuevo.text.length - nuevo.text.trimLeft().length;
  final cursor = (nuevo.selection.baseOffset - inicio).clamp(0, texto.length);
  return TextEditingValue(
    text: texto,
    selection: TextSelection.collapsed(offset: cursor),
  );
});

/// La hora como la muestra la web ("2:00 pm").
String _horaVista(TimeOfDay t) => DateFormat('h:mm a').format(DateTime(2000, 1, 1, t.hour, t.minute)).toLowerCase();

String _dosDigitos(int v) => v.toString().padLeft(2, '0');

String _horaApi(TimeOfDay t) => '${_dosDigitos(t.hour)}:${_dosDigitos(t.minute)}';

int _minutos(TimeOfDay t) => t.hour * 60 + t.minute;

/// "14:00 - 17:00" → las dos horas (o null si no se entiende).
(TimeOfDay, TimeOfDay)? _horario(String? texto) {
  final partes = (texto ?? '').split(' - ');
  if (partes.length != 2) return null;
  TimeOfDay? hora(String t) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(t.trim());
    if (m == null) return null;
    final h = int.parse(m.group(1)!);
    final min = int.parse(m.group(2)!);
    return h > 23 || min > 59 ? null : TimeOfDay(hour: h, minute: min);
  }

  final desde = hora(partes[0]);
  final hasta = hora(partes[1]);
  return desde == null || hasta == null ? null : (desde, hasta);
}

String _fechaHora(DateTime d) => '${DateFormat('dd/MM/yy h:mm').format(d)} ${d.hour >= 12 ? 'pm' : 'am'}';

/// La pantalla mientras carga, con lo que llegó del servidor y el borrador del formulario.
class _DespachoInfoState extends ChangeNotifier {
  final DespachoInfoRepository repo;
  final int saleId;
  final VoidCallback onSesionVencida;

  _DespachoInfoState({required this.repo, required this.saleId, required this.onSesionVencida});

  final formKey = GlobalKey<FormState>();
  final puedeConfirmar = ValueNotifier<bool>(false);

  InformacionDespacho? info;
  _Borrador? borrador;
  String? errorCarga;
  bool cargando = true;
  bool _cerrado = false;

  void _avisar() {
    if (!_cerrado) notifyListeners();
  }

  Future<void> cargar() async {
    cargando = true;
    errorCarga = null;
    _avisar();
    final result = await repo.getInformacion(saleId);
    if (_cerrado) return;
    cargando = false;
    if (result.isLeft) {
      if (result.left is AuthenticationFailure) onSesionVencida();
      errorCarga = result.left.message;
    } else {
      info = result.right;
      borrador?.dispose();
      borrador = _Borrador.desde(result.right);
    }
    puedeConfirmar.value = borrador != null && (info?.editable ?? false);
    _avisar();
  }

  /// Después de gestionar las agencias (sin salir del formulario): se piden de nuevo y se cambia solo esa lista.
  /// Devuelve el error, o `null` si salió bien.
  Future<String?> recargarAgencias() async {
    final result = await repo.getAgencias();
    if (_cerrado) return null;
    if (result.isLeft) {
      if (result.left is AuthenticationFailure) onSesionVencida();
      return result.left.message;
    }
    borrador?.reemplazarAgencias(result.right);
    return null;
  }

  /// Valida el formulario (lleva a la vista el primer campo con error) y arma lo que se manda; `null` si falta algo.
  ConfirmacionDespacho? validar() {
    final form = formKey.currentState;
    final b = borrador;
    if (form == null || b == null) return null;
    final invalidos = form.validateGranularly();
    if (invalidos.isNotEmpty) {
      final primero = invalidos.first;
      if (primero.mounted) {
        Scrollable.ensureVisible(primero.context, alignment: 0.2, duration: const Duration(milliseconds: 250));
      }
      return null;
    }
    return b.armar();
  }

  @override
  void dispose() {
    _cerrado = true;
    borrador?.dispose();
    puedeConfirmar.dispose();
    super.dispose();
  }
}

/// Lo que se está llenando. Los textos viven en sus controladores; lo demás avisa con [cambiar].
class _Borrador extends ChangeNotifier {
  _Borrador(this.agencias) {
    importeFoco.addListener(_alEnfocarImporte);
  }

  List<AgenciaDespacho> agencias;

  ModalidadDespacho modalidad = ModalidadDespacho.delivery;
  bool cobrar = true;
  int? medioId;
  DateTime? fecha;
  TimeOfDay? desde;
  TimeOfDay? hasta;
  int? agenciaId;
  int? sucursalId;
  String entregaAgencia = entregaRecojo;
  String? pagoFlete;
  int? almacenId;

  final importe = TextEditingController();
  final importeFoco = FocusNode();
  final documento = TextEditingController();
  final nombre = TextEditingController();
  final telefono = TextEditingController();
  final direccion = TextEditingController();
  final referencia = TextEditingController();
  final indicaciones = TextEditingController();
  final department = ValueNotifier<String?>(null);
  final province = ValueNotifier<String?>(null);
  final district = ValueNotifier<String?>(null);

  void cambiar(VoidCallback cambio) {
    cambio();
    notifyListeners();
  }

  bool get conDireccion =>
      modalidad == ModalidadDespacho.delivery ||
      (modalidad == ModalidadDespacho.agencia && entregaAgencia == entregaDomicilio);

  AgenciaDespacho? get agencia {
    for (final a in agencias) {
      if (a.id == agenciaId) return a;
    }
    return null;
  }

  /// Solo las agencias activas; la ya elegida se mantiene aunque después se haya desactivado.
  List<AgenciaDespacho> get agenciasOfrecidas => [
    for (final a in agencias)
      if (a.activo || a.id == agenciaId) a,
  ];

  /// Las sedes de destino de la agencia (las de origen son donde se deja el envío); la ya elegida se mantiene.
  List<SucursalAgencia> get sucursalesOfrecidas => [
    for (final s in agencia?.sucursales ?? const <SucursalAgencia>[])
      if (!s.esOrigen || s.id == sucursalId) s,
  ];

  SucursalAgencia? get sucursal {
    for (final s in sucursalesOfrecidas) {
      if (s.id == sucursalId) return s;
    }
    return null;
  }

  /// Al escribir el importe se ve sin separador de miles; al salir, con él y 2 decimales (como en la web).
  void _alEnfocarImporte() {
    if (importeFoco.hasFocus) {
      importe.text = importe.text.replaceAll(',', '');
    } else if (_importe case final n?) {
      importe.text = _monto(_redondear(n));
    }
  }

  void cambiarModalidad(ModalidadDespacho m) {
    // Pedido del cliente: en agencia no se suele cobrar, por eso viene en "No cobrar" (se puede cambiar).
    cambiar(() {
      modalidad = m;
      cobrar = m != ModalidadDespacho.agencia;
    });
  }

  void reemplazarAgencias(List<AgenciaDespacho> nuevas) {
    cambiar(() {
      agencias = nuevas;
      // Si la elegida se eliminó (o su sucursal), se vuelve a elegir.
      if (agencia == null) agenciaId = null;
      if (agencia?.sucursales.any((s) => s.id == sucursalId) != true) sucursalId = null;
    });
  }

  /// Valores iniciales (como `iniciales` de la web): lo ya guardado; si es la primera vez, el despacho habitual del
  /// cliente; y si no tiene, los datos del cliente y la venta.
  factory _Borrador.desde(InformacionDespacho info) {
    final b = _Borrador(info.agencias);
    final d = info.despacho;
    final c = info.cliente;
    final p = info.habitual.preferencia;
    final total = info.venta.total;

    if (d != null) {
      b.modalidad = d.modalidad ?? ModalidadDespacho.delivery;
      b.cobrar = d.cobrar;
      b.importe.text = _monto(d.importeCobrar ?? total);
      b.medioId = d.paymentMethodId;
      b.documento.text = d.receptorDocumento ?? '';
      b.nombre.text = d.receptorNombre ?? '';
      b.telefono.text = d.receptorTelefono ?? '';
      b.department.value = d.departmentId ?? c?.departmentId;
      b.province.value = d.provinceId ?? c?.provinceId;
      b.district.value = d.districtId ?? c?.districtId;
      b.direccion.text = d.direccion ?? c?.direccion ?? '';
      b.referencia.text = d.referencia ?? c?.referencia ?? '';
      b.fecha = d.fechaEntrega;
      final h = _horario(d.horarioEntrega);
      b.desde = h?.$1;
      b.hasta = h?.$2;
      b.agenciaId = d.agenciaId;
      b.sucursalId = d.agenciaSucursalId;
      b.entregaAgencia = d.entregaAgencia ?? entregaRecojo;
      b.pagoFlete = d.pagoFlete;
      b.almacenId = d.warehouseId ?? info.venta.warehouseId;
      b.indicaciones.text = d.indicaciones ?? '';
    } else if (p?.modalidad != null) {
      // Despacho habitual del cliente (pedido del cliente): lo último que se usó o lo de su pestaña "Despachos".
      final conLugar = p!.direccion != null;
      b.modalidad = p.modalidad!;
      b.cobrar = p.modalidad != ModalidadDespacho.agencia;
      b.importe.text = _monto(total);
      b.documento.text = p.receptorDocumento ?? (p.receptorNombre != null ? '' : c?.documento ?? '');
      b.nombre.text = p.receptorNombre ?? c?.nombre ?? '';
      b.telefono.text = p.receptorTelefono ?? (p.receptorNombre != null ? '' : c?.telefono ?? '');
      // La dirección de entrega habitual (solo para despachar); si no hay, la del cliente.
      b.department.value = conLugar ? p.departmentId : c?.departmentId;
      b.province.value = conLugar ? p.provinceId : c?.provinceId;
      b.district.value = conLugar ? p.districtId : c?.districtId;
      b.direccion.text = (conLugar ? p.direccion : c?.direccion) ?? '';
      b.referencia.text = (conLugar ? p.referencia : c?.referencia) ?? '';
      b.agenciaId = p.agenciaId;
      b.sucursalId = p.agenciaSucursalId;
      b.entregaAgencia = p.entregaAgencia ?? entregaRecojo;
      b.pagoFlete = p.pagoFlete ?? fleteDestino;
      b.almacenId = p.warehouseId ?? info.venta.warehouseId;
      b.indicaciones.text = p.indicaciones ?? '';
    } else {
      // El delivery es para Lima (y Callao); si el cliente es de provincia, por defecto va por agencia.
      final dep = c?.departmentId;
      b.modalidad = dep != null && !_departamentosDelivery.contains(dep)
          ? ModalidadDespacho.agencia
          : ModalidadDespacho.delivery;
      b.cobrar = b.modalidad != ModalidadDespacho.agencia;
      b.importe.text = _monto(total);
      b.documento.text = c?.documento ?? '';
      b.nombre.text = c?.nombre ?? '';
      b.telefono.text = c?.telefono ?? '';
      b.department.value = c?.departmentId;
      b.province.value = c?.provinceId;
      b.district.value = c?.districtId;
      b.direccion.text = c?.direccion ?? '';
      b.referencia.text = c?.referencia ?? '';
      // En agencia, por defecto "Recojo en agencia" y el flete pagado en destino.
      b.entregaAgencia = entregaRecojo;
      b.pagoFlete = fleteDestino;
      b.almacenId = info.venta.warehouseId;
    }

    // Solo lo que existe en los catálogos (un medio que ya no está asignado no queda elegido sin opción).
    if (!info.mediosCobro.any((m) => m.id == b.medioId)) b.medioId = null;
    if (!info.almacenes.any((a) => a.id == b.almacenId)) b.almacenId = null;
    if (b.agencia == null) b.agenciaId = null;
    if (b.agencia?.sucursales.any((s) => s.id == b.sucursalId) != true) b.sucursalId = null;
    return b;
  }

  double? get _importe => double.tryParse(importe.text.replaceAll(',', '').trim());

  /// Lo que se manda: solo los datos de la modalidad elegida (el resto en null, como lo guarda el servidor).
  ConfirmacionDespacho armar() {
    String? texto(TextEditingController c) {
      final t = c.text.trim();
      return t.isEmpty ? null : t;
    }

    final m = modalidad;
    final esAgencia = m == ModalidadDespacho.agencia;
    final dir = conDireccion;
    final monto = _importe;
    return ConfirmacionDespacho(
      modalidad: m,
      cobrar: cobrar,
      importeCobrar: cobrar && monto != null ? _redondear(monto) : null,
      paymentMethodId: cobrar ? medioId : null,
      receptorDocumento: texto(documento),
      receptorNombre: nombre.text.trim(),
      receptorTelefono: telefono.text.trim(),
      departmentId: dir ? department.value : null,
      provinceId: dir ? province.value : null,
      districtId: dir ? district.value : null,
      direccion: dir ? texto(direccion) : null,
      referencia: dir ? texto(referencia) : null,
      fechaEntrega: esAgencia ? null : fecha,
      horarioEntrega: m == ModalidadDespacho.delivery && desde != null && hasta != null
          ? '${_horaApi(desde!)} - ${_horaApi(hasta!)}'
          : null,
      agenciaId: esAgencia ? agenciaId : null,
      agenciaSucursalId: esAgencia ? sucursalId : null,
      entregaAgencia: esAgencia ? entregaAgencia : null,
      pagoFlete: esAgencia ? pagoFlete : null,
      warehouseId: m == ModalidadDespacho.tienda ? almacenId : null,
      indicaciones: texto(indicaciones),
    );
  }

  @override
  void dispose() {
    for (final c in [importe, documento, nombre, telefono, direccion, referencia, indicaciones]) {
      c.dispose();
    }
    importeFoco.dispose();
    department.dispose();
    province.dispose();
    district.dispose();
    super.dispose();
  }
}

// ---------------------------------------------------------------------------------------------

const _gap = SizedBox(height: 16);

class _DespachoInfoBody extends StatefulWidget {
  final _DespachoInfoState estado;
  final ValueNotifier<String?> error;

  const _DespachoInfoBody({required this.estado, required this.error});

  @override
  State<_DespachoInfoBody> createState() => _DespachoInfoBodyState();
}

class _DespachoInfoBodyState extends State<_DespachoInfoBody> {
  /// El RUC / DNI busca solo cuando se deja de escribir con el número completo (así un RUC no se busca como DNI a la
  /// mitad); también con la lupa o con Enter.
  Timer? _espera;
  int _consulta = 0;
  final _buscando = ValueNotifier<bool>(false);
  final _aviso = ValueNotifier<String?>(null);
  bool _cerrando = false;

  static final _documentoCompleto = RegExp(r'^(\d{8}|\d{11})$');

  _DespachoInfoState get _e => widget.estado;

  @override
  void dispose() {
    _espera?.cancel();
    _buscando.dispose();
    _aviso.dispose();
    super.dispose();
  }

  void _alEscribirDocumento(String _) {
    _consulta++;
    _buscando.value = false;
    _aviso.value = null;
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 700), () => _buscarDocumento(avisar: false));
  }

  /// Primero mira los que ya recibieron despachos del cliente y, si no está, consulta RENIEC / SUNAT como en el
  /// formulario del cliente. Si no se encuentra (un extranjero, por ejemplo), el nombre se escribe a mano.
  Future<void> _buscarDocumento({required bool avisar}) async {
    _espera?.cancel();
    final b = _e.borrador;
    final info = _e.info;
    if (b == null || info == null || !mounted) return;
    final numero = b.documento.text.trim();
    if (!_documentoCompleto.hasMatch(numero)) {
      if (avisar) _aviso.value = 'Escribe un DNI de 8 dígitos o un RUC de 11 para buscar';
      return;
    }
    for (final r in info.habitual.receptores) {
      if (r.documento == numero) {
        b.nombre.text = r.nombre;
        if (r.telefono != null) b.telefono.text = r.telefono!;
        _aviso.value = null;
        return;
      }
    }

    final consulta = ++_consulta;
    final clients = context.read<ClientsProvider>();
    _buscando.value = true;
    final result = await clients.lookup(tipo: numero.length == 11 ? 'e' : 'p', number: numero);
    if (!mounted || consulta != _consulta) return;
    _buscando.value = false;
    final nombre = result.isRight ? _nombreConsultado(result.right) : '';
    if (nombre.isEmpty) {
      _aviso.value = 'No se encontró el documento: escribe el nombre a mano';
      return;
    }
    b.nombre.text = nombre;
    _aviso.value = null;
  }

  static String _nombreConsultado(DocumentLookupEntity d) {
    final razon = d.razonSocial?.trim() ?? '';
    if (razon.isNotEmpty) return razon;
    return [d.name, d.lastName].map((t) => t?.trim() ?? '').where((t) => t.isNotEmpty).join(' ');
  }

  /// Los que ya recibieron despachos del cliente: al elegir uno se llenan su nombre, su DNI y su teléfono. Si es otra
  /// persona, se escribe y queda guardada al confirmar.
  Future<void> _elegirReceptor(List<ReceptorCliente> receptores) async {
    final b = _e.borrador;
    if (b == null) return;
    final elegido = await showAppSelectOne(
      context,
      title: 'Receptores del cliente',
      subtitle: 'Quienes ya recibieron sus despachos',
      icon: Icons.people_outline,
      options: [
        for (final r in receptores)
          (
            id: r.id,
            name: [
              r.nombre,
              [r.documento, r.telefono].whereType<String>().join(' · ').ifEmpty('Sin DNI ni teléfono'),
            ].join('  ·  '),
          ),
      ],
    );
    final id = elegido?.id;
    if (id == null || !mounted) return;
    final r = receptores.firstWhere((x) => x.id == id);
    _consulta++;
    _espera?.cancel();
    _buscando.value = false;
    b.nombre.text = r.nombre;
    b.documento.text = r.documento ?? '';
    b.telefono.text = r.telefono ?? '';
    _aviso.value = null;
  }

  Future<void> _gestionarAgencias() async {
    await showDespachoAgencias(context);
    if (!mounted) return;
    final mensaje = await _e.recargarAgencias();
    if (mensaje != null && mounted) widget.error.value = mensaje;
  }

  Future<void> _elegirFecha(_Borrador b) async {
    final ahora = DateTime.now();
    final hoy = DateTime(ahora.year, ahora.month, ahora.day);
    // Sin límites artificiales, como el DatePicker de la web.
    final primera = DateTime(2000);
    final ultima = DateTime(hoy.year + 10, hoy.month, hoy.day);
    final actual = b.fecha;
    final picked = await showDatePicker(
      context: context,
      initialDate: actual == null || actual.isBefore(primera) || actual.isAfter(ultima) ? hoy : actual,
      firstDate: primera,
      lastDate: ultima,
      helpText: b.modalidad == ModalidadDespacho.tienda ? 'Fecha de retiro' : 'Fecha de entrega',
    );
    if (picked != null) b.cambiar(() => b.fecha = picked);
  }

  /// El horario es un rango ("Desde" y "Hasta"), como el de la web.
  Future<void> _elegirHorario(_Borrador b) async {
    final desde = await showTimePicker(
      context: context,
      initialTime: b.desde ?? const TimeOfDay(hour: 9, minute: 0),
      helpText: 'Entregar desde',
    );
    if (desde == null || !mounted) return;
    final hasta = await showTimePicker(
      context: context,
      initialTime: b.hasta ?? TimeOfDay(hour: (desde.hour + 3).clamp(0, 23), minute: desde.minute),
      helpText: 'Entregar hasta',
    );
    if (hasta == null || !mounted) return;
    // Como el RangePicker de la web: si "Hasta" queda antes que "Desde", se ordenan (iguales se aceptan).
    final alReves = _minutos(hasta) < _minutos(desde);
    b.cambiar(() {
      b.desde = alReves ? hasta : desde;
      b.hasta = alReves ? desde : hasta;
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _e,
      builder: (context, _) {
        final info = _e.info;
        final b = _e.borrador;
        if (_e.cargando || info == null || b == null) {
          // Si no se pudo cargar, la ventana se cierra (el `onError: onClose` de la web) y quien la abrió avisa.
          if (!_e.cargando && !_cerrando) {
            _cerrando = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop();
            });
          }
          return const AppSkeletonForm(fields: 7);
        }
        return Form(
          key: _e.formKey,
          child: ListenableBuilder(listenable: b, builder: (context, _) => _formulario(context, info, b)),
        );
      },
    );
  }

  Widget _formulario(BuildContext context, InformacionDespacho info, _Borrador b) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final editable = info.editable;
    final simbolo = info.venta.simbolo;
    const requerido = _requerido;
    final receptores = info.habitual.receptores;
    final pequeno = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final almacen = info.almacenes.where((a) => a.id == b.almacenId).firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // La nota de venta y su estado, como bajo el título de la web.
        Row(
          children: [
            Expanded(
              child: Text(
                info.venta.documento,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 12),
            _EstadoChip(estado: info.estado),
          ],
        ),
        // Almacén lo devolvió para corrección (pedido del cliente): qué hay que corregir antes de volver a confirmar.
        if (info.devolucion case final d?) ...[
          const SizedBox(height: 12),
          _Aviso(
            color: const Color(0xFFD97706),
            icono: Icons.assignment_return_outlined,
            titulo: 'Devuelto por almacén para corrección',
            texto: d.comentario,
            pie: [d.por, if (d.fecha != null) _fechaHora(d.fecha!)].whereType<String>().join(' · '),
          ),
        ],

        const _Titulo('Modalidad de entrega'),
        _Opciones<ModalidadDespacho>(
          valor: b.modalidad,
          onChanged: editable ? b.cambiarModalidad : null,
          opciones: [for (final m in ModalidadDespacho.values) _Opcion(m, m.titulo, m.icono)],
        ),
        _gap,
        const _Etiqueta('Condición de cobro'),
        SegmentedButton<bool>(
          showSelectedIcon: false,
          selected: {b.cobrar},
          onSelectionChanged: editable ? (s) => b.cambiar(() => b.cobrar = s.first) : null,
          segments: const [
            ButtonSegment(value: true, icon: Icon(Icons.payments_outlined), label: Text('Cobrar')),
            ButtonSegment(value: false, icon: Icon(Icons.money_off_outlined), label: Text('No cobrar')),
          ],
        ),
        _gap,
        // Importe y medio quedan a la vista aunque no se cobre (deshabilitados): así el formulario no salta.
        TextFormField(
          controller: b.importe,
          focusNode: b.importeFoco,
          enabled: editable && b.cobrar,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [_importeFormatter],
          decoration: InputDecoration(
            labelText: 'Importe por cobrar',
            prefixIcon: const Icon(Icons.request_quote_outlined),
            prefixText: '$simbolo ',
          ),
          validator: (v) =>
              b.cobrar && double.tryParse((v ?? '').replaceAll(',', '').trim()) == null ? 'Requerido' : null,
        ),
        _gap,
        AppDropdownField<int>(
          key: ValueKey('medio-${b.medioId}-${b.cobrar}'),
          label: 'Medio de cobro',
          value: b.cobrar ? b.medioId : null,
          items: [
            for (final m in info.mediosCobro)
              DropdownMenuItem(
                value: m.id,
                child: Text(m.nombre, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: editable && b.cobrar && info.mediosCobro.isNotEmpty ? (v) => b.cambiar(() => b.medioId = v) : null,
          validator: (v) => b.cobrar && v == null ? 'Requerido' : null,
        ),
        if (info.mediosCobro.isEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 6, top: 4),
            child: Text('No hay medios de cobro activos (se activan en Métodos de pago)', style: pequeno),
          ),

        const _Titulo('Datos del receptor'),
        // El pedido puede ir a nombre de otra persona (pedido del cliente): al cambiar el DNI o RUC se busca y cambia
        // el nombre. Queda en la lista de receptores del cliente al confirmar; no cambia los datos del cliente.
        ListenableBuilder(
          listenable: Listenable.merge([_buscando, _aviso]),
          builder: (context, _) => TextFormField(
            controller: b.documento,
            enabled: editable,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.search,
            inputFormatters: [_documentoFormatter, LengthLimitingTextInputFormatter(20)],
            onChanged: _alEscribirDocumento,
            onFieldSubmitted: (_) => _buscarDocumento(avisar: true),
            decoration: InputDecoration(
              labelText: 'RUC / DNI',
              prefixIcon: const Icon(Icons.badge_outlined),
              // La línea queda reservada aunque no haya aviso: al aparecer uno, nada se mueve.
              helperText: _aviso.value ?? '',
              helperMaxLines: 1,
              suffixIcon: !editable
                  ? null
                  : _buscando.value
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : IconButton(
                      tooltip: 'Buscar en RENIEC / SUNAT',
                      icon: const Icon(Icons.search),
                      onPressed: () => _buscarDocumento(avisar: true),
                    ),
            ),
          ),
        ),
        _gap,
        TextFormField(
          controller: b.nombre,
          enabled: editable,
          inputFormatters: [LengthLimitingTextInputFormatter(255)],
          decoration: InputDecoration(
            labelText: 'Razón social / Nombre completo',
            prefixIcon: const Icon(Icons.person_outline),
            suffixIcon: editable && receptores.isNotEmpty
                ? IconButton(
                    tooltip: 'Elegir de los receptores del cliente',
                    icon: const Icon(Icons.people_outline),
                    onPressed: () => _elegirReceptor(receptores),
                  )
                : null,
          ),
          validator: requerido,
        ),
        _gap,
        TextFormField(
          controller: b.telefono,
          enabled: editable,
          keyboardType: TextInputType.phone,
          inputFormatters: [LengthLimitingTextInputFormatter(30)],
          decoration: const InputDecoration(labelText: 'Teléfono', prefixIcon: Icon(Icons.phone_outlined)),
          validator: requerido,
        ),

        if (b.modalidad == ModalidadDespacho.agencia) ...[
          _Titulo(
            'Datos de envío a agencia',
            trailing: editable
                ? TextButton.icon(
                    onPressed: _gestionarAgencias,
                    icon: const Icon(Icons.settings_outlined, size: 18),
                    label: const Text('Gestionar'),
                  )
                : null,
          ),
          AppDropdownField<int>(
            key: ValueKey('agencia-${b.agenciaId}-${b.agencias.length}-${identityHashCode(b.agencias)}'),
            label: 'Agencia de transporte',
            value: b.agenciaId,
            items: [
              for (final a in b.agenciasOfrecidas)
                DropdownMenuItem(
                  value: a.id,
                  child: Text(a.nombre, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: editable && b.agenciasOfrecidas.isNotEmpty
                ? (v) => b.cambiar(() {
                    if (v != b.agenciaId) b.sucursalId = null;
                    b.agenciaId = v;
                  })
                : null,
            validator: (v) => v == null ? 'Requerido' : null,
          ),
          if (b.agenciasOfrecidas.isEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 6, top: 4),
              child: Text('Todavía no hay agencias: agrégalas en Gestionar', style: pequeno),
            ),
          _gap,
          AppDropdownField<int>(
            key: ValueKey('sucursal-${b.agenciaId}-${b.sucursalId}-${identityHashCode(b.agencias)}'),
            label: 'Sucursal de destino',
            value: b.sucursal?.id,
            items: [
              for (final s in b.sucursalesOfrecidas)
                DropdownMenuItem(
                  value: s.id,
                  child: Text(s.nombre, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: editable && b.sucursalesOfrecidas.isNotEmpty ? (v) => b.cambiar(() => b.sucursalId = v) : null,
            validator: (v) => v == null ? 'Requerido' : null,
          ),
          // Una línea siempre reservada para la dirección de la sede: al elegirla, nada se mueve.
          Padding(
            padding: const EdgeInsets.only(left: 6, top: 4),
            child: Text(
              b.sucursal?.direccionCompleta ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: pequeno,
            ),
          ),
          const SizedBox(height: 12),
          const _Etiqueta('Tipo de entrega en destino'),
          _Opciones<String>(
            valor: b.entregaAgencia,
            onChanged: editable ? (v) => b.cambiar(() => b.entregaAgencia = v) : null,
            opciones: const [
              _Opcion(
                entregaRecojo,
                'Recojo en agencia',
                Icons.storefront_outlined,
                sub: 'El cliente retira en la sucursal',
              ),
              _Opcion(
                entregaDomicilio,
                'Entrega a domicilio',
                Icons.home_outlined,
                sub: 'La agencia lo lleva a la dirección',
              ),
            ],
          ),
          _gap,
          const _Etiqueta('Pago del flete'),
          FormField<String>(
            validator: (_) => b.pagoFlete == null ? 'Requerido' : null,
            builder: (field) => _Opciones<String>(
              valor: b.pagoFlete,
              errorText: field.errorText,
              onChanged: editable
                  ? (v) {
                      b.cambiar(() => b.pagoFlete = v);
                      if (field.hasError) field.validate();
                    }
                  : null,
              opciones: const [
                _Opcion(fleteOrigen, 'Pagado en origen', Icons.upload_outlined),
                _Opcion(fleteDestino, 'Pago en destino', Icons.place_outlined),
              ],
            ),
          ),
        ],

        if (b.conDireccion) ...[
          _Titulo(b.modalidad == ModalidadDespacho.delivery ? 'Datos de entrega' : 'Dirección de entrega'),
          DespachoUbigeoPicker(
            department: b.department,
            province: b.province,
            district: b.district,
            required: true,
            enabled: editable,
          ),
          _gap,
          TextFormField(
            controller: b.direccion,
            enabled: editable,
            inputFormatters: [LengthLimitingTextInputFormatter(255)],
            decoration: const InputDecoration(
              labelText: 'Dirección de entrega',
              prefixIcon: Icon(Icons.location_on_outlined),
            ),
            validator: requerido,
          ),
          _gap,
          TextFormField(
            controller: b.referencia,
            enabled: editable,
            inputFormatters: [LengthLimitingTextInputFormatter(255)],
            decoration: const InputDecoration(labelText: 'Referencia', prefixIcon: Icon(Icons.map_outlined)),
          ),
          // Fecha y horario opcionales (pedido del cliente).
          if (b.modalidad == ModalidadDespacho.delivery) ...[
            _gap,
            _campoFecha(b, editable, 'Fecha de entrega (opcional)'),
            _gap,
            AppPickerField(
              label: 'Horario de entrega (opcional)',
              icon: Icons.schedule,
              value: b.desde != null && b.hasta != null
                  ? '${_horaVista(b.desde!)} - ${_horaVista(b.hasta!)}'
                  : 'Sin horario',
              onTap: editable ? () => _elegirHorario(b) : null,
              onClear: editable && b.desde != null
                  ? () => b.cambiar(() {
                      b.desde = null;
                      b.hasta = null;
                    })
                  : null,
            ),
          ],
        ],

        if (b.modalidad == ModalidadDespacho.tienda) ...[
          const _Titulo('Datos de retiro'),
          AppDropdownField<int>(
            key: ValueKey('almacen-${b.almacenId}'),
            label: 'Lugar de retiro',
            value: b.almacenId,
            items: [
              for (final a in info.almacenes)
                DropdownMenuItem(
                  value: a.id,
                  child: Text(a.nombre, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: editable ? (v) => b.cambiar(() => b.almacenId = v) : null,
            validator: (v) => v == null ? 'Requerido' : null,
          ),
          Padding(
            padding: const EdgeInsets.only(left: 6, top: 4),
            child: Text(almacen?.direccion ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: pequeno),
          ),
          const SizedBox(height: 12),
          _campoFecha(b, editable, 'Fecha de retiro'),
        ],

        const _Titulo('Indicaciones de despacho'),
        TextFormField(
          controller: b.indicaciones,
          enabled: editable,
          minLines: 3,
          maxLines: 3,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Ej. Coordinar antes de la entrega.'),
        ),
        const SizedBox(height: 8),
        Text(
          info.enIncidencia
              ? 'El pedido sigue en Incidencias hasta resolverla.'
              : editable
              ? 'Al confirmar, el pedido será enviado a almacén.'
              : 'El pedido ya está en preparación: solo lectura.',
          style: pequeno,
        ),
      ],
    );
  }

  Widget _campoFecha(_Borrador b, bool editable, String label) => AppPickerField(
    label: label,
    icon: Icons.event_outlined,
    value: b.fecha == null ? 'Sin fecha' : DateFormat('dd/MM/yyyy').format(b.fecha!),
    onTap: editable ? () => _elegirFecha(b) : null,
    onClear: editable && b.fecha != null ? () => b.cambiar(() => b.fecha = null) : null,
  );

  static String? _requerido(String? v) => (v ?? '').trim().isEmpty ? 'Requerido' : null;
}

extension on String {
  String ifEmpty(String otro) => isEmpty ? otro : this;
}

// ---------------------------------------------------------------------------------------------

/// Título de sección (con una acción opcional a la derecha, como "Gestionar" de las agencias).
class _Titulo extends StatelessWidget {
  final String texto;
  final Widget? trailing;

  const _Titulo(this.texto, {this.trailing});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(texto, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Un título pequeño sobre un campo.
class _Etiqueta extends StatelessWidget {
  final String texto;

  const _Etiqueta(this.texto);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        texto,
        style: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Estado del pedido con su color (el de la web); en oscuro el texto se aclara para que se lea.
class _EstadoChip extends StatelessWidget {
  final EstadoDespacho estado;

  const _EstadoChip({required this.estado});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final texto = HSLColor.fromColor(estado.color).withLightness(dark ? 0.72 : 0.3).toColor();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: estado.color.withValues(alpha: dark ? 0.24 : 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(estado.icono, size: 16, color: texto),
          const SizedBox(width: 6),
          Text(
            estado.etiqueta,
            style: theme.textTheme.labelMedium?.copyWith(color: texto, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Aviso en una caja de color suave (devuelto para corrección).
class _Aviso extends StatelessWidget {
  final Color color;
  final IconData icono;
  final String titulo;
  final String texto;
  final String? pie;

  const _Aviso({required this.color, required this.icono, required this.titulo, required this.texto, this.pie});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final fuerte = HSLColor.fromColor(color).withLightness(dark ? 0.72 : 0.3).toColor();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, size: 20, color: fuerte),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: theme.textTheme.titleSmall?.copyWith(color: fuerte, fontWeight: FontWeight.w700),
                ),
                if (texto.isNotEmpty) ...[const SizedBox(height: 4), Text(texto, style: theme.textTheme.bodyMedium)],
                if (pie != null && pie!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(pie!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Opcion<T> {
  final T valor;
  final String titulo;
  final IconData icono;
  final String? sub;

  const _Opcion(this.valor, this.titulo, this.icono, {this.sub});
}

/// Opciones en botones del mismo ancho y el mismo alto: la elegida con borde y fondo del color principal.
class _Opciones<T> extends StatelessWidget {
  final List<_Opcion<T>> opciones;
  final T? valor;
  final ValueChanged<T>? onChanged;
  final String? errorText;

  const _Opciones({required this.opciones, required this.valor, required this.onChanged, this.errorText});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final habilitado = onChanged != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final o in opciones) ...[
                if (o != opciones.first) const SizedBox(width: 8),
                Expanded(child: _boton(context, o, o.valor == valor, habilitado, scheme, theme)),
              ],
            ],
          ),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 6),
            child: Text(errorText!, style: theme.textTheme.bodySmall?.copyWith(color: scheme.error)),
          ),
      ],
    );
  }

  Widget _boton(BuildContext context, _Opcion<T> o, bool activa, bool habilitado, ColorScheme scheme, ThemeData theme) {
    final color = activa ? scheme.primary : scheme.onSurfaceVariant;
    return Semantics(
      button: true,
      selected: activa,
      enabled: habilitado,
      child: Opacity(
        opacity: habilitado || activa ? 1 : 0.55,
        child: Material(
          color: activa ? scheme.primaryContainer : scheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: activa ? scheme.primary : (errorText != null ? scheme.error : scheme.outlineVariant),
              width: activa ? 1.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: habilitado ? () => onChanged!(o.valor) : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(o.icono, size: 22, color: color),
                    const SizedBox(height: 4),
                    Text(
                      o.titulo,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: activa ? FontWeight.w700 : FontWeight.w500,
                        color: activa ? scheme.onPrimaryContainer : scheme.onSurface,
                      ),
                    ),
                    if (o.sub != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        o.sub!,
                        textAlign: TextAlign.center,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
