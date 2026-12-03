import 'package:flutter_test/flutter_test.dart';
import 'package:tro_hanoi/models.dart';

void main() {
  test('Search supports Vietnamese text without accents', () {
    expect(searchRooms(sampleRooms, query: 'cau giay').single.id, 'sample-1');
    expect(
      searchRooms(sampleRooms, query: '  BACH KHOA ').single.id,
      'sample-2',
    );
    expect(searchRooms(sampleRooms, query: 'khong ton tai'), isEmpty);
  });
  test('All selected filters apply together', () {
    final result = searchRooms(
      sampleRooms,
      maxPrice: 4000000,
      minArea: 25,
      features: {'Ban công', 'Điều hòa'},
    );
    expect(result.map((r) => r.id), ['sample-1']);
    expect(
      searchRooms(sampleRooms, district: 'Tây Hồ', maxPrice: 3000000),
      isEmpty,
    );
  });
  test('Storage round trip preserves records', () {
    final restored = decodeRooms(encodeRooms(sampleRooms));
    expect(
      restored.map((r) => r.toJson()).toList(),
      sampleRooms.map((r) => r.toJson()).toList(),
    );
  });
  test('Unavailable rooms are excluded from discovery', () {
    const room = Room(
      id: 'rented',
      title: 'Đã thuê',
      district: 'Cầu Giấy',
      address: 'Hà Nội',
      price: 2000000,
      area: 20,
      description: 'Test',
      owned: true,
      available: false,
    );
    expect(searchRooms([room]), isEmpty);
    expect(searchRooms([room], availableOnly: false), [room]);
  });
}
