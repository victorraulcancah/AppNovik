import 'package:flutter/material.dart';

import '../../../domain/entities/despacho_inicio_entity.dart';
import '../../widgets/inicio_widgets.dart';
import 'despacho_agencia_registro.dart' show DespachoEncabezadoVolver;
import 'despacho_inicio_widgets.dart';
import 'despacho_reporte_widgets.dart';

/// "Mi equipo" del jefe de almacén (video del cliente "equipo jefe almacén"): todos los auxiliares o choferes con sus
/// cifras; al tocar uno se abre su detalle.
Future<void> showDespachoEquipo(
  BuildContext context, {
  required ParteDespacho parte,
  required PeriodoDespacho periodo,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => _EquipoPage(parte: parte, periodo: periodo),
  ),
);

/// El detalle de un trabajador: lo mismo que ve él, más sus incidencias.
Future<void> showDespachoTrabajador(
  BuildContext context,
  TrabajadorEquipo trabajador, {
  required ParteDespacho parte,
  required PeriodoDespacho periodo,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => _TrabajadorPage(trabajador: trabajador, parte: parte, periodo: periodo),
  ),
);

Widget _pagina({required String titulo, String? subtitulo, required Widget child}) => Scaffold(
  body: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      DespachoEncabezadoVolver(titulo: titulo, subtitulo: subtitulo),
      Expanded(child: SafeArea(top: false, child: child)),
    ],
  ),
);

class _EquipoPage extends StatefulWidget {
  final ParteDespacho parte;
  final PeriodoDespacho periodo;
  const _EquipoPage({required this.parte, required this.periodo});

  @override
  State<_EquipoPage> createState() => _EquipoPageState();
}

class _EquipoPageState extends State<_EquipoPage> with CargaInicioDespacho {
  final _buscar = TextEditingController();

  @override
  void initState() {
    super.initState();
    periodo = widget.periodo;
    parte = widget.parte;
  }

  @override
  void dispose() {
    _buscar.dispose();
    super.dispose();
  }

  List<Widget> _lista(InicioDespacho d) {
    final theme = Theme.of(context);
    final texto = _buscar.text.trim().toLowerCase();
    final equipo = [
      for (final t in d.equipo ?? const <TrabajadorEquipo>[])
        if (t.nombre.toLowerCase().contains(texto)) t,
    ];
    return [
      // Como los demás buscadores de la app, solo dice "Buscar".
      TextField(
        controller: _buscar,
        onChanged: (_) => setState(() {}),
        textInputAction: TextInputAction.search,
        decoration: const InputDecoration(hintText: 'Buscar', prefixIcon: Icon(Icons.search)),
      ),
      Row(
        children: [
          Expanded(
            child: Text('Trabajadores', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
          ),
          Text(
            '${equipo.length} ${equipo.length == 1 ? 'integrante' : 'integrantes'}',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
      if (equipo.isEmpty)
        InicioEmpty(text: texto.isEmpty ? 'Todavía no hay trabajadores en esta parte' : 'Nadie con ese nombre')
      else
        for (final t in equipo)
          _TarjetaTrabajador(
            trabajador: t,
            parte: d.parte,
            onTap: () => showDespachoTrabajador(context, t, parte: d.parte, periodo: periodo),
          ),
    ];
  }

  @override
  Widget build(BuildContext context) =>
      _pagina(titulo: 'Mi equipo', subtitulo: 'Productividad del personal', child: armar(contenido: _lista));
}

class _TarjetaTrabajador extends StatelessWidget {
  final TrabajadorEquipo trabajador;
  final ParteDespacho parte;
  final VoidCallback onTap;

  const _TarjetaTrabajador({required this.trabajador, required this.parte, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final azul = azulDespacho(context);
    final c = trabajador.cifras;
    final almacen = parte == ParteDespacho.almacen;

    Widget cifra(String valor, String etiqueta) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(valor, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          Text(etiqueta, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
        ],
      ),
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: InicioPanel(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: despachoAzul.withValues(alpha: 0.14),
                  child: Text(
                    trabajador.nombre.characters.first,
                    style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800, color: azul),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    trabajador.nombre,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
              ],
            ),
            Divider(height: 22, color: scheme.outlineVariant.withValues(alpha: 0.6)),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                cifra(entero(c.pedidos), almacen ? 'Preparados' : 'Entregados'),
                cifra(decimal(c.porDia), 'Prom. diario'),
                almacen ? cifra(tiempoPromedio(c), 'Tiempo prom.') : cifra(entero(c.rutas), 'Rutas'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TrabajadorPage extends StatefulWidget {
  final TrabajadorEquipo trabajador;
  final ParteDespacho parte;
  final PeriodoDespacho periodo;

  const _TrabajadorPage({required this.trabajador, required this.parte, required this.periodo});

  @override
  State<_TrabajadorPage> createState() => _TrabajadorPageState();
}

class _TrabajadorPageState extends State<_TrabajadorPage> with CargaInicioDespacho {
  @override
  int? get personaId => widget.trabajador.id;

  @override
  void initState() {
    super.initState();
    periodo = widget.periodo;
    parte = widget.parte;
  }

  @override
  Widget build(BuildContext context) => _pagina(
    titulo: widget.trabajador.nombre,
    child: armar(
      contenido: (d) => [
        CifrasDespachoPanel(parte: d.parte, cifras: d.totales),
        if (d.incidencias != null) IncidenciasDespachoPanel(data: d),
        ActividadDespachoPanel(data: d),
      ],
    ),
  );
}
