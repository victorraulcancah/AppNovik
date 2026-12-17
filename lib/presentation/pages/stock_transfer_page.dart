import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/entities/other_document_entity.dart';
import '../../domain/entities/stock_manage_entity.dart';
import '../components/components.dart';
import '../providers/auth_provider.dart';
import '../providers/other_documents_provider.dart';
import '../providers/stock_provider.dart';
import '../providers/traslados_por_recibir_provider.dart';
import '../utils/success_snack.dart';
import 'traslados_por_recibir_page.dart';
import '../widgets/other_document_modals.dart';
import '../widgets/sale_line_card.dart';
import '../widgets/stock_product_picker.dart';

/// "Transferir Stock" de la web: se elige el almacén de origen y el de destino, se buscan los
/// productos y cuántas unidades salen de cada uno, y al confirmar se crea el traslado
/// (`POST /stock-transfer`).
class StockTransferPage extends StatefulWidget {
  /// Como módulo del menú "Más" (sin flecha para volver, con el encabezado de la app) en vez de pantalla suelta.
  final bool embedded;
  const StockTransferPage({super.key, this.embedded = false});

  @override
  State<StockTransferPage> createState() => _StockTransferPageState();
}

class _StockTransferPageState extends State<StockTransferPage> {
  int? _from;
  int? _to;
  List<StockTransferLine> _lines = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _from = context.read<StockProvider>().warehouseId;
    // Como módulo del menú puede abrirse antes de que el stock haya cargado sus almacenes.
    if (widget.embedded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.read<StockProvider>().ensureLoaded();
      });
    }
    // Los traslados por recibir (el botón de arriba) se piden al entrar, como en la web.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<TrasladosPorRecibirProvider?>()?.cargar();
    });
  }

  Future<void> _abrirPorRecibir() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TrasladosPorRecibirPage()));
    // Al volver, el número del botón ya es el de ahora.
    if (mounted) context.read<TrasladosPorRecibirProvider?>()?.cargar();
  }

  String _nameOf(int? id) {
    for (final w in context.read<StockProvider>().warehouses) {
      if (w.id == id) return w.name;
    }
    return '';
  }

  /// Las líneas cuyo producto no está en el almacén de origen no se transfieren (la web las
  /// pinta de rojo).
  bool _considered(StockTransferLine l) => _from != null && l.product.existeEn(_from!);

  double _max(StockTransferLine l) => _from == null ? 0 : l.product.stockEn(_from!);

  bool _valid(StockTransferLine l) => l.cantidad >= 1 && l.cantidad <= _max(l);

  List<StockTransferLine> get _toSend => _lines.where(_considered).toList();

  bool get _canSave =>
      !_saving &&
      _from != null &&
      _to != null &&
      _from != _to &&
      _toSend.isNotEmpty &&
      _toSend.every(_valid);

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _changeFrom(int? id) {
    setState(() {
      _from = id;
      // No se puede transferir al mismo almacén.
      if (_to == id) _to = null;
      // Si la cantidad pedida supera lo que hay en el nuevo origen, baja a lo que hay.
      _lines = [
        for (final l in _lines)
          if (id != null && l.product.existeEn(id) && l.cantidad > l.product.stockEn(id))
            l.copyWith(cantidad: l.product.stockEn(id))
          else
            l,
      ];
    });
  }

  /// El buscador de Ventas, con lo que hay en el origen y en el destino. Solo agrega productos con stock en el
  /// origen, como la web.
  Future<void> _buscar() async {
    final from = _from;
    final to = _to;
    if (from == null || to == null) return;
    final elegidos = await showStockProductPicker(
      context,
      search: context.read<StockProvider>().searchProducts,
      warehouseId: from,
      confirmLabel: 'Agregar productos',
      traslado: (
        from: from,
        fromName: _nameOf(from),
        to: to,
        toName: _nameOf(to),
        agregados: {for (final l in _lines) l.product.id},
      ),
    );
    if (!mounted || elegidos.isEmpty) return;
    setState(() {
      _lines = [
        ..._lines,
        for (final p in elegidos)
          if (!_lines.any((l) => l.product.id == p.id)) StockTransferLine(product: p),
      ];
    });
  }

  Widget _almacenes(StockProvider stock) {
    final origen = AppDropdownField<int>(
      key: ValueKey('origen-$_from'),
      label: 'Desde',
      value: _from,
      items: [
        for (final w in stock.warehouses)
          DropdownMenuItem(value: w.id, child: Text(w.name, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: _saving ? null : _changeFrom,
    );
    final destino = AppDropdownField<int>(
      key: ValueKey('destino-$_to-$_from'),
      label: 'Hacia',
      value: _to,
      // El destino no puede ser el origen.
      items: [
        for (final w in stock.warehouses)
          if (w.id != _from)
            DropdownMenuItem(value: w.id, child: Text(w.name, overflow: TextOverflow.ellipsis)),
      ],
      onChanged: _saving ? null : (id) => setState(() => _to = id),
    );
    // Lado a lado, con la flecha, como la muestra del cliente; con poco ancho o letra grande, uno bajo el otro.
    final escala = MediaQuery.textScalerOf(context).scale(1);
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth / escala < 300
          ? Column(children: [origen, const SizedBox(height: 12), destino])
          : Row(
              children: [
                Expanded(child: origen),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(Icons.arrow_forward, size: 20),
                ),
                Expanded(child: destino),
              ],
            ),
    );
  }

  void _change(StockTransferLine line) {
    setState(() {
      _lines = [for (final l in _lines) if (l.product.id == line.product.id) line else l];
    });
  }

  void _remove(StockTransferLine line) {
    setState(() => _lines = [for (final l in _lines) if (l.product.id != line.product.id) l]);
  }

  bool get _showAmounts {
    final roles = context.read<AuthProvider>().session?.roles ?? const [];
    return !roles.any((r) => r.toLowerCase() == 'jefe de almacén');
  }

  Future<void> _transfer() async {
    final confirmed = await showAppConfirm(
      context,
      title: 'Confirmar',
      message: '¿Desea confirmar la Transferencia de Stock?',
      subtitle: '${_nameOf(_from)} → ${_nameOf(_to)}',
      confirmLabel: 'Confirmar',
      tone: AppModalTone.normal,
    );
    if (!confirmed || !mounted) return;

    setState(() => _saving = true);
    final result = await context.read<StockProvider>().transferStock(
          from: _from,
          to: _to,
          lines: _toSend,
        );
    if (!mounted) return;
    setState(() => _saving = false);

    if (result.isLeft) return _snack(result.left.message);

    final document = result.right;
    // Si ya se miraron los traslados en Documentos, la lista se actualiza con el nuevo.
    final others = context.read<OtherDocumentsProvider?>();
    if (others != null && others.stateOf(OtherDocumentKind.traslado).loadedOnce) {
      others.refresh(OtherDocumentKind.traslado);
    }
    showSuccessSnack(context, 'Stock Transferido');
    // El traslado nuevo queda pendiente: entra a "Por recibir".
    context.read<TrasladosPorRecibirProvider?>()?.cargar();
    setState(() {
      _lines = [];
      _to = null;
    });
    await showOtherDocumentDetail(context, document, showAmounts: _showAmounts);
    // En el menú no hay a dónde volver: queda limpia para el siguiente traslado.
    if (mounted && !widget.embedded) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final stock = context.watch<StockProvider>();
    // Los almacenes pueden llegar después de abrir la pantalla (como módulo del menú): se toma el que se esté viendo.
    _from ??= stock.warehouseId;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final porRecibir = context.watch<TrasladosPorRecibirProvider?>()?.traslados.length ?? 0;

    // Sale solo si hay algo pendiente, como en la web (pedido del cliente, 15/12).
    final botonPorRecibir = porRecibir > 0
        ? _BotonPorRecibir(cuenta: porRecibir, onPressed: _saving ? null : _abrirPorRecibir)
        : null;

    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(title: const Text('Transferir stock'), actions: [?botonPorRecibir]),
      body: SafeArea(
        // Como módulo, el encabezado ya cuida el borde de arriba.
        top: !widget.embedded,
        child: Column(
          children: [
            if (widget.embedded)
              AppPageHeader(
                icon: Icons.swap_horiz,
                title: 'Transferir stock',
                subtitle: 'Mueve productos entre almacenes.',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [?botonPorRecibir, const AppAccountMenu()],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _almacenes(stock),
                  const SizedBox(height: 12),
                  // No se busca hasta saber de qué almacén sale y a cuál va (pedido del cliente, 15/12).
                  Opacity(
                    opacity: _from != null && _to != null ? 1 : 0.55,
                    child: AppPickerField(
                      key: const ValueKey('buscar-producto'),
                      label: 'Buscar producto',
                      value: _from == null
                          ? 'Elige primero el almacén de origen'
                          : _to == null
                          ? 'Elige primero a qué almacén envías'
                          : 'Producto',
                      icon: Icons.manage_search,
                      onTap: _from != null && _to != null && !_saving ? _buscar : null,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _lines.isEmpty
                  ? AppEmptyState(
                      icon: Icons.swap_horiz,
                      title: 'Aún no hay productos',
                      message: _to == null
                          ? 'Elige a qué almacén vas a enviar y luego busca los productos.'
                          : 'Busca los productos del almacén de origen y agrégalos.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      itemCount: _lines.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, i) {
                        final line = _lines[i];
                        return TransferLineCard(
                          key: ValueKey('linea-${line.product.id}'),
                          line: line,
                          considered: _considered(line),
                          from: _from,
                          fromName: _nameOf(_from),
                          to: _to,
                          toName: _nameOf(_to),
                          enabled: !_saving,
                          onChanged: _change,
                          onRemove: () => _remove(line),
                        );
                      },
                    ),
            ),
            Material(
              color: scheme.surfaceContainerLowest,
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: AppButton(
                  label: 'Transferir',
                  icon: Icons.swap_horiz,
                  loading: _saving,
                  onPressed: _canSave ? _transfer : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Por recibir" con su cuenta: los traslados que esperan a este almacén. Celeste, como en la web. Solo el ícono y el
/// número (con el texto el título "Transferir stock" se cortaba en un teléfono angosto); el nombre sale al mantener
/// apretado y lo lee el lector de pantalla.
class _BotonPorRecibir extends StatelessWidget {
  final int cuenta;
  final VoidCallback? onPressed;
  const _BotonPorRecibir({required this.cuenta, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    const celeste = Color(0xFF0284C7);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Tooltip(
        message: 'Por recibir',
        child: Semantics(
          button: true,
          label: 'Por recibir, $cuenta',
          excludeSemantics: true,
          child: Material(
            color: celeste.withValues(alpha: dark ? 0.22 : 0.10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(color: celeste.withValues(alpha: 0.5)),
            ),
            child: InkWell(
              key: const ValueKey('por-recibir'),
              borderRadius: BorderRadius.circular(10),
              onTap: onPressed,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.inventory_2_outlined, size: 20, color: dark ? const Color(0xFF7DD3FC) : celeste),
                    const SizedBox(width: 8),
                    Container(
                      constraints: const BoxConstraints(minWidth: 20),
                      height: 20,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: celeste, borderRadius: BorderRadius.circular(10)),
                      child: Text(
                        '$cuenta',
                        style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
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

