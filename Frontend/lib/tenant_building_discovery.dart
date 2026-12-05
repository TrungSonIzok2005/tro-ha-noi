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
  late final int minPrice = rooms.fold(
    rooms.first.price,
    (v, r) => v < r.price ? v : r.price,
  );
  late final int maxArea = rooms.fold(
    rooms.first.area,
    (v, r) => v > r.area ? v : r.area,
  );
  late final double rating = _rating();
  late final String searchText = normalize('$name $address $district');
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
  double _rating() {
    final count = rooms.fold(0, (n, r) => n + r.reviewCount);
    return count == 0
        ? 0
        : rooms.fold<double>(0, (n, r) => n + r.rating * r.reviewCount) / count;
  }

  bool get demo => rooms.every((r) => r.demo || r.sample);
  bool matches(String query) => searchText.contains(normalize(query.trim()));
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
  final needle = normalize(query.trim());
  return groups.entries
      .map((e) => BuildingListing(e.key, e.value))
      .where((b) => b.searchText.contains(needle))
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
    margin: const EdgeInsets.only(bottom: 14),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  label: 'Hình minh họa, không phải ảnh chụp tòa nhà',
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 86,
                      height: 102,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          RoomIllustration(
                            variant:
                                building.key.codeUnits.fold<int>(
                                  0,
                                  (a, b) => a + b,
                                ) %
                                3,
                          ),
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              color: const Color(0xFFECF1E7),
                              child: Text(
                                building.demo ? 'DEMO' : 'Minh họa',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: ink,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        building.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        building.address,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF60736B),
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${building.district} · đến ${building.maxArea} m²',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF60736B),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Từ ${invoiceMoney(building.minPrice)} / tháng',
              style: const TextStyle(
                color: forest,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            LayoutBuilder(
              builder: (context, constraints) {
                final status = Text(
                  '${building.rooms.length} phòng trống',
                  style: const TextStyle(
                    color: forest,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                );
                final action = TextButton.icon(
                  onPressed: onOpen,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                  label: const Text('Xem phòng trong tòa'),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                );
                if (constraints.maxWidth < 300 ||
                    MediaQuery.textScalerOf(context).scale(1) > 1.2) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [status, action],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: status),
                    action,
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}
