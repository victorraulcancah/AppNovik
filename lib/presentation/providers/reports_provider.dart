import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../../domain/entities/document_entity.dart';
import '../../domain/entities/report_entity.dart';
import '../../domain/entities/report_ranking_entity.dart';
import '../../domain/entities/session_context_entity.dart';
import '../../domain/entities/tracking_entity.dart';
import '../../domain/usecases/report_usecases.dart';

/// Rangos de fechas del reporte: los mismos atajos que la web. `esteMes` es el predeterminado.
enum ReportRange {
  ultimaSemana('Última semana'),
  estaSemana('Esta semana'),
  ultimoMes('Último mes'),
  esteMes('Este mes'),
  ultimoAnio('Último año'),
  esteAnio('Este año'),
  personalizado('Elegir fechas');

  final String label;
  const ReportRange(this.label);
}

/// Campos por los que se ordenan los productos del reporte (`sortField` de la API).
enum ReportSort {
  venta('Venta total'),
  cantidad('Cantidad'),
  subtotal('Subtotal'),
  descuento('Descuento');

  final String label;
  const ReportSort(this.label);
}

/// Estado de un reporte por entidad (departamentos, vendedores, marcas, categorías o clientes): las
/// filas pedidas hasta ahora, el total del rango (de él sale el %) y la búsqueda.
class RankingState {
  List<RankingRow> rows = [];
  double total = 0;
  int totalRows = 0;
  bool hasMore = false;
  int page = 1;
  bool loading = true;
  bool loadingMore = false;
  String? error;

  /// Lo que se escribió en el buscador.
  String query = '';

  /// Resultado de buscar en el servidor (solo Clientes, cuando no caben todos en una página).
  List<RankingRow>? serverRows;
  bool searching = false;

  bool get loaded => !loading && error == null;

  /// Lo que representa [row] del total, de 0 a 100.
  double share(RankingRow row) => total > 0 ? row.venta / total * 100 : 0;

  static String _fold(String text) {
    const from = 'áàäâéèëêíìïîóòöôúùüûñ';
    const to = 'aaaaeeeeiiiioooouuuun';
    final out = StringBuffer();
    for (final ch in text.toLowerCase().trim().split('')) {
      final i = from.indexOf(ch);
      out.write(i >= 0 ? to[i] : ch);
    }
    return out.toString();
  }

  /// Las filas que se ven: todas, o las que coinciden con la búsqueda por nombre.
  List<RankingRow> get visible {
    final q = _fold(query);
    if (q.isEmpty) return rows;
    final server = serverRows;
    if (server != null) return server;
    return [for (final r in rows) if (_fold(r.name).contains(q)) r];
  }
}

/// Los productos vendidos a una entidad (la fila que se tocó en un reporte por entidad): se piden de
/// a 50 y al llegar al final de la lista se pide la página siguiente.
class EntityProductsState {
  final ReportKind kind;
  final RankingRow row;
  List<RankingProduct> products = [];
  bool hasMore = false;
  int page = 1;
  bool loading = true;
  bool loadingMore = false;
  String? error;

  EntityProductsState(this.kind, this.row);
}

/// Estado del reporte Ventas General: el rango y los filtros, las cifras, la gráfica, los
/// productos (paginados) y, si se pide, lo mismo del año anterior para compararlo.
class ReportsProvider extends ChangeNotifier {
  static const pageSize = 15;

  /// Filas que se piden de una vez en los reportes por entidad (el máximo del servidor).
  static const rankingPageSize = 100;

  final GetSalesReportUseCase _getReport;
  final ExportSalesReportUseCase _export;
  final GetReportCatalogsUseCase _getCatalogs;
  final GetReportSaleUseCase _getSale;
  final GetRankingReportUseCase? _getRanking;
  final SearchReportProductCodesUseCase? _searchProductCodes;
  final GetRankingProductsUseCase? _getRankingProducts;
  final GetRankingProductDocumentsUseCase? _getRankingProductDocuments;
  final GetTrackingUseCase? _getTracking;

  /// Se llama cuando el backend responde 401 (token vencido).
  final VoidCallback? _onSessionExpired;

  /// Hora actual; se puede reemplazar en pruebas.
  final DateTime Function() _now;

  ReportsProvider({
    required GetSalesReportUseCase getSalesReportUseCase,
    required ExportSalesReportUseCase exportSalesReportUseCase,
    required GetReportCatalogsUseCase getCatalogsUseCase,
    required GetReportSaleUseCase getSaleUseCase,
    GetRankingReportUseCase? getRankingUseCase,
    SearchReportProductCodesUseCase? searchProductCodesUseCase,
    GetRankingProductsUseCase? getRankingProductsUseCase,
    GetRankingProductDocumentsUseCase? getRankingProductDocumentsUseCase,
    GetTrackingUseCase? getTrackingUseCase,
    VoidCallback? onSessionExpired,
    DateTime Function()? now,
  }) : _searchProductCodes = searchProductCodesUseCase,
       _getRankingProducts = getRankingProductsUseCase,
       _getRankingProductDocuments = getRankingProductDocumentsUseCase,
       _getTracking = getTrackingUseCase,
       _getReport = getSalesReportUseCase,
       _export = exportSalesReportUseCase,
       _getCatalogs = getCatalogsUseCase,
       _getSale = getSaleUseCase,
       _getRanking = getRankingUseCase,
       _onSessionExpired = onSessionExpired,
       _now = now ?? DateTime.now;

  int? _companyId;
  int? _userId;
  Set<String> _roles = {};
  Set<String> _permissions = {};
  int _request = 0;
  bool _loadedOnce = false;

  /// Última página de productos pedida.
  int _page = 1;

  /// IGV y renta de la empresa (fracciones), para el margen neto.
  double igv = 0;
  double renta = 0;

  ReportRange range = ReportRange.esteMes;
  DateTimeRange? _custom;
  SalesReportFilters _advanced = SalesReportFilters(
    desde: DateTime(2000),
    hasta: DateTime(2000),
  );

  ReportSort sort = ReportSort.venta;
  bool sortDescending = true;
  bool compare = false;

  SalesReportEntity? report;
  SalesReportEntity? previous;
  bool loading = false;
  bool loadingMore = false;
  String? error;

  SalesReportCatalogs catalogs = const SalesReportCatalogs();
  bool catalogsLoaded = false;
  bool catalogsLoading = false;
  String? catalogsError;

  bool exporting = false;

  /// El reporte que se está viendo.
  ReportKind kind = ReportKind.general;
  final Map<ReportKind, RankingState> _rankings = {};
  Timer? _searchTimer;

  bool _hasRole(String role) => _roles.contains(role.toLowerCase());

  /// El Jefe de Almacén ve movimiento (qué salió y cuánto), no importes ni margen.
  bool get ocultarImportes => _hasRole('jefe de almacén');

  /// El margen solo lo ve el CEO; el Jefe de Almacén, el Vendedor y el Jefe Comercial no.
  bool get ocultarMargen =>
      !_hasRole('ceo empresa') &&
      (_hasRole('jefe de almacén') ||
          _hasRole('vendedor') ||
          _hasRole('jefe comercial'));

  /// Un Vendedor sin permiso para ver a los demás solo trabaja con lo suyo.
  bool get soloMiCartera =>
      _hasRole('vendedor') &&
      !_permissions.contains('reportes.ventas.ver-otros-vendedores');

  DateTime get now => _now();

  /// ¿Puede el usuario abrir este reporte? Mismos permisos que las pestañas de la web.
  bool canSee(ReportKind value) =>
      _permissions.contains('reportes.index') && _permissions.contains(value.permission);

  /// Los reportes que el usuario puede abrir, en el orden del selector.
  List<ReportKind> get availableKinds => [for (final k in ReportKind.values) if (canSee(k)) k];

  /// Tracking (la venta del año mes a mes): lo ve quien entra a Reportes, menos el Jefe de Almacén, que no ve
  /// importes (igual que la pestaña de la web). Al Vendedor el servidor le limita los datos a lo suyo.
  bool get canSeeTracking =>
      _getTracking != null && _permissions.contains('reportes.index') && !ocultarImportes;

  /// Los reportes por entidad que salen como tarjeta en Venta general.
  List<ReportKind> get dashboardKinds => [for (final k in availableKinds) if (k.isRanking) k];

  /// El estado de un reporte por entidad; `null` mientras no se pide.
  RankingState? ranking(ReportKind value) => _rankings[value];

  /// Primer y último día del rango elegido.
  DateTimeRange get dates {
    final today = DateUtils.dateOnly(_now());
    final monday = today.subtract(Duration(days: today.weekday - 1));
    return switch (range) {
      ReportRange.ultimaSemana => DateTimeRange(
        start: monday.subtract(const Duration(days: 7)),
        end: monday.subtract(const Duration(days: 1)),
      ),
      ReportRange.estaSemana => DateTimeRange(start: monday, end: today),
      ReportRange.ultimoMes => DateTimeRange(
        start: DateTime(today.year, today.month - 1),
        end: DateTime(today.year, today.month, 0),
      ),
      ReportRange.esteMes => DateTimeRange(
        start: DateTime(today.year, today.month),
        end: today,
      ),
      ReportRange.ultimoAnio => DateTimeRange(
        start: DateTime(today.year - 1),
        end: DateTime(today.year - 1, 12, 31),
      ),
      ReportRange.esteAnio => DateTimeRange(
        start: DateTime(today.year),
        end: today,
      ),
      ReportRange.personalizado =>
        _custom ?? DateTimeRange(start: today, end: today),
    };
  }

  /// Los filtros que se mandan al servidor: el rango más los avanzados.
  SalesReportFilters get filters {
    final r = dates;
    return _advanced.copyWith(desde: r.start, hasta: r.end);
  }

  /// Cuántos filtros avanzados hay. El código de producto solo cuenta en los reportes por entidad:
  /// Venta general no lo usa.
  int get advancedCount {
    final code = _advanced.productCode;
    final hidden = code != null && code.isNotEmpty && !kind.isRanking;
    return _advanced.advancedCount - (hidden ? 1 : 0);
  }

  /// Productos cuyo código contiene [text] (sugerencias del filtro "Código de producto").
  Future<Either<Failure, List<ReportProductOption>>> searchProductCodes(String text) async {
    final search = _searchProductCodes;
    final companyId = _companyId;
    if (search == null || companyId == null) return Either.right(const []);
    final result = await search(companyId: companyId, text: text);
    if (result.isLeft && result.left is AuthenticationFailure) _onSessionExpired?.call();
    return result;
  }

  bool get hasMore =>
      report != null && report!.products.length < report!.totalProducts;

  /// Se llama cuando cambia la sesión. Al cambiar de empresa o de usuario se descarta todo. No
  /// notifica: corre mientras se construye el árbol de widgets.
  void syncSession(SessionContextEntity? session) {
    _roles = {
      for (final r in session?.roles ?? const <String>[]) r.toLowerCase(),
    };
    _permissions = session?.permissions ?? {};
    igv = session?.company.igv ?? 0;
    renta = session?.company.renta ?? 0;

    final companyId = session?.company.id;
    final userId = session?.user.id;
    if (companyId == _companyId && userId == _userId) return;
    _companyId = companyId;
    _userId = userId;
    _request++;
    _loadedOnce = false;
    range = ReportRange.esteMes;
    _custom = null;
    _advanced = SalesReportFilters(
      desde: DateTime(2000),
      hasta: DateTime(2000),
    );
    sort = ReportSort.venta;
    sortDescending = true;
    compare = false;
    kind = ReportKind.general;
    _rankings.clear();
    _searchTimer?.cancel();
    _entityRequest++;
    entityProducts = null;
    report = null;
    previous = null;
    loading = false;
    loadingMore = false;
    error = null;
    catalogs = const SalesReportCatalogs();
    catalogsLoaded = false;
    catalogsLoading = false;
    catalogsError = null;
  }

  Future<void> ensureLoaded() async {
    if (_companyId == null || _loadedOnce || loading) return;
    // Sin Venta general (solo reportes por entidad), se abre en el primero que tenga.
    if (!canSee(kind) && availableKinds.isNotEmpty) kind = availableKinds.first;
    await refresh();
  }

  Future<void> selectRange(ReportRange value) {
    range = value;
    return refresh();
  }

  Future<void> selectCustom(DateTimeRange value) {
    _custom = value;
    range = ReportRange.personalizado;
    return refresh();
  }

  /// Aplica el rango y los filtros avanzados elegidos en el panel de filtros.
  Future<void> applyFilters(SalesReportFilters value) {
    _advanced = value;
    final isSameRange = value.desde == dates.start && value.hasta == dates.end;
    if (!isSameRange) {
      _custom = DateTimeRange(start: value.desde, end: value.hasta);
      range = ReportRange.personalizado;
    }
    return refresh();
  }

  Future<void> clearAdvancedFilters() {
    _advanced = SalesReportFilters(
      desde: DateTime(2000),
      hasta: DateTime(2000),
    );
    return refresh();
  }

  Future<void> setCompare(bool value) {
    compare = value;
    if (!value) {
      previous = null;
      notifyListeners();
      return Future.value();
    }
    return _loadPrevious();
  }

  /// Ordena por [value]; si ya estaba, invierte el sentido.
  Future<void> selectSort(ReportSort value) {
    if (sort == value) {
      sortDescending = !sortDescending;
    } else {
      sort = value;
      sortDescending = true;
    }
    return refresh();
  }

  Future<void> refresh() async {
    if (_companyId == null) return;
    final request = ++_request;
    loading = true;
    loadingMore = false;
    error = null;
    // Otro rango u otros filtros: los reportes por entidad se piden de nuevo.
    _rankings.clear();
    _searchTimer?.cancel();
    notifyListeners();
    if (kind.isRanking) unawaited(_loadRanking(kind, request));
    if (!canSee(ReportKind.general)) {
      // Sin permiso de Venta general no se pide su reporte: solo los de entidad.
      loading = false;
      _loadedOnce = true;
      notifyListeners();
      return;
    }

    final result = await _getReport(
      filters: filters,
      page: 1,
      pageSize: pageSize,
      sortField: sort.name,
      sortDescending: sortDescending,
    );
    // Llegó tarde: ya se pidió otro rango o cambió la empresa.
    if (request != _request) return;

    result.fold(
      (failure) {
        report = null;
        error = failure.message;
        if (failure is AuthenticationFailure) _onSessionExpired?.call();
      },
      (data) {
        report = data;
        _page = 1;
      },
    );
    _loadedOnce = true;
    loading = false;
    notifyListeners();

    if (compare && report != null) await _loadPrevious(request: request);
    // Las tarjetas de Venta general (top 3 de cada reporte) se piden una tras otra, sin apurar al servidor.
    if (!kind.isRanking && request == _request) unawaited(ensureDashboard());
  }

  // ── Reportes por entidad ────────────────────────────────────────────────────────────────

  /// Cambia de reporte. Los de entidad se piden la primera vez que se abren.
  Future<void> selectKind(ReportKind value) async {
    if (value == kind || !canSee(value)) return;
    kind = value;
    notifyListeners();
    if (value.isRanking) {
      await ensureRanking(value);
    } else {
      await ensureDashboard();
    }
  }

  Future<void> ensureRanking(ReportKind value) async {
    if (_rankings[value] != null || _companyId == null || !canSee(value)) return;
    await _loadRanking(value, _request);
  }

  /// Pide, de a uno, los reportes que salen como tarjeta en Venta general.
  Future<void> ensureDashboard() async {
    final request = _request;
    for (final k in dashboardKinds) {
      if (request != _request || kind != ReportKind.general) return;
      if (_rankings[k] == null) await _loadRanking(k, request);
    }
  }

  Future<void> _loadRanking(ReportKind value, int request) async {
    final load = _getRanking;
    final companyId = _companyId;
    if (load == null || companyId == null) return;

    final state = RankingState();
    _rankings[value] = state;
    notifyListeners();

    final result = await load(
      kind: value,
      filters: filters,
      companyId: companyId,
      page: 1,
      pageSize: rankingPageSize,
    );
    // Llegó tarde: cambió el rango, los filtros o la empresa.
    if (request != _request || _rankings[value] != state) return;

    state.loading = false;
    result.fold(
      (failure) {
        state.error = failure.message;
        if (failure is AuthenticationFailure) _onSessionExpired?.call();
      },
      (data) {
        state.rows = data.rows;
        state.total = data.total;
        state.totalRows = data.totalRows;
        state.hasMore = data.hasMore;
      },
    );
    notifyListeners();
  }

  /// Vuelve a pedir un reporte por entidad que falló.
  Future<void> retryRanking(ReportKind value) {
    _rankings.remove(value);
    return _loadRanking(value, _request);
  }

  /// La página siguiente de un reporte por entidad (si hay más de 100 filas).
  Future<void> loadMoreRanking(ReportKind value) async {
    final state = _rankings[value];
    final load = _getRanking;
    final companyId = _companyId;
    if (state == null || load == null || companyId == null) return;
    if (!state.hasMore || state.loading || state.loadingMore || state.query.isNotEmpty) return;

    final request = _request;
    state.loadingMore = true;
    notifyListeners();
    final result = await load(
      kind: value,
      filters: filters,
      companyId: companyId,
      page: state.page + 1,
      pageSize: rankingPageSize,
    );
    if (request != _request || _rankings[value] != state) return;

    state.loadingMore = false;
    result.fold(
      (failure) {
        if (failure is AuthenticationFailure) _onSessionExpired?.call();
      },
      (data) {
        state.page += 1;
        state.rows = [...state.rows, ...data.rows];
        state.hasMore = data.hasMore;
      },
    );
    notifyListeners();
  }

  /// El buscador por nombre. Filtra lo que ya se pidió; en Clientes, si faltan páginas, busca
  /// también en el servidor. El % siempre es sobre el total del rango, no sobre lo buscado.
  void setRankingSearch(ReportKind value, String text) {
    final state = _rankings[value];
    if (state == null) return;
    final query = text.trim();
    state.query = query;
    state.serverRows = null;
    state.searching = false;
    _searchTimer?.cancel();
    notifyListeners();
    if (query.isEmpty || value != ReportKind.clientes || !state.hasMore) return;
    _searchTimer = Timer(const Duration(milliseconds: 450), () => _serverSearch(value, query));
  }

  Future<void> _serverSearch(ReportKind value, String query) async {
    final state = _rankings[value];
    final load = _getRanking;
    final companyId = _companyId;
    if (state == null || load == null || companyId == null || state.query != query) return;

    final request = _request;
    state.searching = true;
    notifyListeners();
    final result = await load(
      kind: value,
      filters: filters,
      companyId: companyId,
      page: 1,
      pageSize: rankingPageSize,
      search: query,
    );
    if (request != _request || _rankings[value] != state || state.query != query) return;

    state.searching = false;
    result.fold(
      (failure) {
        if (failure is AuthenticationFailure) _onSessionExpired?.call();
      },
      (data) => state.serverRows = data.rows,
    );
    notifyListeners();
  }

  // ── Productos y documentos de una entidad ────────────────────────────────────────────────

  /// Los productos de la fila abierta; `null` mientras no hay ninguna.
  EntityProductsState? entityProducts;
  int _entityRequest = 0;

  /// Tamaño de página de los productos de una entidad (el de la web).
  static const entityPageSize = 50;

  /// El id con que se pide la entidad: el departamento "SIN UBICACIÓN" viene sin id y la web lo pide
  /// con 0; en los demás reportes una fila sin id no se puede abrir.
  static int? entityId(ReportKind kind, RankingRow row) =>
      row.id ?? (kind == ReportKind.departamentos ? 0 : null);

  /// Abre (pide) los productos vendidos a [row]. La web excluye las cantidades negativas solo en Vendedor.
  Future<void> openEntityProducts(ReportKind kind, RankingRow row) async {
    final load = _getRankingProducts;
    final companyId = _companyId;
    final id = entityId(kind, row);
    final request = ++_entityRequest;
    final state = EntityProductsState(kind, row);
    entityProducts = state;
    notifyListeners();
    if (load == null || companyId == null || id == null) {
      state.loading = false;
      state.error = 'No se pudo cargar los productos';
      notifyListeners();
      return;
    }

    final result = await load(
      kind: kind,
      filters: filters,
      companyId: companyId,
      entityId: id,
      page: 1,
      pageSize: entityPageSize,
    );
    if (request != _entityRequest) return;
    state.loading = false;
    result.fold(
      (failure) {
        state.error = failure.message;
        if (failure is AuthenticationFailure) _onSessionExpired?.call();
      },
      (data) {
        state.products = _visibleProducts(kind, data.products);
        state.hasMore = data.hasMore;
      },
    );
    notifyListeners();
  }

  List<RankingProduct> _visibleProducts(ReportKind kind, List<RankingProduct> list) =>
      kind == ReportKind.vendedores ? [for (final p in list) if (p.cantidad >= 0) p] : list;

  Future<void> retryEntityProducts() {
    final state = entityProducts;
    if (state == null) return Future.value();
    return openEntityProducts(state.kind, state.row);
  }

  /// La página siguiente de los productos de la entidad abierta.
  Future<void> loadMoreEntityProducts() async {
    final state = entityProducts;
    final load = _getRankingProducts;
    final companyId = _companyId;
    if (state == null || load == null || companyId == null) return;
    final id = entityId(state.kind, state.row);
    if (id == null || !state.hasMore || state.loading || state.loadingMore) return;

    final request = _entityRequest;
    state.loadingMore = true;
    notifyListeners();
    final result = await load(
      kind: state.kind,
      filters: filters,
      companyId: companyId,
      entityId: id,
      page: state.page + 1,
      pageSize: entityPageSize,
    );
    if (request != _entityRequest) return;
    state.loadingMore = false;
    result.fold(
      (failure) {
        // Se queda lo ya pedido; al volver a bajar se reintenta.
        if (failure is AuthenticationFailure) _onSessionExpired?.call();
      },
      (data) {
        state.page += 1;
        state.products = [...state.products, ..._visibleProducts(state.kind, data.products)];
        state.hasMore = data.hasMore;
      },
    );
    notifyListeners();
  }

  void closeEntityProducts() {
    _entityRequest++;
    entityProducts = null;
    notifyListeners();
  }

  /// Las ventas de [product] a la entidad abierta (sus documentos).
  Future<Either<Failure, List<SalesReportDocumentEntity>>> loadEntityProductDocuments(
    RankingProduct product,
  ) async {
    final state = entityProducts;
    final load = _getRankingProductDocuments;
    final companyId = _companyId;
    final id = state == null ? null : entityId(state.kind, state.row);
    if (state == null || load == null || companyId == null || id == null) {
      return Either.left(const ServerFailure('No se pudo cargar los documentos'));
    }
    final result = await load(
      kind: state.kind,
      filters: filters,
      companyId: companyId,
      entityId: id,
      productId: product.id,
    );
    if (result.isLeft && result.left is AuthenticationFailure) _onSessionExpired?.call();
    return result;
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadPrevious({int? request}) async {
    final current = request ?? _request;
    final result = await _getReport(
      filters: filters.yearBefore,
      page: 1,
      pageSize: 50,
    );
    if (current != _request || !compare) return;
    result.fold((failure) {
      if (failure is AuthenticationFailure) _onSessionExpired?.call();
      previous = null;
    }, (data) => previous = data);
    notifyListeners();
  }

  Future<void> loadMore() async {
    final current = report;
    if (current == null || loading || loadingMore || !hasMore) return;

    final request = _request;
    loadingMore = true;
    notifyListeners();

    final nextPage = _page + 1;
    final result = await _getReport(
      filters: filters,
      page: nextPage,
      pageSize: pageSize,
      sortField: sort.name,
      sortDescending: sortDescending,
    );
    if (request != _request) return;

    loadingMore = false;
    result.fold(
      (failure) {
        error = failure.message;
        if (failure is AuthenticationFailure) _onSessionExpired?.call();
      },
      (data) {
        _page = nextPage;
        report = SalesReportEntity(
          days: current.days,
          documents: current.documents,
          products: [...current.products, ...data.products],
          totalProducts: data.totalProducts,
          countVentas: current.countVentas,
          unidades: current.unidades,
          totalVentas: current.totalVentas,
          totalCostos: current.totalCostos,
        );
      },
    );
    notifyListeners();
  }

  /// Pide los catálogos de los filtros avanzados la primera vez que se abre el panel.
  Future<void> ensureCatalogs() async {
    final companyId = _companyId;
    final userId = _userId;
    if (companyId == null ||
        userId == null ||
        catalogsLoaded ||
        catalogsLoading) {
      return;
    }

    catalogsLoading = true;
    catalogsError = null;
    notifyListeners();

    final result = await _getCatalogs(
      companyId: companyId,
      userId: userId,
      soloMiCartera: soloMiCartera,
    );
    if (companyId != _companyId) return;

    catalogsLoading = false;
    result.fold(
      (failure) {
        catalogsError = failure.message;
        if (failure is AuthenticationFailure) _onSessionExpired?.call();
      },
      (data) {
        catalogs = data;
        catalogsLoaded = true;
      },
    );
    notifyListeners();
  }

  /// Excel del reporte que se ve (el de Venta general o el del reporte por entidad abierto), con los
  /// mismos filtros.
  Future<Either<Failure, DownloadedFile>> exportCurrent() async {
    if (exporting) {
      return Either.left(const ValidationFailure('Ya se está exportando'));
    }
    exporting = true;
    notifyListeners();
    final result = await _export(filters, kind: kind, companyId: _companyId);
    exporting = false;
    if (result.isLeft && result.left is AuthenticationFailure) {
      _onSessionExpired?.call();
    }
    notifyListeners();
    return result;
  }

  /// Una venta completa, para abrir su comprobante.
  /// Tracking de [anio] por [dimension]. Lo pide la pantalla Tracking, que guarda su propio estado.
  Future<Either<Failure, TrackingReport>> loadTracking({
    required int anio,
    required TrackingDimension dimension,
  }) async {
    final getTracking = _getTracking;
    if (getTracking == null) return Either.left(const ServerFailure('Tracking no está disponible'));
    final result = await getTracking(anio: anio, dimension: dimension);
    if (result.isLeft && result.left is AuthenticationFailure) {
      _onSessionExpired?.call();
    }
    return result;
  }

  Future<Either<Failure, DocumentEntity>> loadSale(int id) async {
    final result = await _getSale(id);
    if (result.isLeft && result.left is AuthenticationFailure) {
      _onSessionExpired?.call();
    }
    return result;
  }
}
