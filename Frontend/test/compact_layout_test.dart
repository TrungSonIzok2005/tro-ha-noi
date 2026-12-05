import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tro_hanoi/api.dart';
import 'package:tro_hanoi/design.dart';
import 'package:tro_hanoi/home_screen.dart';
import 'package:tro_hanoi/models.dart';
import 'package:tro_hanoi/tenant_building_discovery.dart';

void main() {
  testWidgets('A thousand appointments build only visible rows', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var loads = 0;
    final records = List.generate(
      1000,
      (i) => {
        'id': 'b-$i',
        'title': 'Lịch hẹn kiểm thử $i',
        'name': 'Nguyễn An',
        'scheduled': '2026-12-10T10:00:00+07:00',
        'phone': '0912345678',
        'message': '',
        'status': 'pending',
      },
    );
    final s = Session(
      api: Api(
        'https://example.test',
        client: MockClient((req) async {
          Object result = [];
          if (req.url.path == '/bookings') {
            loads++;
            result = records;
          }
          if (req.url.path == '/notifications') result = {'unread_count': 0};
          return http.Response(
            jsonEncode(result),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      ),
    )..user = {'id': 'u1', 'name': 'Nguyễn An', 'role': 'tenant'};
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: HomeScreen(session: s),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lịch hẹn'));
    await tester.pumpAndSettle();
    expect(find.text('Lịch hẹn kiểm thử 0'), findsOneWidget);
    expect(find.text('Lịch hẹn kiểm thử 999'), findsNothing);
    expect(tester.widgetList<Card>(find.byType(Card)).length, lessThan(12));
    await tester.drag(find.byType(ListView).first, const Offset(0, -650));
    await tester.pumpAndSettle();
    expect(tester.widgetList<Card>(find.byType(Card)).length, lessThan(12));
    expect(loads, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Compact building card fits small screens and large text', (
    tester,
  ) async {
    final room = Room.fromJson({
      ...sampleRooms.first.toJson(),
      'buildingId': 'b1',
      'buildingName': 'Nhà trọ An Phú dành cho sinh viên và người lao động',
      'buildingAddress': 'Đường Dịch Vọng Hậu, Cầu Giấy, Hà Nội',
      'buildingDistrict': 'Cầu Giấy',
    });
    for (final width in [320.0, 390.0, 760.0]) {
      for (final scale in [1.0, 1.6]) {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        await tester.pumpWidget(
          MaterialApp(
            theme: appTheme(),
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 844),
                textScaler: TextScaler.linear(scale),
              ),
              child: Scaffold(
                body: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    BuildingDiscoveryCard(
                      building: BuildingListing('b1', [room]),
                      onOpen: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'width=$width, text scale=$scale',
        );
        expect(find.text('1 phòng trống'), findsOneWidget);
      }
    }
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
