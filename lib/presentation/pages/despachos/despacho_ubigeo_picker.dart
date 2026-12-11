import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../domain/entities/client_form_entity.dart';
import '../../components/components.dart';
import '../../providers/clients_provider.dart';
import 'despacho_tema.dart';

/// Solo el distrito, para el delivery (PDF del cliente): junta los distritos de [departamentos] (Lima y Callao) y, al
/// elegir uno, deja puestos también su departamento y su provincia. Los de fuera de las provincias de Lima y Callao
/// llevan su provincia al lado ("Mala · Cañete").
class DespachoDistritoPicker extends StatefulWidget {
  final ValueNotifier<String?> department;
  final ValueNotifier<String?> province;
  final ValueNotifier<String?> district;
  final Set<String> departamentos;
  final bool enabled;

  const DespachoDistritoPicker({
    super.key,
    required this.department,
    required this.province,
    required this.district,
    required this.departamentos,
    this.enabled = true,
  });

  @override
  State<DespachoDistritoPicker> createState() => _DespachoDistritoPickerState();
}

typedef _Distrito = ({String id, String nombre, String departamento, String provincia});

class _DespachoDistritoPickerState extends State<DespachoDistritoPicker> {
  List<_Distrito> _distritos = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _cargar());
  }

  Future<void> _cargar() async {
    if (!mounted) return;
    final clients = context.read<ClientsProvider>();
    final todos = <_Distrito>[];
    for (final departamento in widget.departamentos) {
      final provincias = await clients.provincesOf(departamento);
      if (provincias.isLeft) continue;
      final listas = await Future.wait([for (final p in provincias.right) clients.districtsOf(p.id)]);
      for (var i = 0; i < listas.length; i++) {
        if (listas[i].isLeft) continue;
        final provincia = provincias.right[i];
        final capital = const {'lima', 'callao'}.contains(provincia.name.trim().toLowerCase());
        todos.addAll([
          for (final d in listas[i].right)
            (
              id: d.id,
              nombre: capital ? d.name : '${d.name} · ${provincia.name}',
              departamento: departamento,
              provincia: provincia.id,
            ),
        ]);
      }
    }
    todos.sort((a, b) => a.nombre.compareTo(b.nombre));
    if (mounted) setState(() => _distritos = todos);
  }

  void _elegir(String? id) {
    final d = _distritos.where((x) => x.id == id).firstOrNull;
    if (d == null) return;
    widget.department.value = d.departamento;
    widget.province.value = d.provincia;
    widget.district.value = d.id;
  }

  @override
  Widget build(BuildContext context) {
    return DespachoCampo(
      etiqueta: 'Distrito',
      child: ValueListenableBuilder<String?>(
        valueListenable: widget.district,
        builder: (context, elegido, _) {
          final selected = _distritos.any((d) => d.id == elegido) ? elegido : null;
          return DropdownButtonFormField<String>(
            key: ValueKey('distrito-$selected-${_distritos.length}'),
            initialValue: selected,
            isExpanded: true,
            icon: const Icon(Icons.keyboard_arrow_down),
            hint: const Text('Seleccionar distrito'),
            items: [
              for (final d in _distritos)
                DropdownMenuItem(value: d.id, child: Text(d.nombre, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: widget.enabled && _distritos.isNotEmpty ? _elegir : null,
            validator: (v) => v == null ? 'Requerido' : null,
          );
        },
      ),
    );
  }
}

/// Departamento, provincia y distrito en cascada para la Gestión de despachos (dirección de entrega del delivery y
/// sedes de las agencias). Las listas se piden (y se guardan) con `ClientsProvider`, como en el formulario de
/// clientes; lo elegido vive en los tres notificadores, que se pueden llenar desde fuera (el despacho habitual del
/// cliente, la consulta de un RUC).
class DespachoUbigeoPicker extends StatefulWidget {
  final ValueNotifier<String?> department;
  final ValueNotifier<String?> province;
  final ValueNotifier<String?> district;

  /// Si los tres son obligatorios (se valida dentro del `Form` del modal).
  final bool required;

  /// Deshabilitado (por ejemplo, un despacho que ya no se puede editar).
  final bool enabled;

  /// El nombre de cada lista va encima (formularios de despacho), no dentro del campo.
  final bool etiquetasArriba;

  const DespachoUbigeoPicker({
    super.key,
    required this.department,
    required this.province,
    required this.district,
    this.required = false,
    this.enabled = true,
    this.etiquetasArriba = false,
  });

  @override
  State<DespachoUbigeoPicker> createState() => _DespachoUbigeoPickerState();
}

class _DespachoUbigeoPickerState extends State<DespachoUbigeoPicker> {
  List<UbigeoItemEntity> _departments = [];
  List<UbigeoItemEntity> _provinces = [];
  List<UbigeoItemEntity> _districts = [];

  ClientsProvider get _clients => context.read<ClientsProvider>();

  @override
  void initState() {
    super.initState();
    widget.department.addListener(_loadProvinces);
    widget.province.addListener(_loadDistricts);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final result = await _clients.departments();
      if (!mounted) return;
      if (result.isRight) setState(() => _departments = result.right);
      await _loadProvinces();
      await _loadDistricts();
    });
  }

  @override
  void dispose() {
    widget.department.removeListener(_loadProvinces);
    widget.province.removeListener(_loadDistricts);
    super.dispose();
  }

  Future<void> _loadProvinces() async {
    final id = widget.department.value;
    if (id == null) {
      if (mounted) setState(() => _provinces = []);
      return;
    }
    final result = await _clients.provincesOf(id);
    if (!mounted || widget.department.value != id) return;
    if (result.isRight) setState(() => _provinces = result.right);
  }

  Future<void> _loadDistricts() async {
    final id = widget.province.value;
    if (id == null) {
      if (mounted) setState(() => _districts = []);
      return;
    }
    final result = await _clients.districtsOf(id);
    if (!mounted || widget.province.value != id) return;
    if (result.isRight) setState(() => _districts = result.right);
  }

  void _pickDepartment(String? id) {
    widget.province.value = null;
    widget.district.value = null;
    widget.department.value = id;
  }

  void _pickProvince(String? id) {
    widget.district.value = null;
    widget.province.value = id;
  }

  Widget _dropdown(String label, List<UbigeoItemEntity> items, String? value, ValueChanged<String?> onChanged) {
    // Solo se ofrece el valor elegido si está en la lista (evita un valor sin opción).
    final selected = items.any((i) => i.id == value) ? value : null;
    final opciones = [
      for (final i in items)
        DropdownMenuItem(
          value: i.id,
          child: Text(i.name, overflow: TextOverflow.ellipsis),
        ),
    ];
    final cambiar = !widget.enabled || items.isEmpty ? null : onChanged;
    // Como la web (selects-ubigeo): "Requerido".
    String? validar(String? v) => widget.required && v == null ? 'Requerido' : null;
    final key = ValueKey('$label-$selected-${items.length}');
    if (!widget.etiquetasArriba) {
      return AppDropdownField<String>(
        key: key,
        label: label,
        value: selected,
        items: opciones,
        onChanged: cambiar,
        validator: validar,
      );
    }
    return DespachoCampo(
      etiqueta: label,
      child: DropdownButtonFormField<String>(
        key: key,
        initialValue: selected,
        isExpanded: true,
        icon: const Icon(Icons.keyboard_arrow_down),
        hint: const Text('Seleccionar'),
        items: opciones,
        onChanged: cambiar,
        validator: validar,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.department, widget.province, widget.district]),
      builder: (context, _) => Column(
        children: [
          _dropdown('Departamento', _departments, widget.department.value, _pickDepartment),
          const SizedBox(height: 16),
          _dropdown('Provincia', _provinces, widget.province.value, _pickProvince),
          const SizedBox(height: 16),
          _dropdown('Distrito', _districts, widget.district.value, (v) => widget.district.value = v),
        ],
      ),
    );
  }
}
