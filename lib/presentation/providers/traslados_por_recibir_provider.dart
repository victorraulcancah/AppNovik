import 'package:flutter/material.dart';

import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../../domain/entities/session_context_entity.dart';
import '../../domain/entities/traslado_por_recibir_entity.dart';
import '../../domain/usecases/traslado_por_recibir_usecases.dart';

/// Traslados entre almacenes por recibir (pedido del cliente, 15/12): los que tienen como destino un almacén del
/// usuario. De ahí salen el botón "Por recibir" de Transferir stock (con su cuenta) y la ventana donde se reciben o se
/// rechazan.
class TrasladosPorRecibirProvider extends ChangeNotifier {
  final GetTrasladosPorRecibirUseCase _get;
  final RecibirTrasladoUseCase _recibir;
  final RechazarTrasladoUseCase _rechazar;

  /// Se llama cuando el backend responde 401 (token vencido).
  final VoidCallback? _onSessionExpired;

  TrasladosPorRecibirProvider({
    required GetTrasladosPorRecibirUseCase getTrasladosUseCase,
    required RecibirTrasladoUseCase recibirTrasladoUseCase,
    required RechazarTrasladoUseCase rechazarTrasladoUseCase,
    this._onSessionExpired,
  }) : _get = getTrasladosUseCase,
       _recibir = recibirTrasladoUseCase,
       _rechazar = rechazarTrasladoUseCase;

  int? _companyId;
  int? _userId;
  int _request = 0;

  List<TrasladoPorRecibir> traslados = const [];
  bool loading = false;
  String? error;

  /// Se llama cuando cambia la sesión: al cambiar de empresa o de usuario se descarta todo. No notifica.
  void syncSession(SessionContextEntity? session) {
    final companyId = session?.company.id;
    final userId = session?.user.id;
    if (companyId == _companyId && userId == _userId) return;
    _companyId = companyId;
    _userId = userId;
    _request++;
    traslados = const [];
    loading = false;
    error = null;
  }

  bool _isExpired(Failure failure) {
    if (failure is AuthenticationFailure) {
      _onSessionExpired?.call();
      return true;
    }
    return false;
  }

  /// Pide la lista otra vez. Lo que ya se veía queda mientras llega lo nuevo.
  Future<void> cargar() async {
    final request = ++_request;
    loading = true;
    error = null;
    notifyListeners();
    final r = await _get();
    if (request != _request) return;
    loading = false;
    if (r.isLeft) {
      if (!_isExpired(r.left)) error = r.left.message;
    } else {
      traslados = r.right;
    }
    notifyListeners();
  }

  /// Recibe el traslado completo. Devuelve `null` si salió bien o el motivo si no.
  Future<String?> recibir(TrasladoPorRecibir t) async => _cambio(await _recibir(t));

  /// Lo rechaza con el motivo escrito. Devuelve `null` si salió bien o el motivo si no.
  Future<String?> rechazar(TrasladoPorRecibir t, String comentario) async => _cambio(await _rechazar(t, comentario));

  Future<String?> _cambio(Either<Failure, void> r) async {
    if (r.isLeft) {
      _isExpired(r.left);
      return r.left.message;
    }
    await cargar();
    return null;
  }
}
