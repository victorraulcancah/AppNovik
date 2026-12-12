import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../entities/document_entity.dart';
import '../entities/report_entity.dart';
import '../entities/report_ranking_entity.dart';
import '../entities/tracking_entity.dart';
import '../repositories/report_repository.dart';

class GetSalesReportUseCase {
  final ReportRepository repository;
  GetSalesReportUseCase({required this.repository});

  Future<Either<Failure, SalesReportEntity>> call({
    required SalesReportFilters filters,
    int page = 1,
    int pageSize = 15,
    String? sortField,
    bool sortDescending = true,
  }) {
    if (filters.desde.isAfter(filters.hasta)) {
      return Future.value(
        Either.left(const ValidationFailure('La fecha inicial no puede ser posterior a la final')),
      );
    }
    return repository.getSalesReport(
      filters: filters,
      page: page,
      pageSize: pageSize,
      sortField: sortField,
      sortDescending: sortDescending,
    );
  }
}

class GetRankingReportUseCase {
  final ReportRepository repository;
  GetRankingReportUseCase({required this.repository});

  Future<Either<Failure, RankingReport>> call({
    required ReportKind kind,
    required SalesReportFilters filters,
    required int companyId,
    int page = 1,
    int pageSize = 100,
    String? search,
  }) {
    if (filters.desde.isAfter(filters.hasta)) {
      return Future.value(
        Either.left(const ValidationFailure('La fecha inicial no puede ser posterior a la final')),
      );
    }
    return repository.getRanking(
      kind: kind,
      filters: filters,
      companyId: companyId,
      page: page,
      pageSize: pageSize,
      search: search,
    );
  }
}

class GetRankingProductsUseCase {
  final ReportRepository repository;
  GetRankingProductsUseCase({required this.repository});

  Future<Either<Failure, RankingProductsPage>> call({
    required ReportKind kind,
    required SalesReportFilters filters,
    required int companyId,
    required int entityId,
    int page = 1,
    int pageSize = 50,
  }) {
    if (filters.desde.isAfter(filters.hasta)) {
      return Future.value(
        Either.left(const ValidationFailure('La fecha inicial no puede ser posterior a la final')),
      );
    }
    return repository.getRankingProducts(
      kind: kind,
      filters: filters,
      companyId: companyId,
      entityId: entityId,
      page: page,
      pageSize: pageSize,
    );
  }
}

class GetRankingProductDocumentsUseCase {
  final ReportRepository repository;
  GetRankingProductDocumentsUseCase({required this.repository});

  Future<Either<Failure, List<SalesReportDocumentEntity>>> call({
    required ReportKind kind,
    required SalesReportFilters filters,
    required int companyId,
    required int entityId,
    required int productId,
  }) =>
      repository.getRankingProductDocuments(
        kind: kind,
        filters: filters,
        companyId: companyId,
        entityId: entityId,
        productId: productId,
      );
}

class SearchReportProductCodesUseCase {
  final ReportRepository repository;
  SearchReportProductCodesUseCase({required this.repository});

  Future<Either<Failure, List<ReportProductOption>>> call({required int companyId, required String text}) {
    if (text.trim().isEmpty) return Future.value(Either.right(const []));
    return repository.searchProductCodes(companyId: companyId, text: text);
  }
}

class ExportSalesReportUseCase {
  final ReportRepository repository;
  ExportSalesReportUseCase({required this.repository});

  Future<Either<Failure, DownloadedFile>> call(
    SalesReportFilters filters, {
    ReportKind kind = ReportKind.general,
    int? companyId,
  }) =>
      repository.exportSalesReport(filters, kind: kind, companyId: companyId);
}

class GetReportCatalogsUseCase {
  final ReportRepository repository;
  GetReportCatalogsUseCase({required this.repository});

  Future<Either<Failure, SalesReportCatalogs>> call({
    required int companyId,
    required int userId,
    required bool soloMiCartera,
  }) =>
      repository.getCatalogs(companyId: companyId, userId: userId, soloMiCartera: soloMiCartera);
}

class GetReportSaleUseCase {
  final ReportRepository repository;
  GetReportSaleUseCase({required this.repository});

  Future<Either<Failure, DocumentEntity>> call(int id) => repository.getSale(id);
}

/// Tracking: la venta de cada mes del año, de todos o repartida por ejecutivo, cliente, marca...
class GetTrackingUseCase {
  final ReportRepository repository;
  GetTrackingUseCase({required this.repository});

  Future<Either<Failure, TrackingReport>> call({required int anio, required TrackingDimension dimension}) =>
      repository.getTracking(anio: anio, dimension: dimension);
}
