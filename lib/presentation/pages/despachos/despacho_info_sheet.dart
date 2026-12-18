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
import 'despacho_tema.dart';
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
    tone: AppModalTone.claro,
    theme: despachoTema,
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

/// Tipos de documento de quien recibe (pedido del cliente, 15/12), como en la web: qué se puede escribir y cómo debe
/// ser el número. Con DNI o RUC se busca el nombre; el carné de extranjería y el pasaporte se escriben.
typedef _ReglaDocumento = ({String corto, String nombre, String Function(String) limpiar, RegExp valido, String mensaje});

String _soloDigitos(String v, int max) {
  final d = v.replaceAll(RegExp(r'\D'), '');
  return d.length > max ? d.substring(0, max) : d;
}

String _alfanumerico(String v) {
  final t = v.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
  return t.length > 12 ? t.substring(0, 12) : t;
}

final Map<String, _ReglaDocumento> _reglasDocumento = {
  'dni': (corto: 'DNI', nombre: 'DNI', limpiar: (v) => _soloDigitos(v, 8), valido: RegExp(r'^\d{8}$'), mensaje: 'El DNI debe tener 8 dígitos'),
  'ruc': (corto: 'RUC', nombre: 'RUC', limpiar: (v) => _soloDigitos(v, 11), valido: RegExp(r'^(10|15|17|20)\d{9}$'), mensaje: 'El RUC debe tener 11 dígitos y empezar con 10, 15, 17 o 20'),
  'ce': (corto: 'C. E.', nombre: 'Carné de extranjería', limpiar: _alfanumerico, valido: RegExp(r'^[A-Z0-9]{6,12}$'), mensaje: 'De 6 a 12 caracteres'),
  'pasaporte': (corto: 'Pasaporte', nombre: 'Pasaporte', limpiar: _alfanumerico, valido: RegExp(r'^[A-Z0-9]{6,12}$'), mensaje: 'De 6 a 12 caracteres'),
};

/// Por el número: 8 dígitos, DNI; 11, RUC; otro, carné de extranjería. Sin número, DNI.
String _tipoPorNumero(String? numero) {
  final n = (numero ?? '').trim();
  if (n.isEmpty || RegExp(r'^\d{8}$').hasMatch(n)) return 'dni';
  return RegExp(r'^\d{11}$').hasMatch(n) ? 'ruc' : 'ce';
}

/// El tipo de quien recibe: si es el cliente, con el que se registró; si no, por el número.
String _tipoReceptor(String? documento, ClienteDespacho? c) {
  final t = c?.tipoDocumento;
  if (t != null && _reglasDocumento.containsKey(t) && documento != null && documento == c?.documento) return t;
  return _tipoPorNumero(documento);
}

String _tipoValido(String? tipo, String? documento) =>
    tipo != null && _reglasDocumento.containsKey(tipo) ? tipo : _tipoPorNumero(documento);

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
  /// Pedido del cliente: viene en "No cobrar" en las tres modalidades; quien deba cobrar lo cambia.
  bool cobrar = false;
  int? medioId;
  DateTime? fecha;
  TimeOfDay? desde;
  TimeOfDay? hasta;
  int? agenciaId;
  int? sucursalId;
  String entregaAgencia = entregaRecojo;
  String? pagoFlete;
  int? almacenId;

  /// dni, ruc, ce o pasaporte de quien recibe.
  String tipoDocumento = 'dni';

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

  void cambiarModalidad(ModalidadDespacho m) => cambiar(() => modalidad = m);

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
      b.tipoDocumento = d.receptorTipoDocumento != null
          ? _tipoValido(d.receptorTipoDocumento, d.receptorDocumento)
          : _tipoReceptor(d.receptorDocumento, c);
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
      b.importe.text = _monto(total);
      b.documento.text = p.receptorDocumento ?? (p.receptorNombre != null ? '' : c?.documento ?? '');
      b.tipoDocumento = p.receptorNombre != null && p.receptorDocumento != null && p.receptorTipoDocumento != null
          ? _tipoValido(p.receptorTipoDocumento, p.receptorDocumento)
          : _tipoReceptor(b.documento.text, c);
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
      b.almacenId = info.venta.warehouseId ?? p.warehouseId;
      // Las indicaciones no vienen del cliente: son de cada pedido (pedido del cliente, 15/12).
    } else {
      // El delivery es para Lima (y Callao); si el cliente es de provincia, por defecto va por agencia.
      final dep = c?.departmentId;
      b.modalidad = dep != null && !_departamentosDelivery.contains(dep)
          ? ModalidadDespacho.agencia
          : ModalidadDespacho.delivery;
      b.importe.text = _monto(total);
      b.documento.text = c?.documento ?? '';
      b.tipoDocumento = _tipoReceptor(c?.documento, c);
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
    final cobra = cobrar && !esAgencia;
    return ConfirmacionDespacho(
      modalidad: m,
      cobrar: cobra,
      importeCobrar: cobra && monto != null ? _redondear(monto) : null,
      paymentMethodId: cobra ? medioId : null,
      receptorDocumento: texto(documento),
      receptorTipoDocumento: tipoDocumento,
      receptorNombre: nombre.text.trim(),
      receptorTelefono: telefono.text.trim(),
      departmentId: dir ? department.value : null,
      provinceId: dir ? province.value : null,
      districtId: dir ? district.value : null,
      direccion: dir ? texto(direccion) : null,
      referencia: dir ? texto(referencia) : null,
      // En retiro en tienda es la fecha de retiro, como en la web (pedido del cliente).
      fechaEntrega: esAgencia ? null : fecha,
      horarioEntrega: m == ModalidadDespacho.delivery && desde != null && hasta != null
          ? '${_horaApi(desde!)} - ${_horaApi(hasta!)}'
          : null,
      agenciaId: esAgencia ? agenciaId : null,
      agenciaSucursalId: esAgencia && entregaAgencia != entregaDomicilio ? sucursalId : null,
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

/// Entre un campo y el siguiente.
const _entre = SizedBox(height: 8);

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
    // El carné de extranjería y el pasaporte no se buscan: el nombre se escribe.
    if (b.tipoDocumento != 'dni' && b.tipoDocumento != 'ruc') return;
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
    b.cambiar(() => b.tipoDocumento = _tipoValido(r.tipoDocumento, r.documento));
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (info.enIncidencia || !editable)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              info.enIncidencia
                  ? 'El pedido sigue en Incidencias hasta resolverla.'
                  : 'El pedido ya está en preparación: solo lectura.',
              style: pequeno,
            ),
          ),
        // Almacén lo devolvió para corrección (pedido del cliente): qué hay que corregir antes de volver a confirmar.
        if (info.devolucion case final d?) ...[
          _Aviso(
            color: const Color(0xFFD97706),
            icono: Icons.assignment_return_outlined,
            titulo: 'Devuelto por almacén para corrección',
            texto: d.comentario,
            pie: [d.por, if (d.fecha != null) _fechaHora(d.fecha!)].whereType<String>().join(' · '),
          ),
          _gap,
        ],

        const _Titulo('Modalidad de entrega', primero: true),
        // Tres tarjetas sueltas, sin marco que las junte (ejemplo del PDF del cliente).
        _Opciones<ModalidadDespacho>(
          valor: b.modalidad,
          onChanged: editable ? b.cambiarModalidad : null,
          enUnaLinea: true,
          opciones: [
            for (final m in ModalidadDespacho.values)
              _Opcion(m, switch (m) {
                ModalidadDespacho.delivery => 'Delivery',
                ModalidadDespacho.agencia => 'Envío a agencia',
                ModalidadDespacho.tienda => 'Retiro en tienda',
              }, m.icono),
          ],
        ),

        // El envío por agencia no se cobra (video del cliente del 10/12).
        if (b.modalidad != ModalidadDespacho.agencia) ...[
          const SizedBox(height: 12),
          _InterruptorCobro(
            titulo: b.modalidad == ModalidadDespacho.tienda ? 'Cobrar al retirar' : 'Cobrar al entregar',
            cobrar: b.cobrar,
            onChanged: editable ? (v) => b.cambiar(() => b.cobrar = v) : null,
          ),
          if (b.cobrar) ...[
            const SizedBox(height: 8),
            DespachoCampo(
              etiqueta: 'Importe por cobrar',
              child: TextFormField(
                key: const Key('importe'),
                controller: b.importe,
                focusNode: b.importeFoco,
                enabled: editable,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [_importeFormatter],
                decoration: InputDecoration(prefixText: '$simbolo '),
                validator: (v) => double.tryParse((v ?? '').replaceAll(',', '').trim()) == null ? 'Requerido' : null,
              ),
            ),
            _entre,
            DespachoCampo(
              etiqueta: 'Medio de cobro',
              child: _Lista<int>(
                key: ValueKey('medio-${b.medioId}'),
                hint: 'Seleccionar medio',
                value: b.medioId,
                items: [for (final m in info.mediosCobro) (id: m.id, nombre: m.nombre)],
                onChanged: editable ? (v) => b.cambiar(() => b.medioId = v) : null,
                validator: (v) => v == null ? 'Requerido' : null,
              ),
            ),
            if (info.mediosCobro.isEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 6, top: 4),
                child: Text('No hay medios de cobro activos (se activan en Métodos de pago)', style: pequeno),
              ),
          ],
        ],

        // El pedido puede ir a nombre de otra persona (pedido del cliente): al cambiar el DNI o RUC se busca y cambia
        // el nombre. Vale solo para este pedido; no cambia los datos del cliente.
        _Titulo(
          'Datos del receptor',
          trailing: editable && receptores.isNotEmpty
              ? IconButton(
                  tooltip: 'Elegir de los receptores del cliente',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.people_outline, size: 20, color: scheme.primary),
                  onPressed: () => _elegirReceptor(receptores),
                )
              : null,
        ),
        DespachoCampo(
          etiqueta: 'Documento',
          // El resultado de la búsqueda va junto al nombre del campo: al aparecer, nada se mueve.
          nota: ValueListenableBuilder<String?>(
            valueListenable: _aviso,
            builder: (context, aviso, _) => Text(
              aviso ?? '',
              maxLines: 1,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: pequeno,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Viene con el del cliente; si recibe otra persona, se cambia (pedido del cliente, 15/12).
              // Ancho para que "Pasaporte" entre completo.
              SizedBox(
                width: 140,
                child: DropdownButtonFormField<String>(
                  key: ValueKey('tipo-documento-${b.tipoDocumento}'),
                  initialValue: b.tipoDocumento,
                  isExpanded: true,
                  icon: const Icon(Icons.keyboard_arrow_down),
                  selectedItemBuilder: (_) => [
                    for (final r in _reglasDocumento.values) Text(r.corto, overflow: TextOverflow.ellipsis),
                  ],
                  items: [
                    for (final e in _reglasDocumento.entries)
                      DropdownMenuItem(value: e.key, child: Text(e.value.nombre)),
                  ],
                  onChanged: editable
                      ? (v) {
                          if (v == null) return;
                          _consulta++;
                          _espera?.cancel();
                          _buscando.value = false;
                          _aviso.value = null;
                          b.cambiar(() => b.tipoDocumento = v);
                        }
                      : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  key: const Key('documento'),
                  controller: b.documento,
                  enabled: editable,
                  keyboardType: b.tipoDocumento == 'dni' || b.tipoDocumento == 'ruc'
                      ? TextInputType.number
                      : TextInputType.text,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.search,
                  inputFormatters: [
                    _documentoFormatter,
                    TextInputFormatter.withFunction((anterior, nuevo) {
                      final limpio = _reglasDocumento[b.tipoDocumento]!.limpiar(nuevo.text);
                      if (limpio == nuevo.text) return nuevo;
                      return TextEditingValue(text: limpio, selection: TextSelection.collapsed(offset: limpio.length));
                    }),
                  ],
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  validator: (v) {
                    final t = (v ?? '').trim();
                    final regla = _reglasDocumento[b.tipoDocumento]!;
                    return t.isEmpty || regla.valido.hasMatch(t) ? null : regla.mensaje;
                  },
                  onChanged: _alEscribirDocumento,
                  onFieldSubmitted: (_) => _buscarDocumento(avisar: true),
                  // La lupa va dentro del campo (pedido del cliente): el número tiene todo el ancho.
                  decoration: InputDecoration(
                    suffixIconConstraints: const BoxConstraints(minWidth: 44, minHeight: 24),
                    suffixIcon: editable && (b.tipoDocumento == 'dni' || b.tipoDocumento == 'ruc')
                        ? ValueListenableBuilder<bool>(
                            valueListenable: _buscando,
                            builder: (context, buscando, _) => IconButton(
                              tooltip: 'Buscar en RENIEC / SUNAT',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
                              // Sin el margen de 48 px, que haría este campo más alto que los demás.
                              style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                              onPressed: buscando ? null : () => _buscarDocumento(avisar: true),
                              icon: buscando
                                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Icon(Icons.search, size: 20),
                            ),
                          )
                        : null,
                  ),
                ),
              ),
            ],
          ),
        ),
        _entre,
        DespachoCampo(
          etiqueta: 'Razón social / Nombre completo',
          child: TextFormField(
            key: const Key('nombre'),
            controller: b.nombre,
            enabled: editable,
            inputFormatters: [LengthLimitingTextInputFormatter(255)],
            validator: requerido,
          ),
        ),
        _entre,
        DespachoCampo(
          etiqueta: 'Teléfono',
          child: TextFormField(
            key: const Key('telefono'),
            controller: b.telefono,
            enabled: editable,
            keyboardType: TextInputType.phone,
            inputFormatters: [LengthLimitingTextInputFormatter(30)],
            validator: requerido,
          ),
        ),

        if (b.modalidad == ModalidadDespacho.agencia) ...[
          _Titulo(
            'Datos de envío a agencia',
            trailing: editable
                ? TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 28),
                    ),
                    onPressed: _gestionarAgencias,
                    icon: const Icon(Icons.settings_outlined, size: 16),
                    label: const Text('Gestionar'),
                  )
                : null,
          ),
          // Primero el tipo de entrega (pedido del cliente, 18/12): a domicilio la sucursal da igual y no sale.
          const _Etiqueta('Tipo de entrega en destino'),
          _Opciones<String>(
            valor: b.entregaAgencia,
            onChanged: editable ? (v) => b.cambiar(() => b.entregaAgencia = v) : null,
            opciones: const [
              _Opcion(entregaRecojo, 'Recojo en agencia', Icons.storefront_outlined),
              _Opcion(entregaDomicilio, 'Entrega a domicilio', Icons.home_outlined),
            ],
          ),
          _gap,
          DespachoCampo(
            etiqueta: 'Agencia de transporte',
            child: _Lista<int>(
              key: ValueKey('agencia-${b.agenciaId}-${b.agencias.length}-${identityHashCode(b.agencias)}'),
              hint: 'Seleccionar agencia',
              value: b.agenciaId,
              items: [for (final a in b.agenciasOfrecidas) (id: a.id, nombre: a.nombre)],
              onChanged: editable
                  ? (v) => b.cambiar(() {
                      if (v != b.agenciaId) b.sucursalId = null;
                      b.agenciaId = v;
                    })
                  : null,
              validator: (v) => v == null ? 'Requerido' : null,
            ),
          ),
          if (b.agenciasOfrecidas.isEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 6, top: 4),
              child: Text('Todavía no hay agencias: agrégalas en Gestionar', style: pequeno),
            ),
          if (b.entregaAgencia != entregaDomicilio) ...[
            _entre,
            DespachoCampo(
              etiqueta: 'Sucursal de destino',
              child: _Lista<int>(
                key: ValueKey('sucursal-${b.agenciaId}-${b.sucursalId}-${identityHashCode(b.agencias)}'),
                hint: 'Seleccionar sucursal',
                value: b.sucursal?.id,
                items: [for (final s in b.sucursalesOfrecidas) (id: s.id, nombre: s.nombre)],
                onChanged: editable ? (v) => b.cambiar(() => b.sucursalId = v) : null,
                validator: (v) => v == null ? 'Requerido' : null,
              ),
            ),
          ],
          _gap,
          const _Etiqueta('Pago del flete'),
          FormField<String>(
            validator: (_) => b.pagoFlete == null ? 'Requerido' : null,
            builder: (field) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (valor, titulo) in const [
                  (fleteOrigen, 'Pagado en origen'),
                  (fleteDestino, 'Pago en destino'),
                ])
                  _FilaRadio(
                    titulo: titulo,
                    elegida: b.pagoFlete == valor,
                    onTap: editable
                        ? () {
                            b.cambiar(() => b.pagoFlete = valor);
                            if (field.hasError) field.validate();
                          }
                        : null,
                  ),
                if (field.errorText != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 12),
                    child: Text(field.errorText!, style: theme.textTheme.bodySmall?.copyWith(color: scheme.error)),
                  ),
              ],
            ),
          ),
        ],

        if (b.conDireccion) ...[
          const _Titulo('Dirección de entrega', icono: Icons.location_on_outlined),
          // Departamento, provincia y distrito, como en la web, también en Delivery (video del cliente del 11/12: antes
          // salía solo el distrito, con todos juntos).
          DespachoUbigeoPicker(
            department: b.department,
            province: b.province,
            district: b.district,
            required: true,
            enabled: editable,
            etiquetasArriba: true,
          ),
          _entre,
          DespachoCampo(
            etiqueta: b.modalidad == ModalidadDespacho.delivery ? 'Dirección' : 'Dirección de entrega',
            child: TextFormField(
              key: const Key('direccion'),
              controller: b.direccion,
              enabled: editable,
              inputFormatters: [LengthLimitingTextInputFormatter(255)],
              decoration: const InputDecoration(hintText: 'Av., calle, jirón y número'),
              validator: requerido,
            ),
          ),
          _entre,
          DespachoCampo(
            etiqueta: 'Referencia',
            child: TextFormField(
              key: const Key('referencia'),
              controller: b.referencia,
              enabled: editable,
              inputFormatters: [LengthLimitingTextInputFormatter(255)],
              decoration: InputDecoration(
                hintText: b.modalidad == ModalidadDespacho.delivery ? 'Agregar referencia' : 'Referencia de ubicación',
              ),
            ),
          ),
          // Fecha y horario opcionales (pedido del cliente).
          if (b.modalidad == ModalidadDespacho.delivery) ...[
            _entre,
            DespachoCampo(etiqueta: 'Fecha de entrega (opcional)', child: _campoFecha(b, editable)),
            _entre,
            DespachoCampo(
              etiqueta: 'Horario de entrega (opcional)',
              child: Row(
                children: [
                  Expanded(child: _hora(b, editable, desde: true)),
                  const SizedBox(width: 10),
                  Expanded(child: _hora(b, editable, desde: false)),
                ],
              ),
            ),
          ],
        ],

        // Lugar y fecha de retiro, como en la web (video del cliente del 18/12).
        if (b.modalidad == ModalidadDespacho.tienda) ...[
          const _Titulo('Datos de retiro', icono: Icons.storefront_outlined),
          DespachoCampo(
            etiqueta: 'Lugar de retiro',
            child: _Lista<int>(
              key: ValueKey('retiro-${b.almacenId}'),
              hint: 'Seleccionar almacén',
              value: b.almacenId,
              items: [for (final a in info.almacenes) (id: a.id, nombre: a.nombre)],
              onChanged: editable ? (v) => b.cambiar(() => b.almacenId = v) : null,
              validator: (v) => v == null ? 'Requerido' : null,
            ),
          ),
          // La dirección del almacén: siempre ocupa dos líneas, para que al cambiarlo nada se mueva.
          Padding(
            padding: const EdgeInsets.only(left: 6, top: 4),
            child: Stack(
              children: [
                Text('\n', style: pequeno),
                Text(
                  info.almacenes.where((a) => a.id == b.almacenId).firstOrNull?.direccion ?? '',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: pequeno,
                ),
              ],
            ),
          ),
          _entre,
          DespachoCampo(etiqueta: 'Fecha de retiro (opcional)', child: _campoFecha(b, editable)),
        ],

        const _Titulo('Indicaciones de despacho'),
        TextFormField(
          key: const Key('indicaciones'),
          controller: b.indicaciones,
          enabled: editable,
          minLines: 2,
          maxLines: 3,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            hintText: 'Agregar indicaciones...',
            enabledBorder: _recuadro(scheme.outlineVariant),
            disabledBorder: _recuadro(scheme.outlineVariant),
            focusedBorder: _recuadro(scheme.primary),
          ),
        ),
      ],
    );
  }

  /// Las indicaciones van en un recuadro, no en la píldora de los demás campos.
  static OutlineInputBorder _recuadro(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: color),
  );

  Widget _campoFecha(_Borrador b, bool editable) => InkWell(
    borderRadius: BorderRadius.circular(26),
    onTap: editable ? () => _elegirFecha(b) : null,
    child: InputDecorator(
      decoration: InputDecoration(
        enabled: editable,
        suffixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 24),
        suffixIcon: editable && b.fecha != null
            ? InkWell(
                onTap: () => b.cambiar(() => b.fecha = null),
                child: const Tooltip(message: 'Quitar', child: Icon(Icons.close, size: 20)),
              )
            : const Icon(Icons.event_outlined, size: 20),
      ),
      child: Text(
        b.fecha == null ? 'Sin fecha' : DateFormat('dd/MM/yyyy').format(b.fecha!),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodyLarge,
      ),
    ),
  );

  /// El horario es un rango de las horas en que trabaja el cliente, de 8 a 6 (video del 10/12): se elige de una lista,
  /// sin el reloj. Al elegir una punta, la otra se acomoda.
  Widget _hora(_Borrador b, bool editable, {required bool desde}) {
    final actual = desde ? b.desde : b.hasta;
    final minutos = [
      for (var h = desde ? 8 : 9; h <= (desde ? 17 : 18); h++) h * 60,
      // Una hora guardada antes (o puesta en la web) que no está en la lista, como 9:30.
      if (actual != null && (actual.minute != 0 || actual.hour < 8 || actual.hour > 18)) _minutos(actual),
    ]..sort();
    TimeOfDay de(int m) => TimeOfDay(hour: (m ~/ 60).clamp(0, 23), minute: m % 60);
    return _Lista<int>(
      key: ValueKey('${desde ? 'desde' : 'hasta'}-${b.desde}-${b.hasta}'),
      hint: desde ? 'Desde' : 'Hasta',
      value: actual == null ? null : _minutos(actual),
      items: [
        if (desde && actual != null) (id: -1, nombre: 'Sin horario'),
        for (final m in minutos) (id: m, nombre: _horaVista(de(m))),
      ],
      onChanged: editable
          ? (v) => b.cambiar(() {
              if (v == null || v < 0) {
                b.desde = null;
                b.hasta = null;
              } else if (desde) {
                b.desde = de(v);
                if (b.hasta == null || _minutos(b.hasta!) <= v) b.hasta = de(v + 60);
              } else {
                b.hasta = de(v);
                if (b.desde == null || _minutos(b.desde!) >= v) b.desde = de(v - 60);
              }
            })
          : null,
    );
  }

  static String? _requerido(String? v) => (v ?? '').trim().isEmpty ? 'Requerido' : null;
}

extension on String {
  String ifEmpty(String otro) => isEmpty ? otro : this;
}

// ---------------------------------------------------------------------------------------------

/// Título de sección: separa con una línea (menos la primera) y puede llevar un ícono y una acción a la derecha, como
/// "Gestionar" de las agencias.
class _Titulo extends StatelessWidget {
  final String texto;
  final Widget? trailing;
  final IconData? icono;
  final bool primero;

  const _Titulo(this.texto, {this.trailing, this.icono, this.primero = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!primero) const Divider(height: 24),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              if (icono != null) ...[
                Icon(icono, size: 18, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(texto, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              ),
              ?trailing,
            ],
          ),
        ),
      ],
    );
  }
}

/// Un título pequeño sobre un grupo de opciones.
class _Etiqueta extends StatelessWidget {
  final String texto;

  const _Etiqueta(this.texto);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(texto, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
    );
  }
}

/// "Cobrar al entregar / al retirar" con su interruptor. Viene apagado ("No cobrar").
class _InterruptorCobro extends StatelessWidget {
  final String titulo;
  final bool cobrar;
  final ValueChanged<bool>? onChanged;

  const _InterruptorCobro({required this.titulo, required this.cobrar, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return MergeSemantics(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onChanged == null ? null : () => onChanged!(!cobrar),
        child: Row(
          children: [
            Icon(Icons.account_balance_wallet_outlined, size: 20, color: scheme.onSurfaceVariant),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  Text(
                    cobrar ? 'Cobro requerido' : 'No cobrar',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Switch(value: cobrar, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

/// Lista desplegable en píldora, con el nombre del campo encima (`DespachoCampo`).
class _Lista<T> extends StatelessWidget {
  final String hint;
  final T? value;
  final List<({T id, String nombre})> items;
  final ValueChanged<T?>? onChanged;
  final String? Function(T?)? validator;

  const _Lista({
    super.key,
    required this.hint,
    required this.value,
    required this.items,
    required this.onChanged,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DropdownButtonFormField<T>(
      initialValue: items.any((i) => i.id == value) ? value : null,
      isExpanded: true,
      icon: const Icon(Icons.keyboard_arrow_down),
      style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurface),
      hint: Text(
        hint,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
      items: [
        for (final i in items)
          DropdownMenuItem(value: i.id, child: Text(i.nombre, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: items.isEmpty ? null : onChanged,
      validator: validator,
    );
  }
}

/// Una opción en su propia fila con el punto a la izquierda (el pago del flete del PDF).
class _FilaRadio extends StatelessWidget {
  final String titulo;
  final bool elegida;
  final VoidCallback? onTap;

  const _FilaRadio({required this.titulo, required this.elegida, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        selected: elegida,
        child: Material(
          color: elegida ? scheme.primaryContainer : scheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: elegida ? scheme.primary : scheme.outlineVariant),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
              child: Row(
                children: [
                  Icon(
                    elegida ? Icons.radio_button_checked : Icons.circle,
                    size: 18,
                    color: elegida ? scheme.primary : scheme.outline,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(titulo, style: theme.textTheme.bodyMedium)),
                ],
              ),
            ),
          ),
        ),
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

  const _Opcion(this.valor, this.titulo, this.icono);
}

/// Opciones en botones del mismo ancho y el mismo alto: la elegida con borde y fondo del color principal.
class _Opciones<T> extends StatelessWidget {
  final List<_Opcion<T>> opciones;
  final T? valor;
  final ValueChanged<T>? onChanged;
  final String? errorText;

  /// La modalidad: el nombre en una sola línea (se achica si no entra) y en negro también en la elegida.
  final bool enUnaLinea;

  const _Opciones({
    required this.opciones,
    required this.valor,
    required this.onChanged,
    this.errorText,
    this.enUnaLinea = false,
  });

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
                if (o != opciones.first) SizedBox(width: enUnaLinea ? 6 : 8),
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
    final nombre = Text(
      o.titulo,
      textAlign: TextAlign.center,
      maxLines: enUnaLinea ? 1 : 2,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.labelLarge?.copyWith(
        fontSize: 13,
        fontWeight: activa || enUnaLinea ? FontWeight.w700 : FontWeight.w500,
        color: activa && !enUnaLinea ? scheme.onPrimaryContainer : scheme.onSurface,
      ),
    );
    return Semantics(
      button: true,
      selected: activa,
      enabled: habilitado,
      child: Opacity(
        opacity: habilitado || activa ? 1 : 0.55,
        child: Material(
          color: activa ? scheme.primaryContainer : scheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(
              color: activa ? scheme.primary : (errorText != null ? scheme.error : scheme.outlineVariant),
              width: activa ? 1.2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: habilitado ? () => onChanged!(o.valor) : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 58),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(o.icono, size: 20, color: color),
                    const SizedBox(height: 4),
                    if (enUnaLinea) FittedBox(fit: BoxFit.scaleDown, child: nombre) else nombre,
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
