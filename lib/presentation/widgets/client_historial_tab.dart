part of 'client_record_form.dart';

/// Pestaña "Historial" de Editar cliente: cada cambio de sus datos con el valor anterior y el nuevo, quién y cuándo (la
/// misma de la web).
class _HistorialTab extends StatefulWidget {
  final ClienteLogisticaRepository repo;
  final int clientId;

  const _HistorialTab({required this.repo, required this.clientId});

  @override
  State<_HistorialTab> createState() => _HistorialTabState();
}

class _HistorialTabState extends State<_HistorialTab> {
  static final _cuando = DateFormat('dd/MM/yyyy h:mm a');

  late Future<Either<Failure, List<CambioCliente>>> _pedido = widget.repo.historial(widget.clientId);

  @override
  Widget build(BuildContext context) => FutureBuilder<Either<Failure, List<CambioCliente>>>(
    future: _pedido,
    builder: (context, snapshot) {
      final r = snapshot.data;
      if (snapshot.connectionState != ConnectionState.done || r == null) return const AppSkeletonForm(fields: 3);
      if (r.isLeft) {
        return AppEmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'No se pudo cargar el historial',
          message: r.left.message,
          action: AppButton(
            label: 'Reintentar',
            icon: Icons.refresh,
            onPressed: () => setState(() {
              _pedido = widget.repo.historial(widget.clientId);
            }),
          ),
        );
      }
      if (r.right.isEmpty) {
        return const AppEmptyState(icon: Icons.history, title: 'No hay cambios registrados todavía');
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final c in r.right) Padding(padding: const EdgeInsets.only(bottom: 10), child: _fila(context, c)),
        ],
      );
    },
  );

  Widget _fila(BuildContext context, CambioCliente c) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final oscuro = theme.brightness == Brightness.dark;
    final gris = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final verde = oscuro ? const Color(0xFF4ADE80) : const Color(0xFF15803D);

    Widget valor(String? texto, Color fondo, Color color) => Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(8)),
      child: Text(texto ?? '—', style: theme.textTheme.bodySmall?.copyWith(color: color)),
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(c.campo, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          if (c.creacion)
            Text('Registro del cliente en el sistema', style: gris)
          else ...[
            const SizedBox(height: 4),
            Text('Antes', style: gris),
            const SizedBox(height: 3),
            valor(c.anterior, scheme.surfaceContainerHigh, scheme.onSurfaceVariant),
            const SizedBox(height: 6),
            Text('Ahora', style: gris),
            const SizedBox(height: 3),
            valor(c.nuevo, verde.withValues(alpha: 0.1), verde),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.person_outline, size: 16, color: scheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(child: Text(c.usuario ?? '—', style: gris)),
            ],
          ),
          if (c.fecha != null) ...[
            const SizedBox(height: 3),
            Row(
              children: [
                Icon(Icons.schedule, size: 16, color: scheme.onSurfaceVariant),
                const SizedBox(width: 6),
                Text(_cuando.format(c.fecha!).toLowerCase(), style: gris),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
