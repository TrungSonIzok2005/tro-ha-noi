import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tro_hanoi/api.dart';
import 'package:tro_hanoi/design.dart';
import 'package:tro_hanoi/home_screen.dart';
import 'package:tro_hanoi/landlord_buildings.dart';
import 'package:tro_hanoi/models.dart';
import 'package:tro_hanoi/room_widgets.dart';

final building = <String, dynamic>{
  'id': 'b1',
  'name': 'Nhà An Phú',
  'district': 'Cầu Giấy',
  'address': 'Dịch Vọng, Hà Nội',
  'floors': 3,
  'notes': '',
  'total_rooms': 3,
  'vacant_rooms': 1,
  'occupied_rooms': 1,
  'unavailable_rooms': 1,
};
Json room(
  String id, {
  bool available = true,
  String buildingId = 'b1',
  int floor = 1,
}) => Room(
  id: id,
  title: 'Phòng $id',
  district: 'Cầu Giấy',
  address: 'Dịch Vọng, Hà Nội',
  price: 3000000,
  area: 25,
  description: 'Phòng khép kín có cửa sổ',
  phone: '0912345678',
  available: available,
  ownerId: 'owner',
  buildingId: buildingId,
  buildingName: buildingId.isEmpty ? '' : 'Nhà An Phú',
  roomNumber: id,
  floor: buildingId.isEmpty ? null : floor,
).toJson();
http.Response response(dynamic value, [int status = 200]) => http.Response(
  jsonEncode(value),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
Session session(MockClient client, {String role = 'landlord'}) =>
    Session(api: Api('https://example.test', client: client))
      ..user = {
        'id': 'owner',
        'name': 'Chủ trọ',
        'role': role,
        'phone': '0912345678',
        'email': 'owner@example.test',
      };
Future<void> viewport(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Finder input(String label) => find.widgetWithText(TextFormField, label);

Future<void> scroll(WidgetTester tester, Finder target, double delta) async {
  for (var i = 0; i < 30 && target.hitTestable().evaluate().isEmpty; i++) {
    await tester.drag(
      find.byType(Scrollable).hitTestable().first,
      Offset(0, -delta),
    );
    await tester.pumpAndSettle();
  }
  expect(target.hitTestable(), findsWidgets);
}

void main() {
  testWidgets(
    'Landlord lazily loads building tab and filters vacant rooms by floor',
    (tester) async {
      await viewport(tester);
      final calls = <String>[];
      final s = session(
        MockClient((req) async {
          calls.add(req.url.path);
          return response(switch (req.url.path) {
            '/rooms' => [
              room('101'),
              room('201', floor: 2),
              room('301', available: false, floor: 3),
            ],
            '/landlord/buildings' => [building],
            '/landlord/leases' => [
              {'room_id': '201', 'status': 'active'},
            ],
            _ => [],
          });
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: HomeScreen(session: s),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, isNot(contains('/landlord/buildings')));
      await tester.tap(find.text('Tòa nhà'));
      await tester.pumpAndSettle();
      expect(calls.where((p) => p == '/landlord/buildings').length, 1);
      await scroll(tester, find.text('Phòng trống'), 180);
      await tester.tap(find.text('Phòng trống'));
      await tester.pumpAndSettle();
      expect(find.text('Tầng 1'), findsOneWidget);
      expect(find.text('Tầng 2'), findsNothing);
      final filter = find.byType(DropdownButtonFormField<String>);
      await tester.ensureVisible(filter);
      await tester.tap(filter);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tất cả phòng').last);
      await tester.pumpAndSettle();
      await scroll(tester, find.text('Tầng 2'), 180);
      expect(find.text('Tầng 2'), findsOneWidget);
      expect(find.text('Đang thuê / giữ chỗ'), findsOneWidget);
      await scroll(tester, find.text('Tầng 3'), 180);
      expect(find.text('Tạm ngừng nhận khách'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Create a building validates floors and updates its shared API list',
    (tester) async {
      await viewport(tester);
      Json? posted;
      final s = session(
        MockClient((req) async {
          if (req.method == 'POST') {
            posted = jsonDecode(req.body) as Json;
            return response({'id': 'b1'}, 201);
          }
          if (req.url.path == '/landlord/buildings') {
            return response(
              posted == null
                  ? []
                  : [
                      {
                        ...building,
                        ...posted!,
                        'total_rooms': 0,
                        'vacant_rooms': 0,
                        'occupied_rooms': 0,
                        'unavailable_rooms': 0,
                      },
                    ],
            );
          }
          return response([]);
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(body: LandlordBuildingsScreen(session: s)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thêm tòa nhà'));
      await tester.pumpAndSettle();
      await tester.enterText(input('Tên tòa nhà'), 'Tòa nhà mới');
      await tester.enterText(input('Địa chỉ tòa nhà'), 'Dịch Vọng, Cầu Giấy');
      await tester.enterText(input('Số tầng'), '0');
      await scroll(tester, find.text('Lưu tòa nhà'), 250);
      await tester.tap(find.text('Lưu tòa nhà'));
      await tester.pumpAndSettle();
      expect(posted, isNull);
      await tester.ensureVisible(input('Số tầng'));
      await tester.enterText(input('Số tầng'), '3');
      await tester.ensureVisible(find.text('Lưu tòa nhà'));
      await tester.tap(find.text('Lưu tòa nhà'));
      await tester.pumpAndSettle();
      expect(posted?['floors'], 3);
      expect(posted?['name'], 'Tòa nhà mới');
      expect(find.text('Tòa nhà mới'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Location editor attaches an existing room without rewriting room content',
    (tester) async {
      await viewport(tester);
      Json? location;
      final methods = <String>[];
      final s = session(
        MockClient((req) async {
          methods.add('${req.method} ${req.url.path}');
          if (req.method == 'PUT') {
            location = jsonDecode(req.body) as Json;
            return response({'ok': true});
          }
          return response(switch (req.url.path) {
            '/landlord/buildings' => [
              {...building, 'total_rooms': location == null ? 0 : 1},
            ],
            '/rooms' => [room('101', buildingId: location == null ? '' : 'b1')],
            _ => [],
          });
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(body: LandlordBuildingsScreen(session: s)),
        ),
      );
      await tester.pumpAndSettle();
      await scroll(tester, find.text('Xem phòng'), 180);
      await tester.tap(find.text('Xem phòng'));
      await tester.pumpAndSettle();
      await scroll(tester, find.text('Gắn phòng đã có'), 180);
      await tester.tap(find.text('Gắn phòng đã có'));
      await tester.pumpAndSettle();
      await tester.enterText(input('Số phòng'), '101');
      await tester.enterText(input('Tầng'), '1');
      await tester.ensureVisible(find.text('Lưu vị trí'));
      await tester.tap(find.text('Lưu vị trí'));
      await tester.pumpAndSettle();
      expect(location, {
        'room_id': '101',
        'buildingId': 'b1',
        'roomNumber': '101',
        'floor': 1,
      });
      expect(methods.where((p) => p.startsWith('PUT')), [
        'PUT /landlord/rooms/101/location',
      ]);
      await scroll(tester, find.text('Phòng 101').first, 180);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Room editor preserves building assignment when only listing content changes',
    (tester) async {
      await viewport(tester);
      Room? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await Navigator.push<Room>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RoomEditor(
                        room: Room.fromJson(room('201', floor: 2)),
                        buildings: [building],
                      ),
                    ),
                  );
                },
                child: const Text('Mở'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Mở'));
      await tester.pumpAndSettle();
      await scroll(tester, find.text('Lưu tin đăng'), 300);
      await tester.tap(find.text('Lưu tin đăng'));
      await tester.pumpAndSettle();
      expect(result?.buildingId, 'b1');
      expect(result?.roomNumber, '201');
      expect(result?.floor, 2);
      expect(result?.toJson()['buildingId'], 'b1');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Tenant cannot access building management or send owner requests',
    (tester) async {
      final calls = <String>[];
      final s = session(
        MockClient((req) async {
          calls.add(req.url.path);
          return response([]);
        }),
        role: 'tenant',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: LandlordBuildingsScreen(session: s)),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      expect(find.text('Chức năng chỉ dành cho chủ trọ.'), findsOneWidget);
    },
  );
}
