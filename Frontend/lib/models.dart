import 'dart:convert';

const districts = [
  'Ba Đình',
  'Hoàn Kiếm',
  'Tây Hồ',
  'Long Biên',
  'Cầu Giấy',
  'Đống Đa',
  'Hai Bà Trưng',
  'Hoàng Mai',
  'Thanh Xuân',
  'Hà Đông',
  'Bắc Từ Liêm',
  'Nam Từ Liêm',
];
const amenities = [
  'Điều hòa',
  'Nóng lạnh',
  'Nội thất',
  'Chỗ để xe',
  'Ban công',
  'Giờ tự do',
];

class Room {
  final String id, title, district, address, description, phone;
  final int price, area;
  final List<String> features;
  final bool owned, available, sample, demo;
  final String ownerId, status, reason;
  final double rating;
  final int reviewCount;
  final String buildingId, buildingName, roomNumber;
  final String buildingAddress, buildingDistrict;
  final int? floor;
  const Room({
    required this.id,
    required this.title,
    required this.district,
    required this.address,
    required this.price,
    required this.area,
    required this.description,
    this.phone = '',
    this.features = const [],
    this.owned = false,
    this.available = true,
    this.sample = false,
    this.demo = false,
    this.ownerId = '',
    this.status = 'approved',
    this.reason = '',
    this.rating = 0,
    this.reviewCount = 0,
    this.buildingId = '',
    this.buildingName = '',
    this.roomNumber = '',
    this.floor,
    this.buildingAddress = '',
    this.buildingDistrict = '',
  });
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'district': district,
    'address': address,
    'price': price,
    'area': area,
    'description': description,
    'phone': phone,
    'features': features,
    'owned': owned,
    'available': available,
    'sample': sample,
    'demo': demo,
    'ownerId': ownerId,
    'status': status,
    'reason': reason,
    'rating': rating,
    'reviewCount': reviewCount,
    'buildingId': buildingId,
    'buildingName': buildingName,
    'roomNumber': roomNumber,
    'floor': floor,
    'buildingAddress': buildingAddress,
    'buildingDistrict': buildingDistrict,
  };
  factory Room.fromJson(Map<String, dynamic> j) => Room(
    id: j['id'] as String,
    title: j['title'] as String,
    district: j['district'] as String,
    address: j['address'] as String,
    price: j['price'] as int,
    area: j['area'] as int,
    description: j['description'] as String,
    phone: j['phone'] as String,
    features: List<String>.from(j['features'] as List),
    owned: j['owned'] as bool,
    available: j['available'] as bool,
    sample: j['sample'] as bool? ?? false,
    demo: j['demo'] as bool? ?? false,
    ownerId: j['ownerId'] as String? ?? '',
    status: j['status'] as String? ?? 'approved',
    reason: j['reason'] as String? ?? '',
    rating: (j['rating'] as num? ?? 0).toDouble(),
    reviewCount: j['reviewCount'] as int? ?? 0,
    buildingId: j['buildingId'] as String? ?? '',
    buildingName: j['buildingName'] as String? ?? '',
    roomNumber: j['roomNumber'] as String? ?? '',
    floor: j['floor'] as int?,
    buildingAddress: j['buildingAddress'] as String? ?? '',
    buildingDistrict: j['buildingDistrict'] as String? ?? '',
  );
}

String encodeRooms(List<Room> rooms) =>
    jsonEncode(rooms.map((r) => r.toJson()).toList());
List<Room> decodeRooms(String value) => (jsonDecode(value) as List)
    .map((j) => Room.fromJson(Map<String, dynamic>.from(j as Map)))
    .toList();
String normalize(String value) {
  var result = value.toLowerCase();
  const groups = {
    'a': 'àáạảãâầấậẩẫăằắặẳẵ',
    'e': 'èéẹẻẽêềếệểễ',
    'i': 'ìíịỉĩ',
    'o': 'òóọỏõôồốộổỗơờớợởỡ',
    'u': 'ùúụủũưừứựửữ',
    'y': 'ỳýỵỷỹ',
    'd': 'đ',
  };
  groups.forEach((replacement, chars) {
    for (final char in chars.split('')) {
      result = result.replaceAll(char, replacement);
    }
  });
  return result;
}

List<Room> searchRooms(
  List<Room> rooms, {
  String query = '',
  String? district,
  int maxPrice = 10000000,
  int minArea = 0,
  Set<String> features = const {},
  bool availableOnly = true,
}) {
  final needle = normalize(query.trim());
  return rooms
      .where(
        (r) =>
            (!availableOnly || r.available) &&
            (district == null || r.district == district) &&
            r.price <= maxPrice &&
            r.area >= minArea &&
            features.every(r.features.contains) &&
            normalize('${r.title} ${r.address} ${r.district}').contains(needle),
      )
      .toList();
}

const sampleRooms = [
  Room(
    id: 'sample-1',
    title: 'Studio ngập nắng, có ban công',
    district: 'Cầu Giấy',
    address: 'Khu vực Dịch Vọng, Cầu Giấy, Hà Nội',
    price: 3800000,
    area: 28,
    description:
        'Dữ liệu minh họa. Studio có góc bếp riêng, cửa sổ lớn và không gian làm việc. Không phải tin cho thuê thực tế.',
    features: ['Điều hòa', 'Nóng lạnh', 'Nội thất', 'Ban công'],
  ),
  Room(
    id: 'sample-2',
    title: 'Phòng nhỏ xinh gần trường đại học',
    district: 'Hai Bà Trưng',
    address: 'Khu vực Bách Khoa, Hai Bà Trưng, Hà Nội',
    price: 2500000,
    area: 20,
    description:
        'Dữ liệu minh họa. Phòng khép kín phù hợp một người, có khu để xe chung. Không phải tin cho thuê thực tế.',
    features: ['Nóng lạnh', 'Chỗ để xe', 'Giờ tự do'],
  ),
  Room(
    id: 'sample-3',
    title: 'Căn hộ mini đầy đủ nội thất',
    district: 'Thanh Xuân',
    address: 'Khu vực Nhân Chính, Thanh Xuân, Hà Nội',
    price: 4500000,
    area: 35,
    description:
        'Dữ liệu minh họa. Không gian bếp và phòng ngủ tiện nghi, phù hợp hai người. Không phải tin cho thuê thực tế.',
    features: ['Điều hòa', 'Nóng lạnh', 'Nội thất', 'Chỗ để xe'],
  ),
  Room(
    id: 'sample-4',
    title: 'Phòng thoáng, giờ giấc tự do',
    district: 'Hà Đông',
    address: 'Khu vực Mộ Lao, Hà Đông, Hà Nội',
    price: 2200000,
    area: 22,
    description:
        'Dữ liệu minh họa. Phòng có cửa sổ, nhà vệ sinh riêng. Không phải tin cho thuê thực tế.',
    features: ['Chỗ để xe', 'Giờ tự do', 'Ban công'],
  ),
  Room(
    id: 'sample-5',
    title: 'Studio yên tĩnh gần Hồ Tây',
    district: 'Tây Hồ',
    address: 'Khu vực Xuân La, Tây Hồ, Hà Nội',
    price: 5200000,
    area: 32,
    description:
        'Dữ liệu minh họa. Phòng nhiều ánh sáng, có ban công và nội thất cơ bản. Không phải tin cho thuê thực tế.',
    features: ['Điều hòa', 'Nội thất', 'Ban công', 'Giờ tự do'],
  ),
];
