import 'package:flutter/material.dart';
import 'models.dart';
import 'design.dart';
import 'api.dart';
import 'ui_helpers.dart' show vietnameseInputLocales;

const green = Color(0xFF176B51);

class RoomArt extends StatelessWidget {
  final Room room;
  const RoomArt({super.key, required this.room});
  @override
  Widget build(BuildContext context) => Container(
    height: 190,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: room.price < 3000000
            ? [const Color(0xFFE3D8C5), const Color(0xFFF4ECDF)]
            : [const Color(0xFFB8CEC2), const Color(0xFFE6EDE1)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    child: Stack(
      children: [
        Positioned.fill(
          child: RoomIllustration(
            variant: room.id.codeUnits.fold<int>(0, (a, b) => a + b) % 3,
          ),
        ),
        Positioned(
          left: 14,
          top: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .9),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              room.demo
                  ? 'DEMO • ${room.available ? 'Còn phòng' : 'Đã cho thuê'}'
                  : room.owned
                  ? (room.available ? 'Còn phòng' : 'Đã cho thuê')
                  : 'TIN MINH HỌA',
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const Positioned(
          right: 12,
          bottom: 8,
          child: Text(
            'Hình minh họa',
            style: TextStyle(fontSize: 10, color: Color(0xFF476654)),
          ),
        ),
      ],
    ),
  );
}

class RoomCard extends StatelessWidget {
  final Room room;
  final bool saved;
  final VoidCallback onOpen;
  final VoidCallback? onSave;
  final VoidCallback? onEdit, onDelete;
  const RoomCard({
    super.key,
    required this.room,
    required this.saved,
    required this.onSave,
    required this.onOpen,
    this.onEdit,
    this.onDelete,
  });
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 22),
    elevation: 1,
    shadowColor: const Color(0x181A4935),
    color: Colors.white,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
      side: const BorderSide(color: Color(0xFFE6E9E1)),
    ),
    child: Column(
      children: [
        InkWell(
          onTap: onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RoomArt(room: room),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      room.title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          color: Color(0xFFB87A1F),
                          size: 17,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            room.reviewCount == 0
                                ? 'Chưa có đánh giá'
                                : '${room.rating.toStringAsFixed(1)} · ${room.reviewCount} đánh giá',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF66766D),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '⌖ ${room.district}  ·  ${room.area} m²',
                      style: const TextStyle(color: Colors.black54),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: room.features
                          .take(3)
                          .map(
                            (f) => Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5EF),
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Text(
                                f,
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${(room.price / 1000000).toStringAsFixed(2)} triệu / tháng',
                  style: const TextStyle(
                    color: green,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ),
              if (onSave != null)
                IconButton(
                  onPressed: onSave,
                  tooltip: saved ? 'Bỏ lưu' : 'Lưu phòng',
                  icon: Icon(
                    saved ? Icons.favorite : Icons.favorite_border,
                    color: saved ? Colors.redAccent : green,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onOpen,
              icon: const Icon(Icons.arrow_outward_rounded, size: 17),
              label: const Text('Khám phá phòng'),
            ),
          ),
        ),
        if (onEdit != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Chỉnh sửa'),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Xóa'),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class RoomEditor extends StatefulWidget {
  final Room? room;
  final List<Json> buildings;
  final Json? initialBuilding;
  const RoomEditor({
    super.key,
    this.room,
    this.buildings = const [],
    this.initialBuilding,
  });
  @override
  State<RoomEditor> createState() => _RoomEditorState();
}

class _RoomEditorState extends State<RoomEditor> {
  final form = GlobalKey<FormState>();
  late final TextEditingController title,
      address,
      price,
      area,
      phone,
      description;
  late String district;
  late Set<String> features;
  late bool available;
  late String buildingId;
  late final TextEditingController roomNumber, floor;
  @override
  void initState() {
    super.initState();
    final r = widget.room;
    title = TextEditingController(text: r?.title);
    address = TextEditingController(
      text: r?.address ?? widget.initialBuilding?['address'] as String?,
    );
    price = TextEditingController(text: r?.price.toString());
    area = TextEditingController(text: r?.area.toString());
    phone = TextEditingController(text: r?.phone);
    description = TextEditingController(text: r?.description);
    district =
        r?.district ??
        widget.initialBuilding?['district'] as String? ??
        districts.first;
    features = {...?r?.features};
    available = r?.available ?? true;
    buildingId =
        r?.buildingId ?? widget.initialBuilding?['id'] as String? ?? '';
    roomNumber = TextEditingController(text: r?.roomNumber ?? '');
    floor = TextEditingController(text: '${r?.floor ?? 1}');
  }

  @override
  void dispose() {
    for (final c in [
      title,
      address,
      price,
      area,
      phone,
      description,
      roomNumber,
      floor,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget field(
    String label,
    TextEditingController c, {
    bool number = false,
    int lines = 1,
    int max = 200,
    String? Function(String?)? validate,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextFormField(
      controller: c,
      autocorrect: false,
      hintLocales: number ? const [] : vietnameseInputLocales,
      maxLines: lines,
      maxLength: max,
      keyboardType: number ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(labelText: label, counterText: ''),
      validator:
          validate ??
          (v) => v == null || v.trim().length < (lines > 1 ? 10 : 5)
              ? 'Nhập ít nhất ${lines > 1 ? 10 : 5} ký tự'
              : null,
    ),
  );
  void submit() {
    if (!form.currentState!.validate()) return;
    Navigator.pop(
      context,
      Room(
        id: widget.room?.id ?? 'local-${DateTime.now().microsecondsSinceEpoch}',
        title: title.text.trim(),
        address: address.text.trim(),
        district: district,
        price: int.parse(price.text.trim()),
        area: int.parse(area.text.trim()),
        phone: phone.text.trim(),
        description: description.text.trim(),
        features: features.toList(),
        owned: true,
        available: available,
        buildingId: buildingId,
        buildingName:
            widget.buildings
                    .where((b) => b['id'] == buildingId)
                    .firstOrNull?['name']
                as String? ??
            '',
        roomNumber: buildingId.isEmpty ? '' : roomNumber.text.trim(),
        floor: buildingId.isEmpty ? null : int.parse(floor.text.trim()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.room == null ? 'Đăng phòng mới' : 'Chỉnh sửa tin'),
    ),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Thông tin phòng',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Tin mới hoặc chỉnh sửa sẽ được gửi quản trị viên duyệt.',
            ),
            const SizedBox(height: 20),
            if (widget.buildings.isNotEmpty) ...[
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
              const SizedBox(height: 14),
              if (buildingId.isNotEmpty) ...[
                field(
                  'Số phòng',
                  roomNumber,
                  max: 20,
                  validate: (v) =>
                      (v?.trim().isEmpty ?? true) ? 'Nhập số phòng' : null,
                ),
                field(
                  'Tầng',
                  floor,
                  number: true,
                  max: 2,
                  validate: (v) {
                    final max =
                        widget.buildings.firstWhere(
                              (b) => b['id'] == buildingId,
                            )['floors']
                            as int;
                    final n = int.tryParse(v?.trim() ?? '');
                    return n == null || n < 1 || n > max
                        ? 'Nhập tầng từ 1 đến $max'
                        : null;
                  },
                ),
              ],
            ],
            field('Tiêu đề', title, max: 100),
            DropdownButtonFormField<String>(
              initialValue: district,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Khu vực'),
              items: districts
                  .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                  .toList(),
              onChanged: (v) => setState(() => district = v!),
            ),
            const SizedBox(height: 14),
            field('Địa chỉ đầy đủ tại Hà Nội', address),
            field(
              'Giá thuê (đồng / tháng)',
              price,
              number: true,
              max: 9,
              validate: (v) {
                final n = int.tryParse(v?.trim() ?? '');
                return n == null || n < 100000 || n > 100000000
                    ? 'Nhập giá từ 100.000 đến 100.000.000 đồng'
                    : null;
              },
            ),
            field(
              'Diện tích (m²)',
              area,
              number: true,
              max: 4,
              validate: (v) {
                final n = int.tryParse(v?.trim() ?? '');
                return n == null || n < 5 || n > 1000
                    ? 'Nhập diện tích từ 5 đến 1.000 m²'
                    : null;
              },
            ),
            field(
              'Số điện thoại liên hệ',
              phone,
              number: true,
              max: 12,
              validate: (v) =>
                  RegExp(r'^(0\d{9}|\+84\d{9})$').hasMatch(v?.trim() ?? '')
                  ? null
                  : 'Nhập 10 chữ số bắt đầu bằng 0, hoặc +84',
            ),
            field(
              'Mô tả, chi phí và quy định',
              description,
              lines: 4,
              max: 3000,
            ),
            const Text(
              'Tiện ích',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            Wrap(
              spacing: 8,
              children: amenities
                  .map(
                    (f) => FilterChip(
                      label: Text(f),
                      selected: features.contains(f),
                      onSelected: (v) => setState(() {
                        v ? features.add(f) : features.remove(f);
                      }),
                    ),
                  )
                  .toList(),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Còn phòng cho thuê'),
              value: available,
              onChanged: (v) => setState(() => available = v),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: submit,
              icon: const Icon(Icons.check),
              label: const Text('Lưu tin đăng'),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    ),
  );
}
