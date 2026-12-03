import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tro_hanoi/api.dart';
import 'package:tro_hanoi/design.dart';
import 'package:tro_hanoi/tenant_qr_payment.dart';

const image =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/l9sAAAAASUVORK5CYII=';
http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
void main() {
  Future<void> render(WidgetTester tester, MockClient client) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: TenantQrPayment(
          session: Session(api: Api('http://localhost', client: client)),
          identity: 'invoice-test',
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Map<String, dynamic> data({
    bool configured = true,
    List<Map> transfers = const [],
    int remaining = 3305000,
  }) => {
    'invoice_id': 'invoice-test',
    'title': 'Phòng kiểm thử QR',
    'period': '2026-12',
    'remaining': remaining,
    'memo': 'TRO INVOICE-TEST',
    'has_pending': transfers.any((r) => r['status'] == 'pending'),
    'profile': configured
        ? {
            'configured': true,
            'bank_name': 'TEST BANK',
            'account_number': '0000000000',
            'account_name': 'TEST ONLY',
            'instructions': '',
            'revision': 'test-revision',
            'qr_image': 'data:image/png;base64,$image',
          }
        : {'configured': false},
    'transfers': transfers,
  };

  testWidgets('Missing owner QR does not allow a transfer declaration', (
    tester,
  ) async {
    final calls = <String>[];
    await render(
      tester,
      MockClient((req) async {
        calls.add(req.method);
        return jsonResponse(data(configured: false));
      }),
    );
    expect(find.textContaining('Chủ trọ chưa cấu hình'), findsOneWidget);
    expect(find.text('Tôi đã chuyển khoản'), findsNothing);
    expect(calls, ['GET']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Declaration retry is idempotent and invoice waits for owner confirmation',
    (tester) async {
      final posts = <Map>[];
      var declared = false, approved = false;
      final transfer = {
        'id': 'transfer-test',
        'amount': 3305000,
        'paid_on': '2026-12-04',
        'reference': 'TEST-REF',
        'review_note': '',
      };
      await render(
        tester,
        MockClient((req) async {
          if (req.method == 'POST') {
            posts.add(jsonDecode(req.body) as Map);
            if (posts.length == 1) {
              return jsonResponse({
                'error': 'Mạng tạm gián đoạn, thử lại.',
              }, 503);
            }
            declared = true;
            return jsonResponse({...transfer, 'status': 'pending'}, 201);
          }
          return jsonResponse(
            data(
              configured: !approved,
              remaining: approved ? 0 : 3305000,
              transfers: declared
                  ? [
                      {
                        ...transfer,
                        'status': approved ? 'approved' : 'pending',
                      },
                    ]
                  : [],
            ),
          );
        }),
      );
      expect(find.text('TEST BANK'), findsOneWidget);
      expect(find.text('0000000000'), findsOneWidget);
      expect(find.text('TRO INVOICE-TEST'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Tôi đã chuyển khoản'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Tôi đã chuyển khoản'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tôi đã chuyển khoản'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Mã giao dịch / ghi chú (nếu có)'),
        'TEST-REF',
      );
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Gửi chủ trọ xác nhận'));
      await tester.tap(find.text('Gửi chủ trọ xác nhận'));
      await tester.pumpAndSettle();
      expect(find.text('Mạng tạm gián đoạn, thử lại.'), findsOneWidget);
      await tester.tap(find.text('Gửi chủ trọ xác nhận'));
      await tester.pumpAndSettle();
      expect(posts.length, 2);
      expect(posts[0], posts[1]);
      expect(posts[1]['profile_revision'], 'test-revision');
      expect(posts[1]['amount'], 3305000);
      expect(posts[1]['reference'], 'TEST-REF');
      expect(find.text('Chờ chủ trọ xác nhận'), findsOneWidget);
      expect(find.text('Tôi đã chuyển khoản'), findsNothing);
      expect(find.text('3.305.000 ₫'), findsOneWidget);
      approved = true;
      await tester.tap(find.byTooltip('Tải lại thanh toán'));
      await tester.pumpAndSettle();
      expect(find.text('Hóa đơn đã được thanh toán đủ.'), findsOneWidget);
      expect(find.text('Chủ trọ đã nhận tiền'), findsOneWidget);
      expect(posts.length, 2);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Losing billing access removes the cached QR', (tester) async {
    var denied = false;
    await render(
      tester,
      MockClient(
        (req) async => denied
            ? jsonResponse({'error': 'Không còn quyền xem.'}, 404)
            : jsonResponse(data()),
      ),
    );
    expect(find.text('TEST BANK'), findsOneWidget);
    denied = true;
    await tester.tap(find.byTooltip('Tải lại thanh toán'));
    await tester.pumpAndSettle();
    expect(find.text('Không còn quyền xem.'), findsOneWidget);
    expect(find.text('TEST BANK'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
