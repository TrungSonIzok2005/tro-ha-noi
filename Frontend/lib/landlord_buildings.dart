import 'package:flutter/material.dart';
import 'api.dart';
import 'design.dart';
import 'models.dart';
import 'room_detail.dart';
import 'room_widgets.dart';
import 'tenant_invoices.dart' show invoiceMoney;
import 'ui_helpers.dart';

class LandlordBuildingsScreen extends StatefulWidget {
  final Session session;
  final bool active;
  final VoidCallback? onChanged;
  const LandlordBuildingsScreen({
    super.key,
    required this.session,
    this.active = true,
    this.onChanged,
  });
  @override
  State<LandlordBuildingsScreen> createState() =>
      LandlordBuildingsScreenState();
}

class LandlordBuildingsScreenState extends State<LandlordBuildingsScreen> {
  List<Json> buildings = [];
  List<Room> rooms = [];
  Set<String> occupied = {};
  String selected = '', query = '', status = '';
  bool loading = false, loaded = false, busy = false;
  String? error;
  DateTime? loadedAt;
  Future<void>? pending;
  final search = TextEditingController();
  Api get api => widget.session.api;
  Json? get building => buildings.where((b) => b['id'] == selected).firstOrNull;
  @override
  void initState() {
    super.initState();
    if (widget.active) reload();
  }

  @override
  void didUpdateWidget(covariant LandlordBuildingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active &&
        !oldWidget.active &&
        (loadedAt == null ||
            DateTime.now().difference(loadedAt!).inSeconds >= 30)) {
      reload();
    }
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> reload() => busy ? Future<void>.value() : requestReload();
  Future<void> requestReload() =>
      pending ??= load().whenComplete(() => pending = null);
  void invalidate() {
    loadedAt = null;
  }

  Future<void> load() async {
    if (widget.session.role != 'landlord') return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final results = await Future.wait([
        api.list('/landlord/buildings'),
        api.list('/rooms?scope=mine'),
        api.list('/landlord/leases'),
      ]);
      if (!mounted) return;
      setState(() {
        buildings = results[0];
        rooms = results[1].map(Room.fromJson).toList();
        occupied = results[2]
            .where((l) => l['status'] == 'active')
            .map((l) => l['room_id'] as String)
            .toSet();
        loaded = true;
        loadedAt = DateTime.now();
        if (selected.isNotEmpty && building == null) selected = '';
      });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> mutate(Future<void> Function() action, String success) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await pending;
      await action();
      widget.onChanged?.call();
      await requestReload();
      if (mounted) message(context, success);
    } catch (e) {
      if (mounted) message(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> editBuilding([Json? current]) async {
    final body = await Navigator.push<Json>(
      context,
      MaterialPageRoute(builder: (_) => BuildingEditor(building: current)),
    );
    if (body == null || !mounted) return;
    await mutate(() async {
      final result = await api.call(
        current == null ? 'POST' : 'PUT',
        '/landlord/buildings${current == null ? '' : '/${current['id']}'}',
        body,
      );
      if (mounted && current == null) {
        setState(() {
          selected = result['id'] as String;
          status = '';
        });
      }
    }, 'Đã lưu tòa nhà.');
  }

  Future<void> deleteBuilding(Json b) async {
    if ((b['total_rooms'] as num) > 0) {
      message(
        context,
        'Tòa nhà còn phòng. Hãy chuyển hoặc gỡ phòng trước khi xóa.',
      );
      return;
    }
    if (!await confirm(context, 'Xóa tòa nhà trống?', b['name'] as String) ||
        !mounted) {
      return;
    }
    await mutate(() async {
      await api.call('DELETE', '/landlord/buildings/${b['id']}');
    }, 'Đã xóa tòa nhà.');
  }

  Future<void> editRoom([Room? room]) async {
    final result = await Navigator.push<Room>(
      context,
      MaterialPageRoute(
        builder: (_) => RoomEditor(
          room: room,
          buildings: buildings,
          initialBuilding: room == null ? building : null,
        ),
      ),
    );
    if (result == null || !mounted) return;
    await mutate(() async {
      await api.call(
        room == null ? 'POST' : 'PUT',
        room == null ? '/rooms' : '/rooms/${room.id}',
        result.toJson(),
      );
    }, 'Đã lưu phòng và gửi duyệt.');
  }

  Future<void> locate([Room? room]) async {
    final candidates = room == null
        ? rooms.where((r) => r.buildingId.isEmpty).toList()
        : [room];
    if (candidates.isEmpty) {
      message(
        context,
        'Không có phòng chưa gắn tòa nhà. Bạn có thể tạo phòng mới.',
      );
      return;
    }
    final result = await Navigator.push<Json>(
      context,
      MaterialPageRoute(
        builder: (_) => RoomLocationEditor(
          rooms: candidates,
          buildings: buildings,
          initialRoom: room,
          initialBuilding: selected,
        ),
      ),
    );
    if (result == null || !mounted) return;
    await mutate(() async {
      await api.call(
        'PUT',
        '/landlord/rooms/${result['room_id']}/location',
        result,
      );
    }, 'Đã cập nhật vị trí phòng.');
  }

  String roomStatus(Room room) => occupied.contains(room.id)
      ? 'occupied'
      : room.available
      ? 'vacant'
      : 'unavailable';
  static const labels = {
    'vacant': 'Phòng trống',
    'occupied': 'Đang thuê / giữ chỗ',
    'unavailable': 'Tạm ngừng nhận khách',
  };
  Widget metric(String label, int value) => Chip(label: Text('$value $label'));
  Widget buildingCard(Json b) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.apartment_rounded, color: forest, size: 32),
          const SizedBox(height: 12),
          Text(
            b['name'] as String,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(b['address'] as String),
          const SizedBox(height: 8),
          Text('${b['floors']} tầng · ${b['district']}'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              metric('phòng trống', b['vacant_rooms'] as int),
              metric('tổng phòng', b['total_rooms'] as int),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: () => setState(() {
                  selected = b['id'] as String;
                  status = '';
                }),
                child: const Text('Xem phòng'),
              ),
              OutlinedButton(
                onPressed: () => setState(() {
                  selected = b['id'] as String;
                  status = 'vacant';
                }),
                child: const Text('Phòng trống'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  Widget roomCard(Room room) {
    final value = roomStatus(room);
    final color = value == 'vacant'
        ? forest
        : value == 'occupied'
        ? const Color(0xFF4773A1)
        : Colors.grey;
    return Card(
      child: Container(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: color, width: 4)),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Phòng ${room.roomNumber}',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              labels[value]!,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(room.title),
            const SizedBox(height: 8),
            Text('${invoiceMoney(room.price)} / tháng · ${room.area} m²'),
            const SizedBox(height: 8),
            Text(stateName(room.status)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton(
                  onPressed: () async {
                    await Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => RoomDetail(
                          room: room,
                          session: widget.session,
                          onChanged: () {
                            widget.onChanged?.call();
                          },
                        ),
                      ),
                    );
                    if (mounted) await reload();
                  },
                  child: const Text('Chi tiết'),
                ),
                TextButton(
                  onPressed: () => locate(room),
                  child: const Text('Vị trí'),
                ),
                TextButton(
                  onPressed: () => editRoom(room),
                  child: const Text('Sửa phòng'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> detail(Json b) {
    final visible = rooms
        .where(
          (r) =>
              r.buildingId == selected &&
              (status.isEmpty || roomStatus(r) == status),
        )
        .toList();
    final floors = visible.map((r) => r.floor!).toSet().toList()..sort();
    return [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(() => selected = ''),
          icon: const Icon(Icons.arrow_back),
          label: const Text('Tất cả tòa nhà'),
        ),
      ),
      Text(
        b['name'] as String,
        style: const TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 8),
      Text(b['address'] as String),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        children: [
          metric('phòng trống', b['vacant_rooms'] as int),
          metric('đang thuê', b['occupied_rooms'] as int),
          metric('tạm ngừng', b['unavailable_rooms'] as int),
        ],
      ),
      if ((b['notes'] as String).isNotEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(b['notes'] as String),
        ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            onPressed: () => editRoom(),
            icon: const Icon(Icons.add),
            label: const Text('Thêm phòng trong tòa'),
          ),
          OutlinedButton(
            onPressed: () => locate(),
            child: const Text('Gắn phòng đã có'),
          ),
          TextButton(
            onPressed: () => editBuilding(b),
            child: const Text('Sửa tòa nhà'),
          ),
          TextButton(
            onPressed: () => deleteBuilding(b),
            child: const Text('Xóa tòa'),
          ),
        ],
      ),
      const SizedBox(height: 18),
      DropdownButtonFormField<String>(
        key: ValueKey('$selected:$status'),
        initialValue: status,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Tình trạng phòng'),
        items: [
          const DropdownMenuItem(value: '', child: Text('Tất cả phòng')),
          ...labels.entries.map(
            (e) => DropdownMenuItem(value: e.key, child: Text(e.value)),
          ),
        ],
        onChanged: (v) => setState(() => status = v ?? ''),
      ),
      const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Text(
          'Phòng trống có thể đang chờ duyệt tin. Chỉ tin đã duyệt mới hiển thị cho người tìm trọ.',
        ),
      ),
      if (visible.isEmpty)
        empty('Chưa có phòng phù hợp. Thêm phòng hoặc thay đổi bộ lọc.'),
      for (final floor in floors) ...[
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 8),
          child: Text(
            'Tầng $floor',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
        ),
        ...([
          ...visible.where((r) => r.floor == floor),
        ]..sort((a, b) => a.roomNumber.compareTo(b.roomNumber))).map(roomCard),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (widget.session.role != 'landlord') {
      return empty('Chức năng chỉ dành cho chủ trọ.');
    }
    if (!loaded && loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final b = building;
    final filtered = buildings.where(
      (b) => normalize(
        '${b['name']} ${b['address']} ${b['district']}',
      ).contains(normalize(query.trim())),
    );
    return RefreshIndicator(
      onRefresh: reload,
      child: AbsorbPointer(
        absorbing: busy,
        child: ListView(
          key: ValueKey('building-$selected'),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (busy || loading) const LinearProgressIndicator(),
            if (error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Column(
                  children: [
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    TextButton(onPressed: reload, child: const Text('Thử lại')),
                  ],
                ),
              ),
            if (loaded && b == null) ...[
              const WorkspaceIntro(
                title: 'Tòa nhà & phòng',
                subtitle:
                    'Theo dõi phòng trống và từng tầng trong tòa nhà của bạn.',
                icon: Icons.apartment_rounded,
              ),
              Wrap(
                spacing: 8,
                children: [
                  metric('tòa nhà', buildings.length),
                  metric(
                    'phòng trống',
                    buildings.fold<int>(
                      0,
                      (n, b) => n + (b['vacant_rooms'] as int),
                    ),
                  ),
                  metric(
                    'phòng chưa gắn tòa',
                    rooms.where((r) => r.buildingId.isEmpty).length,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => editBuilding(),
                icon: const Icon(Icons.add),
                label: const Text('Thêm tòa nhà'),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: search,
                autocorrect: false,
                hintLocales: vietnameseInputLocales,
                decoration: const InputDecoration(
                  labelText: 'Tìm tòa nhà',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (v) => setState(() => query = v),
              ),
              const SizedBox(height: 12),
              if (filtered.isEmpty)
                empty(
                  buildings.isEmpty
                      ? 'Thêm tòa nhà đầu tiên, sau đó tạo hoặc gắn phòng.'
                      : 'Không tìm thấy tòa nhà phù hợp.',
                ),
              ...filtered.map(buildingCard),
            ] else if (loaded && b != null)
              ...detail(b),
          ],
        ),
      ),
    );
  }
}

class BuildingEditor extends StatefulWidget {
  final Json? building;
  const BuildingEditor({super.key, this.building});
  @override
  State<BuildingEditor> createState() => _BuildingEditorState();
}

class _BuildingEditorState extends State<BuildingEditor> {
  final form = GlobalKey<FormState>();
  late final TextEditingController name, address, floors, notes;
  late String district;
  @override
  void initState() {
    super.initState();
    final b = widget.building;
    name = TextEditingController(text: b?['name'] as String?);
    address = TextEditingController(text: b?['address'] as String?);
    floors = TextEditingController(text: '${b?['floors'] ?? 3}');
    notes = TextEditingController(text: b?['notes'] as String?);
    district = b?['district'] as String? ?? districts.first;
  }

  @override
  void dispose() {
    for (final c in [name, address, floors, notes]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.building == null ? 'Thêm tòa nhà' : 'Chỉnh sửa tòa nhà',
      ),
    ),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: name,
              autocorrect: false,
              hintLocales: vietnameseInputLocales,
              decoration: const InputDecoration(labelText: 'Tên tòa nhà'),
              maxLength: 100,
              validator: (v) =>
                  (v?.trim().length ?? 0) < 2 ? 'Nhập ít nhất 2 ký tự' : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: district,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Khu vực'),
              items: districts
                  .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                  .toList(),
              onChanged: (v) => setState(() => district = v!),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: address,
              autocorrect: false,
              hintLocales: vietnameseInputLocales,
              decoration: const InputDecoration(labelText: 'Địa chỉ tòa nhà'),
              maxLength: 200,
              validator: (v) =>
                  (v?.trim().length ?? 0) < 5 ? 'Nhập ít nhất 5 ký tự' : null,
            ),
            TextFormField(
              controller: floors,
              decoration: const InputDecoration(labelText: 'Số tầng'),
              keyboardType: TextInputType.number,
              maxLength: 2,
              validator: (v) {
                final n = int.tryParse(v?.trim() ?? '');
                return n == null || n < 1 || n > 99
                    ? 'Nhập từ 1 đến 99 tầng'
                    : null;
              },
            ),
            TextFormField(
              controller: notes,
              autocorrect: false,
              hintLocales: vietnameseInputLocales,
              decoration: const InputDecoration(labelText: 'Ghi chú'),
              maxLength: 1500,
              maxLines: 4,
            ),
            const SizedBox(height: 16),
            const Text(
              'Địa chỉ tin đăng được lưu riêng. Chỉnh sửa tòa nhà không thay đổi nội dung tin đã duyệt.',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(context, <String, dynamic>{
                    'name': name.text.trim(),
                    'district': district,
                    'address': address.text.trim(),
                    'floors': int.parse(floors.text.trim()),
                    'notes': notes.text.trim(),
                  });
                }
              },
              child: const Text('Lưu tòa nhà'),
            ),
          ],
        ),
      ),
    ),
  );
}

class RoomLocationEditor extends StatefulWidget {
  final List<Room> rooms;
  final List<Json> buildings;
  final Room? initialRoom;
  final String initialBuilding;
  const RoomLocationEditor({
    super.key,
    required this.rooms,
    required this.buildings,
    this.initialRoom,
    this.initialBuilding = '',
  });
  @override
  State<RoomLocationEditor> createState() => _RoomLocationEditorState();
}

class _RoomLocationEditorState extends State<RoomLocationEditor> {
  final form = GlobalKey<FormState>();
  late String roomId, buildingId;
  late final TextEditingController number, floor;
  @override
  void initState() {
    super.initState();
    final r = widget.initialRoom;
    roomId = r?.id ?? widget.rooms.first.id;
    buildingId = r?.buildingId ?? widget.initialBuilding;
    number = TextEditingController(text: r?.roomNumber ?? '');
    floor = TextEditingController(text: '${r?.floor ?? 1}');
  }

  @override
  void dispose() {
    number.dispose();
    floor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        widget.initialRoom == null ? 'Gắn phòng đã có' : 'Vị trí phòng',
      ),
    ),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (widget.initialRoom == null)
              DropdownButtonFormField<String>(
                initialValue: roomId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Phòng đã có'),
                items: widget.rooms
                    .map(
                      (r) => DropdownMenuItem(
                        value: r.id,
                        child: Text(r.title, overflow: TextOverflow.ellipsis),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => roomId = v!),
              )
            else
              Text(
                widget.initialRoom!.title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                ),
              ),
            const SizedBox(height: 20),
            DropdownButtonFormField<String>(
              initialValue: buildingId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Tòa nhà'),
              items: [
                const DropdownMenuItem(
                  value: '',
                  child: Text('Chưa gắn tòa nhà'),
                ),
                ...widget.buildings.map(
                  (b) => DropdownMenuItem(
                    value: b['id'] as String,
                    child: Text(
                      b['name'] as String,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
              onChanged: (v) => setState(() => buildingId = v ?? ''),
            ),
            const SizedBox(height: 20),
            if (buildingId.isNotEmpty) ...[
              TextFormField(
                controller: number,
                autocorrect: false,
                hintLocales: vietnameseInputLocales,
                decoration: const InputDecoration(labelText: 'Số phòng'),
                maxLength: 20,
                validator: (v) =>
                    (v?.trim().isEmpty ?? true) ? 'Nhập số phòng' : null,
              ),
              TextFormField(
                controller: floor,
                decoration: const InputDecoration(labelText: 'Tầng'),
                keyboardType: TextInputType.number,
                maxLength: 2,
                validator: (v) {
                  final n = int.tryParse(v?.trim() ?? '');
                  final max =
                      widget.buildings.firstWhere(
                            (b) => b['id'] == buildingId,
                          )['floors']
                          as int;
                  return n == null || n < 1 || n > max
                      ? 'Nhập tầng từ 1 đến $max'
                      : null;
                },
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'Thay đổi vị trí giữ nguyên lịch sử thuê, hóa đơn và trạng thái duyệt tin. Chọn “Chưa gắn tòa nhà” để gỡ phòng khỏi tòa.',
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(context, <String, dynamic>{
                    'room_id': roomId,
                    'buildingId': buildingId,
                    'roomNumber': number.text.trim(),
                    'floor': buildingId.isEmpty
                        ? null
                        : int.parse(floor.text.trim()),
                  });
                }
              },
              child: const Text('Lưu vị trí'),
            ),
          ],
        ),
      ),
    ),
  );
}
