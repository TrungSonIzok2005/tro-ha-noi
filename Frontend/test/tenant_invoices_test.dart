import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:tro_hanoi/api.dart';
import 'package:tro_hanoi/design.dart';
import 'package:tro_hanoi/home_screen.dart';
import 'package:tro_hanoi/models.dart';
import 'package:tro_hanoi/room_widgets.dart';
import 'package:tro_hanoi/tenant_invoices.dart';
import 'package:tro_hanoi/tenant_building_discovery.dart';

http.Response jsonResponse(String encoded, int status) => http.Response(
  encoded,
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  final bill = <String, dynamic>{
    'id': 'invoice-1',
    'period': '2026-12',
    'title': '[DEMO] Phòng của An',
    'due_date': '2026-12-10',
    'status': 'partial',
    'total': 3305000,
    'paid': 1000000,
    'remaining': 2305000,
    'rent': 3000000,
    'electricity_units': 50,
    'electricity_rate': 3500,
    'water_units': 4,
    'water_rate': 20000,
    'service_fee': 100000,
    'discount': 50000,
    'payment_count': 1,
    'notes': 'DEMO: không chuyển tiền thật.',
  };
  Future<void> viewport(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets(
    'Tenant reads invoice breakdown and payment history without write actions',
    (tester) async {
      await viewport(tester);
      final requests = <String>[];
      final session = Session(
        api: Api(
          'http://localhost:8000',
          client: MockClient((req) async {
            requests.add('${req.method} ${req.url.path}');
            if (req.url.path == '/tenant/invoices') {
              return jsonResponse(jsonEncode([bill]), 200);
            }
            if (req.url.path == '/tenant/invoices/invoice-1') {
              return jsonResponse(
                jsonEncode({
                  ...bill,
                  'payments': [
                    {
                      'id': 'p1',
                      'amount': 1000000,
                      'paid_on': '2026-12-03',
                      'method': 'cash',
                    },
                  ],
                }),
                200,
              );
            }
            return jsonResponse(jsonEncode({'error': 'Không có quyền.'}), 403);
          }),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(body: TenantInvoicesScreen(session: session)),
        ),
      );
      await tester.pumpAndSettle();
      expect(requests, ['GET /tenant/invoices']);
      expect(find.text('Hóa đơn của bạn'), findsOneWidget);
      final title = find.text('Tháng 2026-12');
      await tester.ensureVisible(title);
      await tester.pumpAndSettle();
      await tester.tap(title);
      await tester.pumpAndSettle();
      expect(requests, [
        'GET /tenant/invoices',
        'GET /tenant/invoices/invoice-1',
      ]);
      expect(find.text('Điện: 50 kWh × 3.500 ₫'), findsOneWidget);
      expect(find.text('Nước: 4 m³ × 20.000 ₫'), findsOneWidget);
      expect(find.text('2.305.000 ₫'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Lịch sử thu tiền (1)'), 250);
      await tester.pumpAndSettle();
      expect(find.text('03/12/2026 · Tiền mặt'), findsOneWidget);
      expect(find.text('Xác nhận đã nhận tiền'), findsNothing);
      expect(find.text('Sửa hóa đơn'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Cached invoices survive refresh failure and inactive tabs do not fetch',
    (tester) async {
      await viewport(tester);
      var fail = false;
      var requests = 0;
      final key = GlobalKey<TenantInvoicesScreenState>();
      final session = Session(
        api: Api(
          'http://localhost:8000',
          client: MockClient((req) async {
            requests++;
            return jsonResponse(
              jsonEncode(fail ? {'error': 'Lỗi mạng kiểm thử'} : [bill]),
              fail ? 503 : 200,
            );
          }),
        ),
      );
      Widget screen(bool active) => MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: TenantInvoicesScreen(
            key: key,
            session: session,
            active: active,
          ),
        ),
      );
      await tester.pumpWidget(screen(false));
      await tester.pumpAndSettle();
      expect(requests, 0);
      await tester.pumpWidget(screen(true));
      await tester.pumpAndSettle();
      expect(requests, 1);
      await tester.pumpWidget(screen(false));
      await tester.pumpWidget(screen(true));
      await tester.pumpAndSettle();
      expect(requests, 1);
      fail = true;
      final refresh = key.currentState!.reload();
      await tester.pumpAndSettle();
      await refresh;
      expect(find.text('Đang hiển thị dữ liệu lần tải trước.'), findsOneWidget);
      expect(find.text('Tháng 2026-12'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Large room list builds lazily; saving and viewing do not reload room list',
    (tester) async {
      await viewport(tester);
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final requests = <String>[];
      final records = List.generate(
        100,
        (index) => {
          ...sampleRooms.first.toJson(),
          'id': 'room-$index',
          'title': 'Phòng kiểm thử $index',
          'sample': false,
        },
      );
      final session =
          Session(
              api: Api(
                'http://localhost:8000',
                client: MockClient((req) async {
                  requests.add('${req.method} ${req.url.path}');
                  final Object result;
                  if (req.url.path == '/rooms') {
                    result = records;
                  } else if (req.url.path.startsWith('/rooms/')) {
                    result = records.first;
                  } else if (req.url.path.startsWith('/favorites/')) {
                    result = {'ok': true};
                  } else {
                    result = [];
                  }
                  return jsonResponse(jsonEncode(result), 200);
                }),
              ),
            )
            ..user = {
              'id': 'tenant-1',
              'role': 'tenant',
              'name': 'An',
              'email': 'an@example.test',
              'phone': '0912345678',
            }
            ..loading = false;
      // Build HomeScreen directly to isolate room loading and scrolling behavior.
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: HomeScreen(session: session),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(RoomCard), findsNothing);
      expect(find.byType(BuildingDiscoveryCard), findsOneWidget);
      tester
          .widget<BuildingDiscoveryCard>(find.byType(BuildingDiscoveryCard))
          .onOpen();
      await tester.pumpAndSettle();
      final builtCards = tester
          .widgetList<RoomCard>(find.byType(RoomCard))
          .length;
      expect(builtCards, greaterThan(0));
      expect(builtCards, lessThan(15));
      expect(requests.where((r) => r == 'GET /rooms').length, 1);
      final card = tester.widget<RoomCard>(find.byType(RoomCard).first);
      card.onSave!();
      await tester.pumpAndSettle();
      expect(requests.where((r) => r == 'GET /rooms').length, 1);
      expect(requests.where((r) => r.startsWith('PUT /favorites/')).length, 1);
      card.onOpen();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(requests.where((r) => r == 'GET /rooms').length, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
