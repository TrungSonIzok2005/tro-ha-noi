import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tro_hanoi/api.dart';
import 'package:tro_hanoi/design.dart';
import 'package:tro_hanoi/home_screen.dart';
import 'package:tro_hanoi/models.dart';
import 'package:tro_hanoi/room_widgets.dart';
import 'package:tro_hanoi/tenant_building_discovery.dart';

Room room(
  String id, {
  String building = 'b1',
  String name = 'An Phú',
  String owner = 'owner-1',
  String address = 'Dịch Vọng, Hà Nội',
  int price = 3000000,
  int area = 25,
  bool available = true,
  String status = 'approved',
  List<String> features = const [],
}) => Room(
  id: id,
  title: 'Phòng $id',
  district: 'Cầu Giấy',
  address: address,
  price: price,
  area: area,
  description: 'Phòng khép kín có cửa sổ',
  phone: '0912345678',
  ownerId: owner,
  buildingId: building,
  buildingName: building.isEmpty ? '' : name,
  buildingAddress: building.isEmpty ? '' : address,
  buildingDistrict: building.isEmpty ? '' : 'Cầu Giấy',
  roomNumber: id,
  floor: 2,
  available: available,
  status: status,
  features: features,
);

void main() {
  test(
    'Discovery groups public vacant rooms by building, and matches all filters on one room',
    () {
      final data = [
        room('101', price: 2000000, area: 20),
        room('102', price: 4000000, area: 35, features: ['Điều hòa']),
        room('103', available: false),
        room('104', status: 'pending'),
        room('105', status: 'hidden'),
        room('106', status: 'rejected'),
        room('201', building: 'b2', name: 'Bình Minh'),
      ];
      final result = discoverBuildings(data);
      expect(result.length, 2);
      expect(result.first.rooms.map((r) => r.id), ['101', '102']);
      expect(result.first.minPrice, 2000000);
      expect(discoverBuildings(data, query: 'an phu').single.rooms.length, 2);
      expect(discoverBuildings(data, query: 'dich vong').length, 2);
      expect(discoverBuildings(data, query: 'Phòng 101'), isEmpty);
      expect(discoverBuildings(data, maxPrice: 3000000, minArea: 30), isEmpty);
      expect(
        discoverBuildings(
          data,
          maxPrice: 4500000,
          minArea: 30,
          features: {'Điều hòa'},
        ).single.rooms.single.id,
        '102',
      );
    },
  );
  test(
    'Unassigned rooms stay discoverable by address without merging different owners',
    () {
      final result = discoverBuildings([
        room('101', building: ''),
        room('102', building: ''),
        room('201', building: '', owner: 'owner-2'),
        room('301', building: '', address: 'Cổ Nhuế, Hà Nội'),
      ]);
      expect(result.length, 3);
      expect(result.first.rooms.length, 2);
      expect(result.first.name, 'Nhà trọ tại Cầu Giấy');
      expect(result.map((b) => b.key).toSet().length, 3);
    },
  );
  test('Canonical building address and district are used for searching', () {
    final r = Room.fromJson({
      ...room('101').toJson(),
      'buildingAddress': 'Mộ Lao, Hà Đông',
      'buildingDistrict': 'Hà Đông',
    });
    expect(
      discoverBuildings(
        [r],
        query: 'mo lao',
        district: 'Hà Đông',
      ).single.address,
      'Mộ Lao, Hà Đông',
    );
    expect(discoverBuildings([r], district: 'Cầu Giấy'), isEmpty);
  });
  testWidgets(
    'Tenant selects a building before rooms, keeps favorite shortcuts and returns to the search',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final records = [
        room('101'),
        room('102'),
        room('201', building: 'b2', name: 'Bình Minh'),
      ];
      final favorites = <String>{};
      final calls = <String>[];
      final s =
          Session(
              api: Api(
                'https://example.test',
                client: MockClient((req) async {
                  calls.add('${req.method} ${req.url.path}');
                  Object value = [];
                  if (req.url.path == '/rooms') {
                    value = records.map((r) => r.toJson()).toList();
                  }
                  if (req.url.path == '/favorites') value = favorites.toList();
                  if (req.url.path.startsWith('/favorites/')) {
                    final id = req.url.pathSegments.last;
                    if ((jsonDecode(req.body) as Map)['saved'] == true) {
                      favorites.add(id);
                    } else {
                      favorites.remove(id);
                    }
                    value = {'ok': true};
                  }
                  return http.Response(
                    jsonEncode(value),
                    200,
                    headers: {
                      'content-type': 'application/json; charset=utf-8',
                    },
                  );
                }),
              ),
            )
            ..user = {
              'id': 'tenant-1',
              'role': 'tenant',
              'name': 'Sinh viên / Người lao động',
              'email': 'tenant@example.test',
              'phone': '0912345678',
            };
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: HomeScreen(session: s),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tìm tòa nhà'), findsOneWidget);
      expect(find.byType(RoomCard), findsNothing);
      expect(calls.any((c) => c.contains('/landlord/')), isFalse);
      await tester.enterText(
        find.byKey(const ValueKey('building-search')),
        'an phu',
      );
      await tester.pumpAndSettle();
      expect(find.text('1 tòa nhà / nhà trọ'), findsOneWidget);
      final card = tester.widget<BuildingDiscoveryCard>(
        find.byType(BuildingDiscoveryCard).first,
      );
      card.onOpen();
      await tester.pumpAndSettle();
      expect(find.text('2 phòng trống'), findsOneWidget);
      expect(find.text('An Phú'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('building-room-search')),
        '102',
      );
      await tester.pumpAndSettle();
      expect(find.text('1 phòng trống'), findsOneWidget);
      final roomCard = tester.widget<RoomCard>(find.byType(RoomCard).first);
      expect(roomCard.room.id, '102');
      roomCard.onSave!();
      await tester.pumpAndSettle();
      expect(favorites, {'102'});
      await tester.tap(find.text('Đã lưu'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<RoomCard>(find.byType(RoomCard).first).room.id,
        '102',
      );
      await tester.tap(find.text('Tìm tòa nhà'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(RoomCard), findsNothing);
      expect(find.byKey(const ValueKey('building-search')), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('building-search')))
            .controller
            ?.text,
        'an phu',
      );
      expect(calls.where((c) => c == 'GET /rooms').length, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
