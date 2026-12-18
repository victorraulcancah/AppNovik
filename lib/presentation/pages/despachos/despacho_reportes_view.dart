import 'package:flutter/material.dart';

import '../../../domain/entities/despacho_reporte_entity.dart';
import '../../components/components.dart';
import 'despacho_agencia_registro.dart' show DespachoEncabezadoVolver;
import 'despacho_reporte_incidencias.dart';
import 'despacho_reporte_productividad.dart';
import 'despacho_reporte_resumen.dart';
import 'despacho_reporte_widgets.dart';

/// Atajos del periodo, los mismos de la web: "Este mes", "Este año" y el rango de meses. El reporte va por meses (el
/// servidor solo entiende meses), así que no hay rangos de días.
enum _Atajo {
  esteMes('Este mes'),
  esteAnio('Este año'),
  elegir('Elegir meses');

  final String label;
  const _Atajo(this.label);

  PeriodoMeses? get periodo {
    final hoy = DateTime.now();
    return switch (this) {
      _Atajo.esteMes => PeriodoMeses(hoy, hoy),
      // Como la web: de enero a diciembre del año en curso.
      _Atajo.esteAnio => PeriodoMeses(DateTime(hoy.year, 1), DateTime(hoy.year, 12)),
      _Atajo.elegir => null,
    };
  }
}

/// El primer mes que se ofrece al elegir el rango (la web no pone límite hacia atrás).
final _primerMes = DateTime(2020, 1);

/// Los reportes en una pantalla completa con su encabezado y la flecha para volver ("Acciones" de Despachos). Con
/// [incidenciasDe], abre directo las incidencias de los auxiliares o los choferes (el Inicio del jefe de almacén), en los
/// meses de [periodo].
Future<void> showDespachoReportes(
  BuildContext context, {
  TipoProductividad? incidenciasDe,
  PeriodoMeses? periodo,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DespachoEncabezadoVolver(
            titulo: 'Reportes de despacho',
            subtitulo: 'Resumen, productividad e incidencias',
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: DespachoReportesView(incidenciasDe: incidenciasDe, periodo: periodo),
            ),
          ),
        ],
      ),
    ),
  ),
);

/// Cuerpo de los reportes de la Gestión de despachos (pedido del cliente, "reporte despacho"; la web es
/// `reporte-despachos.tsx`): Resumen, Productividad e Incidencias, con el periodo (por meses) y la persona arriba,
/// compartidos por las tres. La persona no aplica a Incidencias (como en la web). No lleva encabezado de página: lo
/// pone [showDespachoReportes].
class DespachoReportesView extends StatefulWidget {
  /// Abre en Incidencias, solo con las de esa parte.
  final TipoProductividad? incidenciasDe;

  /// Los meses con los que abre; sin elegir, el actual.
  final PeriodoMeses? periodo;

  const DespachoReportesView({super.key, this.incidenciasDe, this.periodo});

  @override
  State<DespachoReportesView> createState() => _DespachoReportesViewState();
}

class _DespachoReportesViewState extends State<DespachoReportesView> {
  final _tabs = AppTabsController();
  late PeriodoMeses _periodo = widget.periodo ?? PeriodoMeses.esteMes();
  int? _persona;

  /// Las personas que trabajan en el despacho (las manda el servidor con el Resumen y la Productividad).
  List<PersonaReporte> _personas = const [];

  /// Cada pestaña se arma (y pide sus datos) la primera vez que se abre; luego queda montada con lo que tenía.
  late final _abiertas = <int>{_tabs.index};

  @override
  void initState() {
    super.initState();
    if (widget.incidenciasDe != null) _tabs.select(2);
    _tabs.addListener(_cambioPestana);
  }

  @override
  void dispose() {
    _tabs.removeListener(_cambioPestana);
    _tabs.dispose();
    super.dispose();
  }

  void _cambioPestana() => setState(() => _abiertas.add(_tabs.index));

  void _recibirPersonas(List<PersonaReporte> personas) {
    if (!mounted || personas.isEmpty) return;
    setState(() => _personas = personas);
  }

  void _elegirAtajo(_Atajo atajo) async {
    final periodo = atajo.periodo ?? await _elegirMeses();
    if (periodo == null || !mounted) return;
    setState(() => _periodo = periodo);
  }

  /// Como la web, el atajo marcado sale del periodo: "Este mes", "Este año" o, si no es ninguno, el rango elegido.
  _Atajo get _atajo {
    if (_periodo == _Atajo.esteMes.periodo) return _Atajo.esteMes;
    if (_periodo == _Atajo.esteAnio.periodo) return _Atajo.esteAnio;
    return _Atajo.elegir;
  }

  /// Ventana para elegir el mes inicial y el final: desde enero de 2020 hasta el mes en curso (la web no deja meses
  /// futuros).
  Future<PeriodoMeses?> _elegirMeses() async {
    final hoy = DateTime(DateTime.now().year, DateTime.now().month);
    final meses = [for (var m = hoy; !m.isBefore(_primerMes); m = DateTime(m.year, m.month - 1)) m];
    DateTime ajustar(DateTime d) => d.isAfter(meses.first) ? meses.first : (d.isBefore(meses.last) ? meses.last : d);
    final desde = ValueNotifier<DateTime>(ajustar(_periodo.desde));
    final hasta = ValueNotifier<DateTime>(ajustar(_periodo.hasta));
    final opciones = [for (final m in meses) DropdownMenuItem(value: m, child: Text(mesLargo(m)))];

    final ok = await showAppModal(
      context,
      title: 'Elegir meses',
      subtitle: 'El reporte va por meses: uno, varios o el año',
      icon: Icons.date_range_outlined,
      primaryLabel: 'Aplicar',
      child: Column(
        children: [
          AppDropdownField<DateTime>(
            label: 'Desde',
            value: desde.value,
            items: opciones,
            onChanged: (v) => desde.value = v ?? desde.value,
          ),
          const SizedBox(height: 16),
          AppDropdownField<DateTime>(
            label: 'Hasta',
            value: hasta.value,
            items: opciones,
            onChanged: (v) => hasta.value = v ?? hasta.value,
          ),
        ],
      ),
    );
    // Nadie escucha estos notificadores (los menús guardan su propio valor): se pueden liberar ya.
    final a = desde.value;
    final b = hasta.value;
    desde.dispose();
    hasta.dispose();
    if (ok != true) return null;
    // Si se eligieron al revés, se ordenan (el servidor hace lo mismo).
    return a.isAfter(b) ? PeriodoMeses(b, a) : PeriodoMeses(a, b);
  }

  Future<void> _elegirPersona() async {
    if (_personas.isEmpty) {
      avisar(context, 'Todavía no hay personas para elegir');
      return;
    }
    final elegido = await showAppSelectOne(
      context,
      title: 'Persona',
      subtitle: 'Los pedidos que trabajó; sin elegir, todos',
      icon: Icons.person_outline,
      options: [for (final p in _personas) (id: p.id, name: p.name)],
      selected: _persona,
    );
    if (elegido == null || !mounted) return;
    setState(() => _persona = elegido.id);
  }

  String get _textoPeriodo => _periodo.desde == _periodo.hasta
      ? mesLargo(_periodo.desde)
      : '${mesCorto(_periodo.desde)} – ${mesCorto(_periodo.hasta)}';

  @override
  Widget build(BuildContext context) {
    // Sin íconos: así las tres caben en un celular sin deslizar la barra.
    const tabs = [
      AppTabItem(label: 'Resumen', child: SizedBox.shrink()),
      AppTabItem(label: 'Productividad', child: SizedBox.shrink()),
      AppTabItem(label: 'Incidencias', child: SizedBox.shrink()),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTabBar(tabs: tabs, controller: _tabs),
        _atajos(),
        ListenableBuilder(listenable: _tabs, builder: (context, _) => _filaPeriodo()),
        Expanded(
          child: ListenableBuilder(
            listenable: _tabs,
            // Las tres apiladas: la que no se ve conserva su scroll y sus datos.
            builder: (context, _) => IndexedStack(
              index: _tabs.index,
              children: [
                _abiertas.contains(0)
                    ? DespachoReporteResumen(periodo: _periodo, personaId: _persona, onPersonas: _recibirPersonas)
                    : const SizedBox.shrink(),
                _abiertas.contains(1)
                    ? DespachoReporteProductividad(periodo: _periodo, personaId: _persona, onPersonas: _recibirPersonas)
                    : const SizedBox.shrink(),
                _abiertas.contains(2)
                    ? DespachoReporteIncidencias(periodo: _periodo, tipo: widget.incidenciasDe)
                    : const SizedBox.shrink(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _atajos() {
    return SizedBox(
      height: 56,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        itemCount: _Atajo.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final atajo = _Atajo.values[i];
          final elegir = atajo == _Atajo.elegir;
          return ChoiceChip(
            label: Text(atajo.label),
            avatar: elegir ? const Icon(Icons.date_range, size: 18) : null,
            selected: _atajo == atajo,
            showCheckmark: false,
            onSelected: (_) => _elegirAtajo(atajo),
          );
        },
      ),
    );
  }

  /// El periodo consultado y, salvo en Incidencias, la persona. La fila mide lo mismo en las tres pestañas.
  Widget _filaPeriodo() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final conPersona = _tabs.index != 2;
    final nombre = _personas.where((p) => p.id == _persona).map((p) => p.name).firstOrNull;
    return SizedBox(
      height: 48,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
        child: LayoutBuilder(
          // La persona ocupa como mucho poco más de la mitad: el periodo siempre se ve.
          builder: (context, constraints) => Row(
            children: [
              Icon(Icons.calendar_month_outlined, size: 18, color: scheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _textoPeriodo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (conPersona)
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.55),
                  child: _persona == null
                      ? TextButton.icon(
                          style: despachoEnlace(context),
                          onPressed: _elegirPersona,
                          icon: const Icon(Icons.person_outline, size: 18),
                          label: const Text('Todas las personas', maxLines: 1, overflow: TextOverflow.ellipsis),
                        )
                      : InputChip(
                          avatar: const Icon(Icons.person, size: 18),
                          label: Text(nombre ?? 'Persona', maxLines: 1, overflow: TextOverflow.ellipsis),
                          onPressed: _elegirPersona,
                          onDeleted: () => setState(() => _persona = null),
                          deleteButtonTooltipMessage: 'Quitar',
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
