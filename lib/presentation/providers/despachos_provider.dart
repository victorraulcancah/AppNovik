import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../../domain/entities/despacho_entity.dart';
import '../../domain/entities/session_context_entity.dart';
import '../../domain/usecases/despacho_usecases.dart';

/// Estado de la Gestión de despachos: los pedidos a despachar con sus 6 estados como tarjetas, que también filtran,
/// "Incidencias", búsqueda (documento, despacho o cliente), filtros (fechas, modalidad, ejecutivos,
/// clientes) y Excel. Como la web, se piden todos los estados juntos y el estado se filtra aquí, así las tarjetas
/// cuentan lo filtrado.
class DespachosProvider extends ChangeNotifier {
  final GetDespachosUseCase _getDespachos;
  final ExportDespachosUseCase _exportar;

  /// Se llama cuando el backend responde 401 (token vencido).
  final VoidCallback? _onSessionExpired;

  DespachosProvider({
    required GetDespachosUseCase getDespachosUseCase,
    required ExportDespachosUseCase exportDespachosUseCase,
    VoidCallback? onSessionExpired,
  })  : _getDespachos = getDespachosUseCase,
        _exportar = exportDespachosUseCase,
        _onSessionExpired = onSessionExpired;

  int? _companyId;
  int? _userId;
  int _request = 0;

  ListaDespachos? data;
  bool loading = false;
  String? error;
  bool exporting = false;

  String buscar = '';

  /// Estado elegido en las tarjetas (`null`: todos).
  EstadoDespacho? estado;

  /// "Incidencias" (video "resolver incidencias"): los pedidos que salieron de su estado al registrar una incidencia y
  /// esperan su solución.
  bool conIncidencias = false;
  FiltrosDespachos filtros = const FiltrosDespachos();

  /// En "Listos" y "En camino" (video del cliente): la pestaña de modalidad (`null`: Todos) y, en Delivery o Agencia,
  /// el distrito o la agencia elegidos.
  ModalidadDespacho? pestana;
  String? _lugar;

  /// Se llama cuando cambia la sesión: al cambiar de empresa o de usuario se descarta todo. No notifica.
  void syncSession(SessionContextEntity? session) {
    final companyId = session?.company.id;
    final userId = session?.user.id;
    if (companyId == _companyId && userId == _userId) return;
    _companyId = companyId;
    _userId = userId;
    _request++;
    data = null;
    loading = false;
    error = null;
    exporting = false;
    buscar = '';
    estado = null;
    conIncidencias = false;
    filtros = const FiltrosDespachos();
    _sinPestana();
  }

  bool _isExpired(Failure failure) {
    if (failure is AuthenticationFailure) {
      _onSessionExpired?.call();
      return true;
    }
    return false;
  }

  /// Cada vez que se entra al módulo se vuelve a pedir la lista (video del cliente del 13/12: la venta recién
  /// registrada no aparecía hasta deslizar). Lo que ya se veía queda mientras llega lo nuevo.
  Future<void> alEntrar() async {
    if (_companyId != null) await refresh();
  }

  Future<void> refresh() async {
    final request = ++_request;
    loading = true;
    error = null;
    notifyListeners();
    final result = await _getDespachos(buscar: buscar, desde: filtros.fechas?.start, hasta: filtros.fechas?.end);
    if (request != _request) return;
    loading = false;
    if (result.isLeft) {
      if (!_isExpired(result.left)) error = result.left.message;
    } else {
      data = result.right;
    }
    notifyListeners();
  }

  Future<void> setBuscar(String text) {
    buscar = text.trim();
    return refresh();
  }

  /// Toca una tarjeta de estado: la elige o, si ya estaba elegida, vuelve a "Todos".
  void filtrarEstado(EstadoDespacho e) {
    conIncidencias = false;
    estado = estado == e ? null : e;
    _sinPestana();
    notifyListeners();
  }

  void verTodos() {
    estado = null;
    conIncidencias = false;
    _sinPestana();
    notifyListeners();
  }

  void alternarIncidencias() {
    estado = null;
    conIncidencias = !conIncidencias;
    _sinPestana();
    notifyListeners();
  }

  void _sinPestana() {
    pestana = null;
    _lugar = null;
  }

  void verPestana(ModalidadDespacho? m) {
    pestana = m;
    _lugar = null;
    notifyListeners();
  }

  void verLugar(String? lugar) {
    _lugar = lugar;
    notifyListeners();
  }

  /// "Listos" y "En camino" llevan pestañas por modalidad y el total de bultos.
  bool get conPestanas => !conIncidencias && (estado == EstadoDespacho.listo || estado == EstadoDespacho.enCamino);

  /// Lo del estado elegido, antes de la pestaña: lo que cuentan el título y las pestañas.
  List<FilaDespacho> get delEstado => filtradas.where((f) => f.estado == estado).toList();

  List<FilaDespacho> get dePestana =>
      pestana == null ? delEstado : delEstado.where((f) => f.modalidad == pestana).toList();

  /// Los distritos (Delivery) o las agencias (Agencia) de la pestaña con su cuenta, en orden alfabético.
  Map<String, int> get lugares {
    if (!conPestanas || (pestana != ModalidadDespacho.delivery && pestana != ModalidadDespacho.agencia)) return const {};
    final cuenta = <String, int>{};
    for (final f in dePestana) {
      final d = f.destino;
      if (d != null) cuenta[d] = (cuenta[d] ?? 0) + contar([f]);
    }
    return {for (final k in cuenta.keys.toList()..sort()) k: cuenta[k]!};
  }

  /// El distrito o la agencia elegidos; si al actualizar ya no queda ninguno de ahí, vuelve a todos.
  String? get lugar => lugares.containsKey(_lugar) ? _lugar : null;

  /// Cambia los filtros; si cambiaron las fechas, se pide de nuevo al servidor.
  Future<void> setFiltros(FiltrosDespachos nuevos) async {
    final fechasCambiaron = nuevos.fechas != filtros.fechas;
    filtros = nuevos;
    if (fechasCambiaron) return refresh();
    notifyListeners();
  }

  List<FilaDespacho> get _todas => data?.filas ?? const [];

  /// Con los filtros del botón (no el estado): las tarjetas y "Todos" cuentan esto.
  List<FilaDespacho> get filtradas => _todas.where((f) {
        if (filtros.anulados && f.anulado == null) return false;
        if (filtros.modalidad != null && f.modalidad != filtros.modalidad) return false;
        if (filtros.ejecutivos.isNotEmpty && !filtros.ejecutivos.contains(f.ejecutivo ?? '')) return false;
        if (filtros.clientes.isNotEmpty && !filtros.clientes.contains(f.cliente ?? '')) return false;
        return true;
      }).toList();

  /// Lo que se ve en la lista: lo filtrado y, además, el estado elegido (en Listos y En camino, con su pestaña y su
  /// distrito o agencia) o solo los que están en "Incidencia".
  List<FilaDespacho> get filas {
    if (conPestanas) {
      final l = lugar;
      return l == null ? dePestana : dePestana.where((f) => f.destino == l).toList();
    }
    final base = filtradas;
    if (conIncidencias) return base.where((f) => f.estado == EstadoDespacho.incidencia).toList();
    if (estado != null) return base.where((f) => f.estado == estado).toList();
    return base;
  }

  /// Cuántos de estos pedidos cuentan: los de documentos anulados se ven, pero no suman; salvo con el filtro "Solo
  /// anulados", que cuenta justamente esos (así las tarjetas dicen en qué etapa quedó cada uno).
  int contar(Iterable<FilaDespacho> filas) => filas.where((f) => filtros.anulados || f.anulado == null).length;

  int conteo(EstadoDespacho e) => contar(filtradas.where((f) => f.estado == e));

  /// Pedidos en "Incidencia" (no la suma de incidencias: el ⚠ de cada pedido dice cuántas tiene).
  int get incidenciasAbiertas => contar(filtradas.where((f) => f.estado == EstadoDespacho.incidencia));

  static List<String> _unicos(Iterable<String?> valores) =>
      (valores.whereType<String>().toSet().toList()..sort());

  /// Ejecutivos y clientes de lo cargado, para el panel de filtros.
  List<String> get ejecutivos => _unicos(_todas.map((f) => f.ejecutivo));
  List<String> get clientes => _unicos(_todas.map((f) => f.cliente));

  /// Excel con lo que se ve en la lista, en el mismo orden y con las mismas columnas que la web.
  Future<Either<Failure, Uint8List>> exportar() async {
    exporting = true;
    notifyListeners();
    final fecha = DateFormat('dd/MM/yyyy');
    final result = await _exportar(
      filas: [
        // Los anulados no van al Excel, salvo que se estén viendo solo ellos.
        for (final f in filas.where((f) => filtros.anulados || f.anulado == null))
          {
            'documento': f.documento,
            'cliente': f.cliente,
            'fecha': f.fecha == null ? '' : fecha.format(f.fecha!),
            'ejecutivo': f.ejecutivo,
            'modalidad': f.modalidad?.lista ?? '',
            'destino': f.destino,
            'bultos': f.bultos,
            'cobro': f.cobrar && f.importe != null
                ? '${f.simbolo} ${f.importe!.toStringAsFixed(2)}'
                : (f.modalidad != null && f.modalidad != ModalidadDespacho.agencia ? 'No cobrar' : ''),
            'estado': f.anulado == null ? f.estado.etiqueta : 'Anulado',
            'chofer': f.chofer,
          },
      ],
    );
    exporting = false;
    if (result.isLeft) _isExpired(result.left);
    notifyListeners();
    return result;
  }
}
