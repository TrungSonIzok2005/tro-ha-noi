import 'dart:convert';
import 'package:flutter/material.dart';
import 'models.dart';
import 'design.dart';
import 'tenant_invoices.dart' show invoiceMoney;

String discoveryBuildingKey(Room r) => r.buildingId.isNotEmpty
    ? 'building:${r.buildingId}'
    : 'address:${jsonEncode([r.ownerId, normalize(r.district.trim()), normalize(r.address.trim())])}';

class BuildingListing {
  final String key, name, address, district;
  final List<Room> rooms;
  BuildingListing(this.key, this.rooms)
    : name = rooms.first.buildingName.isNotEmpty
          ? rooms.first.buildingName
          : 'Nhà trọ tại ${rooms.first.district}',
      address = rooms.first.buildingAddress.isNotEmpty
          ? rooms.first.buildingAddress
          : rooms.first.address,
      district = rooms.first.buildingDistrict.isNotEmpty
          ? rooms.first.buildingDistrict
          : rooms.first.district;
  int get minPrice =>
      rooms.fold(rooms.first.price, (v, r) => v < r.price ? v : r.price);
  int get maxArea =>
      rooms.fold(rooms.first.area, (v, r) => v > r.area ? v : r.area);
  double get rating {
    final count = rooms.fold(0, (n, r) => n + r.reviewCount);
    return count == 0
        ? 0
        : rooms.fold<double>(0, (n, r) => n + r.rating * r.reviewCount) / count;
  }

  bool get demo => rooms.every((r) => r.demo || r.sample);
  bool matches(String query) =>
      normalize('$name $address $district').contains(normalize(query.trim()));
}

List<BuildingListing> discoverBuildings(
  List<Room> rooms, {
  String query = '',
  String? district,
  int maxPrice = 100000000,
  int minArea = 0,
  Set<String> features = const {},
}) {
  final groups = <String, List<Room>>{};
  for (final room in rooms) {
    final area = room.buildingDistrict.isNotEmpty
        ? room.buildingDistrict
        : room.district;
    if (!room.available ||
        room.status != 'approved' ||
        (district != null && area != district) ||
        room.price > maxPrice ||
        room.area < minArea ||
        !features.every(room.features.contains)) {
      continue;
    }
    groups.putIfAbsent(discoveryBuildingKey(room), () => []).add(room);
  }
  return groups.entries
      .map((e) => BuildingListing(e.key, e.value))
      .where((b) => b.matches(query))
      .toList();
}

class BuildingDiscoveryCard extends StatelessWidget {
  final BuildingListing building;
  final VoidCallback onOpen;
  const BuildingDiscoveryCard({
    super.key,
    required this.building,
    required this.onOpen,
  });
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 20),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: onOpen,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 135,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    RoomIllustration(
                      variant:
                          building.key.codeUnits.fold<int>(0, (a, b) => a + b) %
                          3,
                    ),
                    Positioned(
                      left: 12,
                      top: 12,
                      child: Chip(
                        avatar: const Icon(Icons.apartment_rounded, size: 18),
                        label: Text('${building.rooms.length} phòng trống'),
                      ),
                    ),
                    const Positioned(
                      right: 10,
                      bottom: 8,
                      child: Text(
                        'Hình minh họa',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      building.name,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(building.address),
                    const SizedBox(height: 8),
                    Text(
                      '${building.district} · Phòng đến ${building.maxArea} m²',
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Từ ${invoiceMoney(building.minPrice)} / tháng',
                      style: const TextStyle(
                        color: forest,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (building.demo)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'Dữ liệu minh họa / demo',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onOpen,
              icon: const Icon(Icons.meeting_room_outlined),
              label: const Text('Xem phòng trong tòa'),
            ),
          ),
        ),
      ],
    ),
  );
}
