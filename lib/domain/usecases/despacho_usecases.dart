import 'dart:typed_data';
import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../entities/despacho_entity.dart';
import '../repositories/despacho_repository.dart';

class GetDespachosUseCase {
  final DespachoRepository repository;
  GetDespachosUseCase({required this.repository});

  Future<Either<Failure, ListaDespachos>> call({required String buscar, DateTime? desde, DateTime? hasta}) =>
      repository.getLista(buscar: buscar, desde: desde, hasta: hasta);
}

class ExportDespachosUseCase {
  final DespachoRepository repository;
  ExportDespachosUseCase({required this.repository});

  Future<Either<Failure, Uint8List>> call({required List<Map<String, dynamic>> filas}) =>
      repository.exportar(filas: filas);
}
