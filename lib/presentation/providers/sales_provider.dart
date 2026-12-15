import 'package:flutter/material.dart';
import '../../core/errors/failures.dart';
import '../../core/utils/either.dart';
import '../../core/utils/format.dart';
import '../../domain/entities/document_entity.dart';
import '../../domain/entities/product_form_entity.dart';
import '../../domain/entities/sale_entity.dart';
import '../../domain/entities/session_context_entity.dart';
import '../../domain/entities/stock_entity.dart';
import '../../domain/usecases/sale_usecases.dart';
import '../../domain/usecases/stock_usecases.dart';

/// Estado del módulo Ventas: el borrador de una venta al contado en soles
/// (comprobante, cliente, almacén, lista de precios, productos y forma de pago).
class SalesProvider extends ChangeNotifier {
  final GetWarehousesUseCase _getWarehouses;
  final GetPriceListsUseCase _getPriceLists;
  final GetPaymentMethodsUseCase _getPaymentMethods;
  final GetSaleProductFiltersUseCase _getProductFilters;
  final GetExchangeRateUseCase _getExchangeRate;
  final GetWalkInClientUseCase _getWalkInClient;
  final SearchClientsUseCase _searchClients;
  final SearchSaleProductsUseCase _searchProducts;
  final CreateSaleUseCase _createSale;

  /// Se llama cuando el backend responde 401 (token vencido).
  final VoidCallback? _onSessionExpired;

  /// Se llama cuando se registró (o pudo registrarse) una venta o cotización: la lista de Documentos
  /// queda desactualizada y se vuelve a pedir al entrar.
  final VoidCallback? _onDocumentsChanged;

  /// Hora actual; se puede reemplazar en pruebas.
  final DateTime Function() _now;

  SalesProvider({
    required GetWarehousesUseCase getWarehousesUseCase,
    required GetPriceListsUseCase getPriceListsUseCase,
    required GetPaymentMethodsUseCase getPaymentMethodsUseCase,
    required GetSaleProductFiltersUseCase getSaleProductFiltersUseCase,
    required GetExchangeRateUseCase getExchangeRateUseCase,
    required GetWalkInClientUseCase getWalkInClientUseCase,
    required SearchClientsUseCase searchClientsUseCase,
    required SearchSaleProductsUseCase searchSaleProductsUseCase,
    required CreateSaleUseCase createSaleUseCase,
    VoidCallback? onSessionExpired,
    VoidCallback? onDocumentsChanged,
    DateTime Function()? now,
  })  : _now = now ?? DateTime.now,
        _getWarehouses = getWarehousesUseCase,
        _getPriceLists = getPriceListsUseCase,
        _getPaymentMethods = getPaymentMethodsUseCase,
        _getProductFilters = getSaleProductFiltersUseCase,
        _getExchangeRate = getExchangeRateUseCase,
        _getWalkInClient = getWalkInClientUseCase,
        _searchClients = searchClientsUseCase,
        _searchProducts = searchSaleProductsUseCase,
        _createSale = createSaleUseCase,
        _onSessionExpired = onSessionExpired,
        _onDocumentsChanged = onDocumentsChanged;

  int? _companyId;
  int? _userId;
  int? _defaultWarehouseId;
  int? _defaultPriceListId;
  bool _emiteComprobantes = false;

  /// El usuario tiene el permiso `factura.libre`: puede agregar ítems libres a la venta.
  bool _puedeItemLibre = false;

  /// Programa de puntos de la empresa: si está activo y el mínimo que se puede canjear.
  bool _programaDePuntos = false;
  double _minimoCanjePuntos = 0;
  bool _initialized = false;
  int _request = 0;

  /// La lista la eligió el usuario a mano: cambiar de cliente ya no la pisa.
  bool _listaElegidaAMano = false;

  List<CatalogItemEntity> warehouses = [];

  /// Listas de precios en soles y en dólares: la moneda de la venta es la de la lista elegida.
  List<PriceListEntity> priceLists = [];
  List<PaymentMethodEntity> paymentMethods = [];

  /// Categorías y marcas del buscador de productos; se piden la primera vez que se abre.
  SaleProductFiltersEntity productFilters = const SaleProductFiltersEntity();
  bool _productFiltersLoaded = false;

  bool loading = false;
  String? error;

  /// Tipo de cambio comercial vigente, para mostrarlo en pantalla.
  ExchangeRateEntity? exchangeRate;
  bool exchangeRateLoading = false;
  String? exchangeRateError;

  // Borrador de la venta.
  SaleDocumentType tipoDocumento = SaleDocumentType.ticket;
  ClientEntity? client;
  int? warehouseId;
  int? priceListId;
  /// Entrega y forma de pago predeterminadas del usuario (la web las usa al abrir "Crear venta").
  String? _defaultDelivery;
  int? _defaultPaymentMethodId;
  String observaciones = '';
  List<SaleLineEntity> lines = [];

  /// Boleta sin documento del cliente: se vende a "CLIENTE VARIOS" (solo boletas menores a S/ 700).
  bool sinDocumento = false;
  bool sinDocumentoLoading = false;

  bool submitting = false;
  String? submitError;

  /// Última venta registrada, para mostrar la confirmación.
  SaleResultEntity? lastSale;

  /// Cotización que se está culminando como venta o editando (ver [loadFromQuote]).
  DocumentEntity? fromQuote;
  bool quoteLoading = false;
  String? quoteError;

  /// La lista de precios elegida (en soles o dólares).
  PriceListEntity? get priceList {
    for (final p in priceLists) {
      if (p.id == priceListId) return p;
    }
    return null;
  }

  /// La venta es en dólares: la lista de precios elegida es en dólares.
  bool get esDolares => priceList?.esDolares ?? false;

  String get moneySymbol => esDolares ? r'$' : 'S/';

  /// Mínimo de puntos que se pueden canjear al pagar.
  double get minimoCanjePuntos => _minimoCanjePuntos;

  /// Se pueden agregar ítems libres (líneas sin producto del catálogo): lo permite `factura.libre`.
  bool get puedeItemLibre => _puedeItemLibre;

  /// Vendedor encargado de la cotización que se está culminando o editando.
  int? get vendedorDeCotizacion => fromQuote?.quoteDraft?.vendedorId;

  /// Boleta y factura solo si la empresa tiene certificado digital. La cotización siempre.
  List<SaleDocumentType> get documentTypes => _emiteComprobantes
      ? SaleDocumentType.values
      : const [SaleDocumentType.ticket, SaleDocumentType.cotizacion];

  /// Se puede vender sin documento del cliente: boleta, en soles y menor a S/ 700 (regla SUNAT).
  bool get puedeSinDocumento =>
      tipoDocumento == SaleDocumentType.boleta && !esDolares && total > 0 && total < 700;

  /// La factura no se emite a un cliente de tipo persona.
  bool get facturaAPersona =>
      tipoDocumento == SaleDocumentType.factura && (client?.esPersona ?? false);

  @override
  void notifyListeners() {
    // Si dejan de cumplirse las condiciones (otro comprobante, un total de S/ 700 o más),
    // la venta sin documento se descarta, igual que en la web.
    if (sinDocumento && !puedeSinDocumento) {
      sinDocumento = false;
      client = null;
    }
    super.notifyListeners();
  }

  /// Total de la venta, ya con los descuentos de cada línea.
  double get total =>
      roundMoney(lines.fold<double>(0, (sum, l) => sum + l.subtotalConDto));

  SaleFormEntity get form => _buildForm();

  SaleFormEntity _buildForm({
    SaleCheckoutEntity? checkout,
    bool reservarStock = false,
    DateTime? vencimientoStock,
  }) =>
      SaleFormEntity(
        // El vendedor no se elige: lo decide el servidor con el ejecutivo comercial del cliente (o,
        // si no tiene, quien registra). Solo viaja el que ya traía la cotización que se edita o se
        // culmina.
        vendedorId: fromQuote?.quoteDraft?.vendedorId,
        dolares: esDolares,
        tipoCambio: checkout?.tipoCambio,
        fromQuoteId: fromQuote?.quoteDraft?.id,
        minimoCanjePuntos: _minimoCanjePuntos,
        tipoDocumento: tipoDocumento,
        client: client,
        warehouseId: warehouseId,
        payments: checkout?.payments ?? const [],
        delivery: checkout?.delivery ?? SaleDelivery.inmediata,
        fechaEmision: checkout?.fechaEmision,
        lines: lines,
        observaciones: checkout?.observaciones ?? observaciones,
        priceListId: priceListId,
        reservarStock: reservarStock,
        vencimientoStock: vencimientoStock,
      );

  /// Se llama cuando cambia la sesión. Al cambiar de empresa se descarta todo.
  /// No notifica: corre mientras se construye el árbol de widgets.
  void syncSession(SessionContextEntity? session) {
    _defaultWarehouseId = session?.defaultWarehouseId;
    _defaultPriceListId = session?.defaultListPriceId;
    _defaultDelivery = session?.defaultDelivery;
    _defaultPaymentMethodId = session?.defaultPaymentMethodId;
    _emiteComprobantes = session?.company.emiteComprobantes ?? false;
    // Con el permiso `factura.libre` y si la empresa activó los ítems libres en Ajustes (apagados por defecto).
    _puedeItemLibre = (session?.can('factura.libre') ?? false) && (session?.company.itemsLibres ?? false);
    _programaDePuntos = session?.company.programaDePuntos ?? false;
    _minimoCanjePuntos = session?.company.minimoCanjePuntos ?? 0;
    final companyId = session?.company.id;
    final userId = session?.user.id;
    if (companyId == _companyId && userId == _userId) return;
    _companyId = companyId;
    _userId = userId;
    _initialized = false;
    _request++;
    warehouses = [];
    priceLists = [];
    paymentMethods = [];
    productFilters = const SaleProductFiltersEntity();
    _productFiltersLoaded = false;
    exchangeRate = null;
    exchangeRateLoading = false;
    exchangeRateError = null;
    loading = false;
    error = null;
    lastSale = null;
    _resetDraft();
  }

  void _resetDraft() {
    tipoDocumento = SaleDocumentType.ticket;
    client = null;
    warehouseId = null;
    priceListId = null;
    observaciones = '';
    lines = [];
    sinDocumento = false;
    sinDocumentoLoading = false;
    submitting = false;
    submitError = null;
    fromQuote = null;
    quoteLoading = false;
    quoteError = null;
    _listaElegidaAMano = false;
  }

  /// Carga almacenes, listas de precios y formas de pago la primera vez.
  Future<void> ensureLoaded() async {
    if (_companyId == null || _initialized || loading) return;
    await _initialize();
  }

  Future<void> retry() async {
    _initialized = false;
    await ensureLoaded();
  }

  Future<void> _initialize() async {
    final companyId = _companyId!;
    final request = ++_request;
    loading = true;
    error = null;
    notifyListeners();

    final results = await Future.wait([
      _getWarehouses(companyId),
      _getPriceLists(companyId),
      _getPaymentMethods(),
    ]);
    if (request != _request) return;

    for (final r in results) {
      if (r.isLeft) {
        final failure = r.left;
        error = failure.message;
        loading = false;
        if (failure is AuthenticationFailure) _onSessionExpired?.call();
        notifyListeners();
        return;
      }
    }

    warehouses = results[0].right as List<CatalogItemEntity>;
    priceLists = results[1].right as List<PriceListEntity>;
    paymentMethods = results[2].right as List<PaymentMethodEntity>;

    // Como la web: el predeterminado del usuario, o el último de la lista.
    warehouseId ??= _pick(warehouses.map((w) => w.id).toList(), _defaultWarehouseId);
    priceListId ??= _pick(priceLists.map((p) => p.id).toList(), _defaultPriceListId);
    _initialized = true;
    loading = false;
    notifyListeners();

    // El tipo de cambio no bloquea la venta: se pide aparte y, si falla, solo se avisa.
    loadExchangeRate();
  }

  /// Pide el tipo de cambio comercial vigente (también al tocar actualizar).
  Future<void> loadExchangeRate() async {
    final companyId = _companyId;
    if (companyId == null || exchangeRateLoading) return;
    exchangeRateLoading = true;
    exchangeRateError = null;
    notifyListeners();

    final result = await _getExchangeRate();
    if (companyId != _companyId) return;
    exchangeRateLoading = false;
    result.fold(
      (failure) {
        exchangeRate = null;
        exchangeRateError = failure.message;
        if (failure is AuthenticationFailure) _onSessionExpired?.call();
      },
      (rate) => exchangeRate = rate,
    );
    notifyListeners();
  }

  /// Marca o desmarca "sin documento del cliente". Al marcar se elige a "CLIENTE VARIOS";
  /// al desmarcar se quita el cliente. Devuelve el motivo si no se pudo.
  Future<String?> toggleSinDocumento(bool on) async {
    if (!on) {
      sinDocumento = false;
      client = null;
      notifyListeners();
      return null;
    }
    final companyId = _companyId;
    if (companyId == null || !puedeSinDocumento) return null;

    sinDocumentoLoading = true;
    notifyListeners();
    final result = await _getWalkInClient(companyId);
    sinDocumentoLoading = false;
    if (companyId != _companyId) return null;

    if (result.isLeft) {
      _checkSession(result);
      notifyListeners();
      return result.left.message;
    }
    sinDocumento = true;
    selectClient(result.right);
    return null;
  }

  int? _pick(List<int> ids, int? preferred) {
    if (ids.isEmpty) return null;
    return ids.contains(preferred) ? preferred : ids.last;
  }

  /// El cliente puede pagar con [method]: el crédito y el plazo piden que tenga línea de crédito, y
  /// los puntos, que la empresa tenga el programa y que el cliente llegue al mínimo para canjear.
  bool canUsePayment(PaymentMethodEntity method) {
    if (method.esPuntos) {
      final points = client?.creditoAFavor ?? 0;
      return _programaDePuntos && points > 0 && points >= _minimoCanjePuntos;
    }
    if (method.conCuotas) return client?.tieneCredito ?? false;
    return true;
  }

  /// Las formas de pago que se ofrecen: los puntos solo si la empresa tiene el programa.
  List<PaymentMethodEntity> get offeredPaymentMethods =>
      [for (final m in paymentMethods) if (!m.esPuntos || _programaDePuntos) m];

  /// La forma de pago con la que abre "Crear venta": la del cliente, la del usuario (si el cliente
  /// puede usarla), EFECTIVO o la primera.
  int? get defaultPaymentMethodId {
    final methods = offeredPaymentMethods;
    if (methods.isEmpty) return null;
    for (final preferred in [client?.paymentMethodId, _defaultPaymentMethodId]) {
      for (final m in methods) {
        if (m.id == preferred && canUsePayment(m)) return m.id;
      }
    }
    for (final m in methods) {
      if (m.name.toUpperCase() == 'EFECTIVO') return m.id;
    }
    return methods.first.id;
  }

  SaleDelivery get defaultDelivery => SaleDelivery.fromApi(_defaultDelivery);

  // --- Búsquedas (las usa la interfaz con su propio debounce) ---

  Future<Either<Failure, List<ClientEntity>>> searchClients(String text) async {
    final result = await _searchClients(companyId: _companyId!, search: text);
    _checkSession(result);
    return result;
  }

  Future<Either<Failure, List<SaleProductEntity>>> searchProducts(String text) async {
    final result = await _searchProducts(companyId: _companyId!, search: text);
    _checkSession(result);
    return result;
  }

  /// Categorías y marcas para el buscador. Si fallan, el buscador sigue sin esos filtros.
  Future<void> ensureProductFilters() async {
    final companyId = _companyId;
    if (companyId == null || _productFiltersLoaded) return;
    final result = await _getProductFilters();
    if (companyId != _companyId) return;
    if (result.isRight) {
      productFilters = result.right;
      _productFiltersLoaded = true;
      notifyListeners();
    } else {
      _checkSession(result);
    }
  }

  void _checkSession(Either<Failure, Object?> result) {
    if (result.isLeft && result.left is AuthenticationFailure) _onSessionExpired?.call();
  }

  // --- Borrador ---

  void selectTipoDocumento(SaleDocumentType value) {
    tipoDocumento = value;
    submitError = null;
    notifyListeners();
  }

  void selectClient(ClientEntity? value) {
    client = value;
    submitError = null;
    // La lista del cliente manda, salvo que el usuario haya elegido otra a mano.
    final listId = value?.listPriceId;
    if (!_listaElegidaAMano && priceLists.any((p) => p.id == listId)) {
      priceListId = listId;
      _repriceLines();
    }
    notifyListeners();
  }

  void selectWarehouse(int? id) {
    warehouseId = id;
    submitError = null;
    notifyListeners();
  }

  void selectPriceList(int? id) {
    priceListId = id;
    _listaElegidaAMano = true;
    _repriceLines();
    notifyListeners();
  }

  void setObservaciones(String text) {
    observaciones = text;
  }

  /// Al cambiar de lista, cada línea toma el precio de la nueva (0 si el
  /// producto no está en ella, igual que la web).
  void _repriceLines() {
    final list = priceListId;
    if (list == null) return;
    // Un ítem libre no está en ninguna lista: conserva el precio que se le puso.
    lines = [for (final l in lines) l.esLibre ? l : l.copyWith(precio: l.product.precioEn(list))];
  }

  String? _listNotice;

  /// El aviso del último cambio automático de lista de precios (o de por qué no se cambió), para que
  /// quien agregó el producto lo muestre. Se entrega una sola vez.
  String? takeListNotice() {
    final notice = _listNotice;
    _listNotice = null;
    return notice;
  }

  /// Igual que la web (`pasarADolaresSiNoTienePrecio`): un producto que no tiene precio en la lista
  /// en soles elegida (saldría en S/ 0) pasa la venta, sola, a la lista en dólares donde sí lo tiene.
  /// Se prefiere la "pareja" de la lista actual (mismo nombre sin SOLES/USD) y, si no, cualquier lista
  /// en dólares. Si otro producto del carrito no tiene precio en esa lista no se cambia (quedaría él en
  /// 0): solo se avisa. Devuelve el aviso, o `null` si no hizo falta nada.
  /// La lista en dólares a la que pasaría la venta si se agrega [product] sin precio en la lista en
  /// soles actual (la "pareja" de la actual y, si no, cualquiera con precio); `null` si no hace falta o
  /// no hay. El buscador de productos muestra ahí el precio, antes de agregarlo.
  PriceListEntity? listaEnDolaresConPrecio(SaleProductEntity product) {
    final actual = priceList;
    if (actual == null || actual.esDolares) return null;
    if (product.precioEn(actual.id) > 0) return null;

    String base(String nombre) => nombre
        .toUpperCase()
        .split(RegExp(r'\s+'))
        .where((w) => !const {'SOLES', 'SOL', 'PEN', 'USD', 'DOLARES', 'DÓLARES'}.contains(w))
        .map((w) => w.replaceFirst(RegExp(r'S$'), ''))
        .join(' ');

    final candidatas = [for (final l in priceLists) if (l.esDolares && product.precioEn(l.id) > 0) l];
    if (candidatas.isEmpty) return null;
    return candidatas.firstWhere((l) => base(l.name) == base(actual.name), orElse: () => candidatas.first);
  }

  String? _pasarADolaresSiNoTienePrecio(SaleProductEntity product) {
    final actual = priceList;
    final destino = listaEnDolaresConPrecio(product);
    if (actual == null || destino == null) return null;

    final sinPrecio = [
      for (final l in lines)
        if (!l.esLibre && l.product.id != product.id && l.product.precioEn(destino.id) <= 0) l.product.codigo,
    ];
    if (sinPrecio.isNotEmpty) {
      return '${product.codigo} no tiene precio en ${actual.name}, solo en ${destino.name}. No se cambió la lista '
          'porque ${sinPrecio.join(', ')} no tiene precio en ${destino.name}.';
    }

    priceListId = destino.id;
    _listaElegidaAMano = true;
    _repriceLines();
    return '${product.codigo} no tiene precio en ${actual.name}: se cambió la lista a ${destino.name}.';
  }

  /// Unidades de [productId] que ya están en la venta.
  int cantidadEnVenta(int productId) {
    for (final l in lines) {
      if (l.product.id == productId) return l.cantidad;
    }
    return 0;
  }

  /// Cuántas unidades más se pueden agregar de [product] con el almacén actual;
  /// `null` si no hay tope (servicio o venta sin stock).
  double? disponibleParaAgregar(SaleProductEntity product) {
    final warehouse = warehouseId;
    if (warehouse == null) return 0;
    final max = product.maximoEn(warehouse);
    if (max == null) return null;
    final left = max - cantidadEnVenta(product.id);
    return left < 0 ? 0 : left;
  }

  /// "Stock insuficiente. Disponible: 144 unidades." (la unidad es la del producto; sin ella,
  /// "unidades"). Con [product] la frase lleva antes su nombre, para cuando se agregan varios.
  static String stockInsuficiente(double disponible, SaleProductEntity product, {bool conNombre = false}) {
    final unit = (product.unidad ?? '').trim().toLowerCase();
    final cantidad = formatQuantity(disponible < 0 ? 0 : disponible);
    final String texto;
    if (unit.isEmpty || unit == 'unidad') {
      texto = '$cantidad ${disponible == 1 ? 'unidad' : 'unidades'}';
    } else {
      texto = '$cantidad $unit';
    }
    final frase = 'Stock insuficiente. Disponible: $texto.';
    return conNombre ? '"${product.name}": $frase' : frase;
  }

  /// Motivo por el que no se pueden agregar [cantidad] unidades más de [product].
  String? _problemaAlAgregar(SaleProductEntity product, int cantidad, {bool conNombre = false}) {
    if (cantidad < 1) return '"${product.name}": la cantidad mínima es 1';
    final available = disponibleParaAgregar(product);
    if (available == null || cantidad <= available) return null;

    // Lo que todavía se puede agregar (el stock menos lo que ya está en la venta).
    return stockInsuficiente(available, product, conNombre: conNombre);
  }

  /// Agrega el producto, o suma [cantidad] si ya estaba. Con [precio] la línea queda con ese
  /// precio en lugar del de la lista. Devuelve el motivo si no se pudo.
  String? addProduct(SaleProductEntity product, {int cantidad = 1, double? precio}) {
    final problems = addProducts([(product: product, cantidad: cantidad)]);
    if (problems.isNotEmpty) return problems.first;

    if (precio != null && precio >= 0) {
      final index = lines.indexWhere((l) => l.product.id == product.id);
      if (index != -1) {
        lines = [...lines]..[index] = lines[index].copyWith(precio: precio);
        notifyListeners();
      }
    }
    return null;
  }

  /// Agrega varios productos a la vez, cada uno con su cantidad (los que ya están suman).
  /// Si alguno no se puede (sin stock, cantidad inválida...) no se agrega ninguno y se
  /// devuelven los motivos.
  List<String> addProducts(List<({SaleProductEntity product, int cantidad})> entries) {
    if (warehouseId == null) return ['Elige el almacén primero'];
    final list = priceListId;
    if (list == null) return ['Elige una lista de precios primero'];

    final problems = <String>[];
    for (final e in entries) {
      final problem = _problemaAlAgregar(e.product, e.cantidad, conNombre: entries.length > 1);
      if (problem != null) problems.add(problem);
    }
    if (problems.isNotEmpty || entries.isEmpty) return problems;

    final next = [...lines];
    for (final e in entries) {
      final index = next.indexWhere((l) => l.product.id == e.product.id);
      if (index == -1) {
        next.add(SaleLineEntity(
          product: e.product,
          cantidad: e.cantidad,
          precio: e.product.precioEn(list),
        ));
      } else {
        next[index] = next[index].copyWith(cantidad: next[index].cantidad + e.cantidad);
      }
    }
    lines = next;
    submitError = null;
    // Un producto sin precio en la lista en soles pasa la venta a la lista en dólares donde sí lo tiene.
    final avisos = <String>[];
    for (final e in entries) {
      final aviso = _pasarADolaresSiNoTienePrecio(e.product);
      if (aviso != null) avisos.add(aviso);
    }
    if (avisos.isNotEmpty) _listNotice = avisos.join('\n');
    notifyListeners();
    return const [];
  }

  /// Fija la cantidad. Devuelve el motivo si se recortó por falta de stock.
  String? setCantidad(int index, int cantidad) {
    if (index < 0 || index >= lines.length) return null;
    final line = lines[index];
    var value = cantidad < 1 ? 1 : cantidad;
    String? aviso;
    final max = warehouseId == null ? null : line.product.maximoEn(warehouseId!);
    if (max != null && value > max) {
      value = max.floor() < 1 ? 1 : max.floor();
      aviso = stockInsuficiente(max, line.product);
    }
    lines = [...lines]..[index] = line.copyWith(cantidad: value);
    submitError = null;
    notifyListeners();
    return aviso;
  }

  void setPrecio(int index, double precio) {
    if (index < 0 || index >= lines.length) return;
    lines = [...lines]..[index] = lines[index].copyWith(precio: precio < 0 ? 0 : precio);
    submitError = null;
    notifyListeners();
  }

  /// Descuento de la línea: un porcentaje (0–100) o, si la línea lo tiene en monto, un importe que
  /// no puede pasar del subtotal. Un valor mayor se recorta, como en la web.
  void setDto(int index, double dto) {
    if (index < 0 || index >= lines.length) return;
    lines = [...lines]..[index] = lines[index].copyWith(dto: dto < 0 ? 0 : dto);
    submitError = null;
    notifyListeners();
  }

  /// Cambia el tipo de descuento de la línea: porcentaje ↔ monto fijo (el valor escrito se queda).
  void toggleDtoFijo(int index) {
    if (index < 0 || index >= lines.length) return;
    lines = [...lines]..[index] = lines[index].copyWith(dtoFijo: !lines[index].dtoFijo);
    submitError = null;
    notifyListeners();
  }

  /// Agrega un ítem libre (solo con el permiso `factura.libre`). Si el código que se escribió ya es
  /// un producto del catálogo, la línea pasa a ser ese producto (con su stock y su costo), como en la
  /// web; si no, queda como ítem libre. Devuelve el motivo si no se pudo y, si pasó a ser un
  /// producto del catálogo, el aviso para el usuario.
  Future<({String? problem, String? info})> addFreeItem({
    required String descripcion,
    String? codigo,
    int cantidad = 1,
    required double precio,
  }) async {
    if (!_puedeItemLibre) return (problem: 'No tienes permiso para agregar ítems libres', info: null);
    if (tipoDocumento.esCotizacion) {
      return (problem: 'Una cotización no admite ítems libres', info: null);
    }
    if (descripcion.trim().isEmpty) return (problem: 'Escribe la descripción del concepto', info: null);
    if (cantidad < 1) return (problem: 'La cantidad mínima es 1', info: null);

    final code = codigo?.trim() ?? '';
    final companyId = _companyId;
    if (code.isNotEmpty && companyId != null) {
      // Un código que ya existe en el catálogo no se vende como ítem libre. Si la búsqueda falla,
      // sigue como ítem libre (la web hace lo mismo).
      final result = await _searchProducts(companyId: companyId, search: code);
      _checkSession(result);
      if (companyId != _companyId) return (problem: null, info: null);
      if (result.isRight) {
        final match = result.right.where((p) => p.codigo.trim().toLowerCase() == code.toLowerCase()).firstOrNull;
        if (match != null) return _addCatalogInstead(match, cantidad, precio);
      }
    }

    lines = [
      ...lines,
      SaleLineEntity.libre(descripcion: descripcion, codigo: code, cantidad: cantidad, precio: precio),
    ];
    submitError = null;
    notifyListeners();
    return (problem: null, info: null);
  }

  /// Cambia la descripción y el código de un ítem libre ya agregado (como los campos de su línea
  /// en la web). Si el código nuevo ya es un producto del catálogo, la línea pasa a ser ese
  /// producto con su cantidad y su precio (o se suma a la línea de ese producto si ya estaba), y se
  /// devuelve el aviso. Si ese producto no tiene stock en el almacén, no se cambia nada y se
  /// devuelve el motivo.
  Future<({String? problem, String? info})> editFreeItem(
    int index, {
    required String descripcion,
    String? codigo,
  }) async {
    if (index < 0 || index >= lines.length || !lines[index].esLibre) {
      return (problem: 'Esa línea no es un ítem libre', info: null);
    }
    if (descripcion.trim().isEmpty) return (problem: 'Escribe la descripción del concepto', info: null);

    final line = lines[index];
    final code = codigo?.trim() ?? '';
    final companyId = _companyId;
    // La web busca el código cada vez que se sale del campo; acá solo si cambió.
    if (code.isNotEmpty && code != (line.codigoLibre ?? '') && companyId != null) {
      final result = await _searchProducts(companyId: companyId, search: code);
      _checkSession(result);
      if (companyId != _companyId) return (problem: null, info: null);
      if (result.isRight) {
        final match = result.right.where((p) => p.codigo.trim().toLowerCase() == code.toLowerCase()).firstOrNull;
        if (match != null) {
          // La línea pudo moverse mientras se buscaba: se vuelve a ubicar por identidad.
          final at = lines.indexWhere((l) => identical(l.product, line.product));
          if (at == -1) return (problem: null, info: null);
          final outcome = _addCatalogInstead(match, line.cantidad, line.precio);
          if (outcome.problem != null) return outcome;
          lines = [...lines]..removeWhere((l) => identical(l.product, line.product));
          notifyListeners();
          return outcome;
        }
      }
    }

    final at = lines.indexWhere((l) => identical(l.product, line.product));
    if (at == -1) return (problem: null, info: null);
    lines = [...lines]..[at] = line.conTextoLibre(descripcion: descripcion, codigo: code);
    submitError = null;
    notifyListeners();
    return (problem: null, info: null);
  }

  ({String? problem, String? info}) _addCatalogInstead(SaleProductEntity match, int cantidad, double precio) {
    final warehouse = warehouseId;
    final max = warehouse == null ? null : match.maximoEn(warehouse);
    // Mismo criterio que al elegir el producto en el buscador: sin stock no se vende (salvo
    // servicios y "vender sin stock").
    if (max != null && max <= 0) {
      return (
        problem: '${match.codigo} está en el catálogo pero no tiene stock en este almacén, así que no se puede '
            'vender como ítem libre. Ingresa stock o activa "vender sin stock" en el producto.',
        info: null,
      );
    }
    // Si ya estaba en la venta se suma la cantidad; si no, se conserva el precio escrito (si lo hay).
    final yaEstaba = lines.any((l) => l.product.id == match.id);
    final problem = addProduct(match, cantidad: cantidad, precio: yaEstaba || precio <= 0 ? null : precio);
    if (problem != null) return (problem: problem, info: null);
    return (problem: null, info: '${match.codigo} ya está en el catálogo: se agregó como producto normal.');
  }

  void removeLine(int index) {
    if (index < 0 || index >= lines.length) return;
    lines = [...lines]..removeAt(index);
    notifyListeners();
  }

  /// Devuelve a la venta una línea que se quitó (el "Deshacer" de la pantalla), en su lugar o al
  /// final si la lista cambió. Si el producto ya está en la venta no la repite.
  void restoreLine(int index, SaleLineEntity line) {
    final already = line.esLibre ? false : lines.any((l) => !l.esLibre && l.product.id == line.product.id);
    if (already) return;
    final at = index < 0 ? 0 : (index > lines.length ? lines.length : index);
    lines = [...lines]..insert(at, line);
    submitError = null;
    notifyListeners();
  }

  /// Problema de una línea con el almacén y precio actuales (para marcarla en pantalla).
  String? lineProblem(SaleLineEntity line) {
    // A S/ 0 sí se vende (regalos, merchandising), como en la web.
    if (line.precio < 0) return 'El precio no puede ser negativo';
    final warehouse = warehouseId;
    final max = warehouse == null ? null : line.product.maximoEn(warehouse);
    if (max != null && line.cantidad > max) {
      return stockInsuficiente(max, line.product);
    }
    return null;
  }

  void clearDraft() {
    final keepWarehouse = warehouseId;
    _resetDraft();
    warehouseId = keepWarehouse;
    priceListId = _pick(priceLists.map((p) => p.id).toList(), _defaultPriceListId);
    notifyListeners();
  }

  /// Pasa una cotización a la pantalla de venta para culminarla (se emite la venta) o editarla (se
  /// elige "Cotización" y se guarda): carga su cliente, almacén, lista de precios y líneas, con los
  /// precios con los que se cotizó. Si la reserva de stock sigue vigente, lo reservado cuenta como
  /// disponible, como en la web. Devuelve el motivo si no se pudo, o `null`.
  Future<String?> loadFromQuote(DocumentEntity quote) async {
    final draft = quote.quoteDraft;
    final companyId = _companyId;
    if (draft == null) return 'No se pudo leer la cotización';
    if (companyId == null) return 'No hay una empresa activa';

    quoteLoading = true;
    quoteError = null;
    notifyListeners();

    String? fail(String message) {
      quoteLoading = false;
      quoteError = message;
      notifyListeners();
      return message;
    }

    await ensureLoaded();
    if (warehouses.isEmpty) return fail(error ?? 'No se pudieron cargar los datos de la venta');

    // Cada producto se vuelve a pedir para tener su stock y sus precios de hoy.
    final results = await Future.wait([
      for (final l in draft.lines) _searchProducts(companyId: companyId, search: l.codigo),
    ]);

    final vencimiento = quote.vencimientoStock;
    final vigente = quote.reservado == true &&
        vencimiento != null &&
        vencimiento.add(const Duration(days: 1)).isAfter(_now());

    final reserved = <int, int>{};
    for (final l in draft.lines) {
      reserved[l.productId] = (reserved[l.productId] ?? 0) + l.cantidad;
    }

    final loaded = <SaleLineEntity>[];
    for (var i = 0; i < draft.lines.length; i++) {
      final l = draft.lines[i];
      final result = results[i];
      if (result.isLeft) {
        _checkSession(result);
        return fail(result.left.message);
      }

      var product = result.right.where((p) => p.id == l.productId).firstOrNull ??
          SaleProductEntity(id: l.productId, codigo: l.codigo, name: l.name, marca: l.marca);
      if (vigente) {
        product = product.copyWith(stockPorAlmacen: {
          ...product.stockPorAlmacen,
          draft.warehouseId: product.stockEn(draft.warehouseId) + (reserved[l.productId] ?? 0),
        });
      }

      // Un mismo producto en dos líneas se junta en una (la venta lleva una línea por producto).
      // Si traían descuentos distintos, la línea junta queda con la suma de los montos descontados.
      final at = loaded.indexWhere((x) => x.product.id == l.productId);
      final line = SaleLineEntity(
        product: product,
        cantidad: l.cantidad,
        precio: l.precio,
        dto: l.dto,
        dtoFijo: l.dtoFijo,
      );
      if (at >= 0) {
        final a = loaded[at];
        final cantidad = a.cantidad + l.cantidad;
        final mismoPorcentaje = !a.dtoFijo && !line.dtoFijo && a.dto == line.dto;
        loaded[at] = mismoPorcentaje || (a.montoDto + line.montoDto) <= 0
            ? a.copyWith(cantidad: cantidad)
            : a.copyWith(cantidad: cantidad, dtoFijo: true, dto: a.montoDto + line.montoDto);
      } else {
        loaded.add(line);
      }
    }

    tipoDocumento = SaleDocumentType.ticket;
    client = draft.client;
    warehouseId = warehouses.any((w) => w.id == draft.warehouseId) ? draft.warehouseId : warehouseId;
    if (priceLists.any((p) => p.id == draft.priceListId)) {
      priceListId = draft.priceListId;
      _listaElegidaAMano = true;
    }
    lines = loaded;
    observaciones = draft.observaciones ?? '';
    sinDocumento = false;
    submitError = null;
    fromQuote = quote;
    quoteLoading = false;
    notifyListeners();
    return null;
  }

  /// Deja de trabajar con la cotización y limpia la venta (el botón "Cancelar" de la web).
  void cancelQuote() {
    final keepWarehouse = warehouseId;
    _resetDraft();
    warehouseId = keepWarehouse;
    priceListId = _pick(priceLists.map((p) => p.id).toList(), _defaultPriceListId);
    notifyListeners();
  }

  /// Revisa el borrador antes de pedir confirmación. Deja el motivo en [submitError].
  bool prepare() {
    submitError = CreateSaleUseCase.validate(form, withPayments: false);
    notifyListeners();
    return submitError == null;
  }

  /// Registra la venta o la cotización. Si sale bien, deja el borrador limpio para la siguiente.
  /// [checkout] (fecha, entrega y pagos del modal "Crear venta") es obligatorio en una venta;
  /// [reservarStock] y [vencimientoStock] solo valen para cotizaciones.
  Future<bool> submit({
    SaleCheckoutEntity? checkout,
    bool reservarStock = false,
    DateTime? vencimientoStock,
  }) async {
    final companyId = _companyId;
    final userId = _userId;
    if (companyId == null || userId == null || submitting) return false;

    submitting = true;
    submitError = null;
    notifyListeners();

    final result = await _createSale(
      companyId: companyId,
      userId: userId,
      form: _buildForm(
        checkout: checkout,
        reservarStock: reservarStock,
        vencimientoStock: vencimientoStock,
      ),
    );

    submitting = false;
    var ok = false;
    result.fold(
      (failure) {
        // Un rechazo del backend (400/422) revierte todo, se puede reintentar.
        // Una caída de red o un error del servidor puede haber dejado la venta registrada.
        final incierto = failure is NetworkFailure || failure is ServerFailure || failure is UnknownFailure;
        submitError = incierto
            ? '${failure.message}. Antes de reintentar, revisa en Documentos si ${tipoDocumento.esCotizacion ? 'la cotización' : 'la venta'} ya quedó registrada.'
            : failure.message;
        if (failure is AuthenticationFailure) _onSessionExpired?.call();
        // Si no se sabe si quedó registrada, la lista de Documentos también se vuelve a pedir.
        if (incierto) _onDocumentsChanged?.call();
      },
      (sale) {
        lastSale = sale;
        ok = true;
        _onDocumentsChanged?.call();
      },
    );
    if (ok) clearDraft();
    notifyListeners();
    return ok;
  }
}
