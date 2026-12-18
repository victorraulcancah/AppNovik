import 'package:flutter/material.dart';

import '../../../domain/entities/despacho_inicio_entity.dart';
import '../../../domain/entities/despacho_reporte_entity.dart';
import '../../../theme/app_theme.dart';
import '../../providers/inicio_provider.dart' show InicioView;
import '../../utils/inicio_copy.dart';
import '../../widgets/inicio_widgets.dart';
import 'despacho_equipo_page.dart';
import 'despacho_inicio_widgets.dart';
import 'despacho_reporte_widgets.dart';
import 'despacho_reportes_view.dart';

/// El Inicio de quienes trabajan el despacho (PDF del cliente "dashboard auxiliar, chofer y jefe almacén"). El auxiliar
/// ve lo que preparó y el chofer lo que entregó; quien es las dos cosas cambia entre Almacén y Reparto. El jefe de
/// almacén ve lo del equipo, con las incidencias, el Top 3 y "Ver todos".
class DespachoInicioView extends StatefulWidget {
  final bool jefe;

  /// Nombre completo del usuario, para el saludo.
  final String nombre;

  const DespachoInicioView({super.key, required this.jefe, required this.nombre});

  @override
  State<DespachoInicioView> createState() => _DespachoInicioViewState();
}

class _DespachoInicioViewState extends State<DespachoInicioView> with CargaInicioDespacho {
  /// Al reporte, con las de la parte que se está viendo (pedido del cliente, 18/12) y sus meses: el reporte va por meses.
  void _verIncidencias(ParteDespacho de) {
    final rango = periodo.rango(DateTime.now());
    showDespachoReportes(
      context,
      incidenciasDe: de == ParteDespacho.almacen ? TipoProductividad.auxiliares : TipoProductividad.choferes,
      periodo: PeriodoMeses(rango.start, rango.end),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nombre = firstName(widget.nombre);
    return armar(
      saludo: _Saludo(
        nombre: nombre,
        jefe: widget.jefe,
        partes: data?.partes ?? const [],
        parte: data?.parte ?? ParteDespacho.almacen,
      ),
      contenido: (d) => [
        CifrasDespachoPanel(parte: d.parte, cifras: d.totales, equipo: d.equipo != null),
        if (d.incidencias != null) IncidenciasDespachoPanel(data: d, onTap: () => _verIncidencias(d.parte)),
        if (d.equipo case final equipo?)
          _TopEquipo(
            parte: d.parte,
            equipo: equipo,
            onVerTodos: () => showDespachoEquipo(context, parte: d.parte, periodo: periodo),
            onTrabajador: (t) => showDespachoTrabajador(context, t, parte: d.parte, periodo: periodo),
          )
        else
          _Animo(nombre: nombre, parte: d.parte),
        ActividadDespachoPanel(data: d),
      ],
    );
  }
}

/// "¡Buenas tardes, Juan!" con la frase de su puesto.
class _Saludo extends StatelessWidget {
  final String nombre;
  final bool jefe;
  final List<ParteDespacho> partes;
  final ParteDespacho parte;

  const _Saludo({required this.nombre, required this.jefe, required this.partes, required this.parte});

  static String _frase(ParteDespacho p) => p == ParteDespacho.almacen
      ? 'Tu compromiso en cada preparación y entrega hace la diferencia.'
      : 'Cada entrega realizada con seguridad y responsabilidad fortalece la confianza de nuestros clientes.';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final saludo = greetingFor(InicioView.despacho, nombre, DateTime.now().hour);
    final estilo = theme.textTheme.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.82));
    final indice = partes.indexOf(parte);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppTheme.brandDark, borderRadius: BorderRadius.circular(18)),
      child: Row(
        children: [
          Text(saludo.icon, style: const TextStyle(fontSize: 24)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  saludo.title,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: Colors.white),
                ),
                const SizedBox(height: 4),
                if (jefe)
                  Text('Sigamos liderando con eficiencia y fortaleciendo el trabajo en equipo.', style: estilo)
                else if (indice < 0)
                  Text(_frase(parte), style: estilo)
                else
                  // El alto es el de la frase más larga: al pasar de Almacén a Reparto la pantalla no se mueve.
                  IndexedStack(index: indice, children: [for (final p in partes) Text(_frase(p), style: estilo)]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "¡Sigamos avanzando, Juan!".
class _Animo extends StatelessWidget {
  final String nombre;
  final ParteDespacho parte;
  const _Animo({required this.nombre, required this.parte});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final color = dark ? const Color(0xFFFDE68A) : const Color(0xFF78350F);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF3A2F14) : const Color(0xFFFEF3D3),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Text('💪', style: TextStyle(fontSize: 22)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '¡Sigamos avanzando, $nombre!',
                  style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w800, color: color),
                ),
                const SizedBox(height: 2),
                Text(
                  parte == ParteDespacho.almacen
                      ? 'Cada pedido preparado cuenta. Sigamos mejorando nuestros resultados.'
                      : 'Cada entrega cuenta. Sigamos trabajando con compromiso y seguridad.',
                  style: theme.textTheme.bodySmall?.copyWith(color: color),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Mi equipo: los tres que más hicieron, con su medalla y su barra, y "Ver todos".
class _TopEquipo extends StatelessWidget {
  final ParteDespacho parte;
  final List<TrabajadorEquipo> equipo;
  final VoidCallback onVerTodos;
  final ValueChanged<TrabajadorEquipo> onTrabajador;

  const _TopEquipo({required this.parte, required this.equipo, required this.onVerTodos, required this.onTrabajador});

  /// Oro, plata y bronce.
  static const _medallas = [Color(0xFFD97706), Color(0xFF64748B), Color(0xFFEA580C)];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final azul = azulDespacho(context);
    final top = equipo.take(3).toList();
    final maximo = top.isEmpty ? 0 : top.first.cifras.pedidos;

    Widget fila(int i, TrabajadorEquipo t) => InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => onTrabajador(t),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: _medallas[i].withValues(alpha: 0.16)),
              child: Text(
                '${i + 1}°',
                textScaler: TextScaler.noScaling,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: HSLColor.fromColor(_medallas[i]).withLightness(dark ? 0.7 : 0.34).toColor(),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.nombre, style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                  Text(
                    '${decimal(t.cifras.porDia)} pedidos/día',
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 5),
                  InicioProgressBar(
                    percent: maximo == 0 ? 0 : t.cifras.pedidos / maximo * 100,
                    color: azul,
                    height: 4,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  entero(t.cifras.pedidos),
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: azul),
                ),
                Text('Pedidos', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
              ],
            ),
          ],
        ),
      ),
    );

    return InicioPanel(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.groups_outlined, size: 20, color: azul),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Mi equipo', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: azul),
                onPressed: onVerTodos,
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.chevron_right, size: 18),
                label: const Text('Ver todos'),
              ),
            ],
          ),
          Text(
            'Top 3 · ${parte == ParteDespacho.almacen ? 'Auxiliares' : 'Choferes'}',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          if (top.isEmpty)
            const InicioEmpty(text: 'Todavía no hay trabajadores en esta parte')
          else
            for (final (i, t) in top.indexed) fila(i, t),
        ],
      ),
    );
  }
}
