import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:provider/provider.dart';

import '../../domain/entities/tracking_entity.dart';
import '../components/components.dart';
import '../providers/reports_provider.dart';

const _mesesCortos = ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic'];
const _meses = [
  'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
  'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
];

const _verde = Color(0xFF16A34A);
const _ambar = Color(0xFFF59E0B);
const _gris = Color(0xFF94A3B8);
const _azul = Color(0xFF3B82F6);
const _naranja = Color(0xFFEA580C);

final _miles = NumberFormat('#,##0', 'en_US');
String _soles(double v) => 'S/ ${_miles.format(v.round())}';
String _cifra(double v) => _miles.format(v.round());

/// Monto corto para el eje de la gráfica: 1.2M, 850K.
String _corto(double v) {
  if (v >= 1000000) return '${(v / 1000000).toStringAsFixed(v >= 10000000 ? 0 : 1)}M';
  if (v >= 1000) return '${(v / 1000).round()}K';
  return v.round().toString();
}

/// Las tres vistas de "Evolución anual".
enum _Vista { mensual, acumulado, promedio }

/// Tracking (análisis comercial) en el celular: la venta del año mes a mes, de toda la empresa o de un solo
/// ejecutivo, cliente, marca, categoría o producto. Es el Tracking de la web sin los indicadores (pedido del
/// cliente, video "tracking": en el celular necesita ver los meses y los años, no los indicadores).
class TrackingPage extends StatefulWidget {
  const TrackingPage({super.key});

  @override
  State<TrackingPage> createState() => _TrackingPageState();
}

class _TrackingPageState extends State<TrackingPage> {
  TrackingDimension _dimension = TrackingDimension.vendedor;
  int _anio = DateTime.now().year;

  /// La fila elegida con el filtro (un ejecutivo, un cliente…); `null` = todos.
  String? _filaId;

  TrackingReport? _report;
  bool _loading = false;
  String? _error;
  int _request = 0;

  _Vista _vista = _Vista.promedio;

  /// Mes tocado en la gráfica (0-11): su cifra sale arriba de las barras.
  int? _mesTocado;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await context.read<ReportsProvider>().loadTracking(anio: _anio, dimension: _dimension);
    if (!mounted || request != _request) return;
    setState(() {
      _loading = false;
      result.fold(
        (failure) => _error = failure.message,
        (report) {
          _report = report;
          // La fila elegida puede no estar en el año nuevo (un ejecutivo que no vendía).
          if (_filaId != null && !report.filas.any((f) => f.id == _filaId)) _filaId = null;
        },
      );
    });
  }

  void _elegirDimension(TrackingDimension? value) {
    if (value == null || value == _dimension) return;
    setState(() {
      _dimension = value;
      _filaId = null;
      _mesTocado = null;
    });
    _load();
  }

  void _elegirAnio(int? value) {
    if (value == null || value == _anio) return;
    setState(() {
      _anio = value;
      _mesTocado = null;
    });
    _load();
  }

  TrackingRow? get _fila {
    final id = _filaId;
    final report = _report;
    if (id == null || report == null) return null;
    for (final f in report.filas) {
      if (f.id == id) return f;
    }
    return null;
  }

  Future<void> _abrirFiltro() async {
    final report = _report;
    if (report == null) return;
    await showAppModal(
      context,
      title: 'Elegir ${_dimension.singular}',
      subtitle: '${report.filas.length} con venta en ${report.anio}',
      icon: Icons.tune,
      primaryLabel: null,
      secondaryLabel: 'Cerrar',
      fixedHeight: true,
      child: _FilaPicker(
        report: report,
        seleccion: _filaId,
        onSelect: (id) {
          setState(() {
            _filaId = id;
            _mesTocado = null;
          });
          Navigator.of(context).pop();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Tracking'),
            Text(
              'Análisis comercial',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Elegir ${_dimension.singular}',
            onPressed: _report == null ? null : _abrirFiltro,
            icon: Badge(
              isLabelVisible: _filaId != null,
              smallSize: 8,
              child: const Icon(Icons.tune),
            ),
          ),
          const SizedBox(width: 4),
        ],
        bottom: _loading && _report != null
            ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2))
            : null,
      ),
      body: SafeArea(top: false, child: _body()),
    );
  }

  Widget _body() {
    final report = _report;
    if (report == null) {
      if (_error != null) {
        return AppEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'No se pudo cargar Tracking',
          message: _error,
          action: AppButton(label: 'Reintentar', icon: Icons.refresh, onPressed: _load),
        );
      }
      return const AppSkeletonReport();
    }

    final datos = _Datos.de(report, _fila);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          for (final child in [
            _filtros(report),
            if (_error != null) _aviso(_error!),
            _resumen(datos),
            _grafica(datos),
            _tabla(datos),
          ])
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Padding(padding: const EdgeInsets.only(bottom: 14), child: child),
              ),
            ),
        ],
      ),
    );
  }

  Widget _aviso(String texto) {
    final scheme = Theme.of(context).colorScheme;
    return Text(texto, style: TextStyle(color: scheme.error));
  }

  Widget _filtros(TrackingReport report) {
    final anios = {...report.aniosDisponibles, _anio}.toList()..sort((a, b) => b.compareTo(a));
    final fila = _fila;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: AppDropdownField<TrackingDimension>(
                key: ValueKey('dim-$_dimension'),
                label: 'Tipo de reporte',
                value: _dimension,
                items: [
                  for (final d in TrackingDimension.values) DropdownMenuItem(value: d, child: Text(d.label)),
                ],
                onChanged: _loading ? null : _elegirDimension,
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 116,
              child: AppDropdownField<int>(
                key: ValueKey('anio-$_anio-${anios.length}'),
                label: 'Año',
                value: _anio,
                items: [for (final a in anios) DropdownMenuItem(value: a, child: Text('$a'))],
                onChanged: _loading ? null : _elegirAnio,
              ),
            ),
          ],
        ),
        if (fila != null) ...[
          const SizedBox(height: 10),
          InputChip(
            avatar: const Icon(Icons.person_outline, size: 18),
            label: Text(fila.name, overflow: TextOverflow.ellipsis),
            onPressed: _abrirFiltro,
            onDeleted: () => setState(() {
              _filaId = null;
              _mesTocado = null;
            }),
            deleteButtonTooltipMessage: 'Ver todos',
          ),
        ],
      ],
    );
  }

  BoxDecoration _caja(ColorScheme scheme) => BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      );

  Widget _resumen(_Datos d) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final suave = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final cifra = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w800,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    Widget dato(String titulo, String valor, String pie) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, style: suave),
            const SizedBox(height: 6),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(valor, style: cifra)),
            const SizedBox(height: 6),
            Text(pie, style: suave, maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _caja(scheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('VENTA ACUMULADA ${d.anio}', style: suave?.copyWith(letterSpacing: 0.4)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _soles(d.acumulado),
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(d.rango, style: suave),
          const Divider(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: dato(
                  'Promedio mensual',
                  _soles(d.promedio),
                  d.mesesCerrados == 0
                      ? 'Sin meses cerrados'
                      : '${d.mesesCerrados} ${d.mesesCerrados == 1 ? 'mes cerrado' : 'meses cerrados'}',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: dato(
                  d.enCurso ? 'Venta del mes actual' : 'Venta de ${_meses[d.ultimoMes].toLowerCase()}',
                  _soles(d.meses[d.ultimoMes]),
                  '${_meses[d.ultimoMes]} · ${d.enCurso ? 'En curso' : 'Cerrado'}',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _grafica(_Datos d) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final n = d.ultimoMes + 1;

    // Lo que se dibuja según la vista: valores, colores, tope del eje y sus rótulos.
    final List<double?> valores;
    final List<Color> colores;
    final double tope;
    final List<(double, String)> ejes;
    double? referencia;
    switch (_vista) {
      case _Vista.mensual:
        valores = [for (var i = 0; i < 12; i++) i < n ? d.meses[i] : null];
        colores = [for (var i = 0; i < 12; i++) d.enCurso && i == d.ultimoMes ? _gris : _azul];
        tope = _redondearTope(valores.whereType<double>().fold(0.0, math.max));
        ejes = [for (final f in [0.0, 0.5, 1.0]) (tope * f, _corto(tope * f))];
        referencia = d.promedio > 0 ? d.promedio : null;
      case _Vista.acumulado:
        var suma = 0.0;
        valores = [
          for (var i = 0; i < 12; i++)
            if (i < n) suma += d.meses[i] else null,
        ];
        colores = [for (var i = 0; i < 12; i++) _azul];
        tope = _redondearTope(suma);
        ejes = [for (final f in [0.0, 0.5, 1.0]) (tope * f, _corto(tope * f))];
      case _Vista.promedio:
        valores = [
          for (var i = 0; i < 12; i++)
            if (i < n && d.promedio > 0) d.meses[i] / d.promedio * 100 else null,
        ];
        colores = [
          for (var i = 0; i < 12; i++)
            d.enCurso && i == d.ultimoMes
                ? _gris
                : (valores[i] ?? 0) >= 100
                    ? _verde
                    : _ambar,
        ];
        final mayor = valores.whereType<double>().fold(150.0, math.max);
        tope = (mayor / 50).ceil() * 50.0;
        ejes = [for (var p = 0.0; p <= tope; p += 50) (p, '${p.round()}%')];
        referencia = 100;
    }

    final tocado = _mesTocado;
    final detalle = tocado == null || valores[tocado] == null
        ? null
        : switch (_vista) {
            _Vista.mensual => '${_meses[tocado]} · ${_soles(d.meses[tocado])}',
            _Vista.acumulado => '${_meses[tocado]} · acumulado ${_soles(valores[tocado]!)}',
            _Vista.promedio =>
              '${_meses[tocado]} · ${valores[tocado]!.toStringAsFixed(0)}% del promedio (${_soles(d.meses[tocado])})',
          };

    final leyenda = switch (_vista) {
      _Vista.promedio => [(_verde, 'Sobre promedio'), (_ambar, 'Bajo promedio'), if (d.enCurso) (_gris, 'En curso')],
      _Vista.mensual => [(_azul, 'Venta del mes'), if (d.enCurso) (_gris, 'En curso'), (_naranja, 'Promedio')],
      _Vista.acumulado => [(_azul, 'Venta acumulada')],
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: _caja(scheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Evolución anual',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Text('${d.anio}', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: 10),
          SegmentedButton<_Vista>(
            showSelectedIcon: false,
            // Pedido del cliente (15/12): a todo el ancho de la tarjeta, con las tres opciones iguales.
            expandedInsets: EdgeInsets.zero,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 6)),
            ),
            // Pedido del cliente: cada opción en una sola línea; con letra grande se achica en vez de partirse.
            segments: [
              for (final (vista, texto) in const [
                (_Vista.mensual, 'Mensual'),
                (_Vista.acumulado, 'Acumulado'),
                (_Vista.promedio, 'Vs. promedio'),
              ])
                ButtonSegment(
                  value: vista,
                  label: FittedBox(fit: BoxFit.scaleDown, child: Text(texto, maxLines: 1, softWrap: false)),
                ),
            ],
            selected: {_vista},
            onSelectionChanged: (s) => setState(() => _vista = s.first),
          ),
          const SizedBox(height: 8),
          // Alto fijo: el texto del mes tocado no empuja la gráfica.
          SizedBox(
            height: 18,
            child: Text(
              detalle ?? 'Toca una barra para ver su monto',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: detalle == null ? scheme.onSurfaceVariant : scheme.onSurface,
                fontWeight: detalle == null ? FontWeight.w400 : FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 4),
          _MesesBarras(
            valores: valores,
            colores: colores,
            tope: tope,
            ejes: ejes,
            referencia: referencia,
            tocado: tocado,
            textColor: scheme.onSurfaceVariant,
            gridColor: scheme.outlineVariant,
            onTap: (i) => setState(() => _mesTocado = _mesTocado == i ? null : i),
          ),
          const SizedBox(height: 10),
          Center(
            child: Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                for (final (color, texto) in leyenda)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
                      const SizedBox(width: 5),
                      Text(texto, style: theme.textTheme.labelSmall),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Tope "redondo" del eje para montos: 1.2M en vez de 1,124,129.
  static double _redondearTope(double mayor) {
    if (mayor <= 0) return 1;
    final paso = math.pow(10, (math.log(mayor) / math.ln10).floor()).toDouble() / 2;
    return (mayor / paso).ceil() * paso;
  }

  Widget _tabla(_Datos d) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final encabezado = theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant);
    final normal = theme.textTheme.bodySmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final negrita = normal?.copyWith(fontWeight: FontWeight.w800);

    Widget fila(List<Widget> celdas, {bool linea = true}) => Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: linea
              ? BoxDecoration(border: Border(bottom: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6))))
              : null,
          child: Row(
            children: [
              Expanded(flex: 4, child: celdas[0]),
              Expanded(flex: 4, child: Align(alignment: Alignment.centerRight, child: celdas[1])),
              Expanded(flex: 5, child: Align(alignment: Alignment.centerRight, child: celdas[2])),
            ],
          ),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: _caja(scheme),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Resultados por mes',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Text('Soles (PEN)', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: 6),
          fila([
            Text('Mes', style: encabezado),
            Text('Ventas', style: encabezado),
            Text('Acumulado', style: encabezado),
          ]),
          for (var i = 0; i <= d.ultimoMes; i++)
            fila([
              Text(
                _meses[i],
                style: d.enCurso && i == d.ultimoMes ? normal?.copyWith(color: _azul, fontWeight: FontWeight.w600) : normal,
              ),
              Text(_cifra(d.meses[i]), style: normal?.copyWith(fontWeight: FontWeight.w600)),
              // Lo vendido de enero a ese mes.
              Text(_cifra(d.meses.take(i + 1).fold(0.0, (a, b) => a + b)), style: normal),
            ]),
          fila(
            [
              Text('Total', style: negrita),
              Text(_cifra(d.acumulado), style: negrita),
              // El acumulado de diciembre ya es el total: no se repite.
              const SizedBox.shrink(),
            ],
            linea: false,
          ),
        ],
      ),
    );
  }
}

/// Las cifras de la pantalla, sacadas de los meses del total o de la fila elegida.
class _Datos {
  final int anio;
  final List<double> meses;

  /// Índice (0-11) del último mes que se muestra: el actual si es este año, diciembre si es uno pasado.
  final int ultimoMes;

  /// Si el último mes todavía no termina (solo en el año actual).
  final bool enCurso;

  final double acumulado;

  /// Promedio de los meses cerrados con venta: el mismo criterio de la web (los meses en cero no
  /// cuentan, si no hundirían el promedio; el mes en curso tampoco).
  final double promedio;
  final int mesesCerrados;
  final String rango;

  const _Datos({
    required this.anio,
    required this.meses,
    required this.ultimoMes,
    required this.enCurso,
    required this.acumulado,
    required this.promedio,
    required this.mesesCerrados,
    required this.rango,
  });

  factory _Datos.de(TrackingReport report, TrackingRow? fila) {
    final hoy = DateTime.now();
    final meses = fila?.meses ?? report.meses;
    final enCurso = report.anio == hoy.year;
    final ultimo = enCurso ? hoy.month - 1 : 11;
    final cerrados = [
      for (var i = 0; i < (enCurso ? ultimo : 12); i++)
        if (meses[i] > 0) meses[i],
    ];
    final acumulado = meses.take(ultimo + 1).fold(0.0, (a, b) => a + b);
    return _Datos(
      anio: report.anio,
      meses: meses,
      ultimoMes: ultimo,
      enCurso: enCurso,
      acumulado: acumulado,
      promedio: cerrados.isEmpty ? 0 : cerrados.fold(0.0, (a, b) => a + b) / cerrados.length,
      mesesCerrados: cerrados.length,
      rango: enCurso
          ? 'Del 1 de enero al ${hoy.day} de ${_meses[ultimo].toLowerCase()}'
          : 'Del 1 de enero al 31 de diciembre',
    );
  }
}

/// La lista para elegir un ejecutivo (o cliente, marca…): con buscador, de mayor a menor venta del año.
class _FilaPicker extends StatefulWidget {
  final TrackingReport report;
  final String? seleccion;
  final ValueChanged<String?> onSelect;

  const _FilaPicker({required this.report, required this.seleccion, required this.onSelect});

  @override
  State<_FilaPicker> createState() => _FilaPickerState();
}

class _FilaPickerState extends State<_FilaPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final q = _query.toLowerCase();
    final filas = [
      for (final f in widget.report.filas)
        // Por nombre o, en clientes, por RUC/DNI (pedido del cliente, 15/12).
        if (f.total > 0 && (q.isEmpty || f.name.toLowerCase().contains(q) || (f.documento?.contains(q) ?? false))) f,
    ]..sort((a, b) => b.total.compareTo(a.total));
    final singular = widget.report.dimension.singular;
    final plural = singular.endsWith('a') || singular.endsWith('e') || singular.endsWith('o')
        ? '${singular}s'
        : '${singular}es';

    Widget opcion(String titulo, String? id, {String? monto, String? documento}) {
      final elegido = widget.seleccion == id;
      return ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        title: Text(
          titulo,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontWeight: elegido ? FontWeight.w700 : FontWeight.w500),
        ),
        subtitle: documento == null || documento.isEmpty ? null : Text(documento, style: theme.textTheme.bodySmall),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (monto != null) Text(monto, style: theme.textTheme.bodySmall),
            if (elegido) ...[const SizedBox(width: 8), Icon(Icons.check, size: 18, color: scheme.primary)],
          ],
        ),
        onTap: () => widget.onSelect(id),
      );
    }

    // El modal ya tiene su propio scroll: aquí va una columna simple. Con cientos de clientes o productos se
    // muestran los primeros [_maximo] y el resto se encuentra con el buscador.
    const maximo = 100;
    final mostradas = filas.take(maximo);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: widget.report.dimension == TrackingDimension.cliente ? 'Buscar por nombre o RUC/DNI' : 'Buscar',
          ),
          onChanged: (t) => setState(() => _query = t.trim()),
        ),
        const SizedBox(height: 8),
        if (q.isEmpty) opcion('Todos los $plural', null, monto: _soles(widget.report.meses.fold(0.0, (a, b) => a + b))),
        for (final f in mostradas) opcion(f.name, f.id, monto: _soles(f.total), documento: f.documento),
        if (filas.length > maximo)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'Y ${filas.length - maximo} más: escribe para buscarlos',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        if (filas.isEmpty && q.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Sin resultados', textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
          ),
      ],
    );
  }
}

/// Barras de los 12 meses con su eje, rótulos y, si hay, una línea punteada de referencia (el promedio o
/// el 100 %). Un valor `null` deja el mes sin barra (los que todavía no llegan).
class _MesesBarras extends StatelessWidget {
  final List<double?> valores;
  final List<Color> colores;
  final double tope;
  final List<(double, String)> ejes;
  final double? referencia;
  final int? tocado;
  final Color textColor;
  final Color gridColor;
  final ValueChanged<int> onTap;

  const _MesesBarras({
    required this.valores,
    required this.colores,
    required this.tope,
    required this.ejes,
    required this.referencia,
    required this.tocado,
    required this.textColor,
    required this.gridColor,
    required this.onTap,
  });

  static const _ancho = 40.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (e) {
          final util = constraints.maxWidth - _ancho;
          final i = ((e.localPosition.dx - _ancho) / (util / 12)).floor();
          if (i >= 0 && i < 12 && valores[i] != null) onTap(i);
        },
        child: CustomPaint(
          size: Size(constraints.maxWidth, 190),
          painter: _BarrasPainter(
            valores: valores,
            colores: colores,
            tope: tope,
            ejes: ejes,
            referencia: referencia,
            tocado: tocado,
            textColor: textColor,
            gridColor: gridColor,
            ancho: _ancho,
          ),
        ),
      ),
    );
  }
}

class _BarrasPainter extends CustomPainter {
  final List<double?> valores;
  final List<Color> colores;
  final double tope;
  final List<(double, String)> ejes;
  final double? referencia;
  final int? tocado;
  final Color textColor;
  final Color gridColor;
  final double ancho;

  _BarrasPainter({
    required this.valores,
    required this.colores,
    required this.tope,
    required this.ejes,
    required this.referencia,
    required this.tocado,
    required this.textColor,
    required this.gridColor,
    required this.ancho,
  });

  static const _abajo = 20.0;
  static const _arriba = 6.0;

  void _texto(Canvas canvas, String texto, Offset punto, {TextAlign align = TextAlign.right, double width = 36}) {
    final tp = TextPainter(
      text: TextSpan(text: texto, style: TextStyle(fontSize: 9.5, color: textColor)),
      textDirection: TextDirection.ltr,
      textAlign: align,
    )..layout(minWidth: width, maxWidth: width);
    tp.paint(canvas, Offset(punto.dx, punto.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final alto = size.height - _abajo - _arriba;
    double y(double v) => _arriba + alto * (1 - (v / tope).clamp(0, 1.05));

    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final (valor, rotulo) in ejes) {
      final yy = y(valor);
      canvas.drawLine(Offset(ancho, yy), Offset(size.width, yy), grid);
      _texto(canvas, rotulo, Offset(0, yy));
    }

    final columna = (size.width - ancho) / 12;
    final barra = math.min(columna * 0.64, 26.0);
    for (var i = 0; i < 12; i++) {
      final x = ancho + columna * i + (columna - barra) / 2;
      final v = valores[i];
      if (v != null && v > 0) {
        final atenuar = tocado != null && tocado != i;
        final paint = Paint()..color = atenuar ? colores[i].withValues(alpha: 0.45) : colores[i];
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTRB(x, y(v), x + barra, y(0)),
            topLeft: const Radius.circular(4),
            topRight: const Radius.circular(4),
          ),
          paint,
        );
      }
      _texto(
        canvas,
        _mesesCortos[i],
        Offset(ancho + columna * i, size.height - _abajo / 2),
        align: TextAlign.center,
        width: columna,
      );
    }

    final ref = referencia;
    if (ref != null && ref > 0) {
      final yy = y(ref);
      final punteada = Paint()
        ..color = _naranja
        ..strokeWidth = 1.5;
      for (var x = ancho; x < size.width; x += 8) {
        canvas.drawLine(Offset(x, yy), Offset(math.min(x + 4, size.width), yy), punteada);
      }
    }
  }

  @override
  bool shouldRepaint(_BarrasPainter old) =>
      old.valores != valores ||
      old.tope != tope ||
      old.tocado != tocado ||
      old.referencia != referencia ||
      old.textColor != textColor;
}
