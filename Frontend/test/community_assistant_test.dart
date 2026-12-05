import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tro_hanoi/api.dart';
import 'package:tro_hanoi/design.dart';
import 'package:tro_hanoi/tenant_assistant.dart';
import 'package:tro_hanoi/community_screens.dart';

Session session(
  Future<http.Response> Function(http.Request) handler, {
  String role = 'tenant',
}) =>
    Session(api: Api('https://api.example.test', client: MockClient(handler)))
      ..user = {'id': 'u1', 'role': role};
http.Response ok(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  testWidgets(
    'assistant sends bounded history without AI consent and displays local answers',
    (tester) async {
      final sent = <Json>[];
      final s = session((req) async {
        if (req.url.path.endsWith('/status')) {
          return ok({
            'ai_configured': false,
            'suggestions': ['Tìm phòng Cầu Giấy'],
          });
        }
        sent.add(Json.from(jsonDecode(req.body) as Map));
        return ok({
          'answer': 'Có phòng theo ngân sách.',
          'rooms': [],
          'mode': 'local',
          'notice': 'Chưa sử dụng mô hình AI.',
        });
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: TenantAssistantScreen(session: s),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Chưa cấu hình khóa AI'), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNothing);
      await tester.tap(find.text('Tìm phòng Cầu Giấy'));
      await tester.pumpAndSettle();
      expect(find.text('Có phòng theo ngân sách.'), findsOneWidget);
      expect(sent.single['allowAi'], false);
      expect(sent.single['history'], isEmpty);
      await tester.enterText(find.byType(TextField), 'Dưới 3 triệu');
      await tester.tap(find.byTooltip('Gửi câu hỏi'));
      await tester.pumpAndSettle();
      expect((sent.last['history'] as List).length, 2);
      await tester.tap(find.byTooltip('Xóa hội thoại'));
      await tester.pumpAndSettle();
      expect(find.text('Có phòng theo ngân sách.'), findsNothing);
    },
  );

  testWidgets('provider sharing requires explicit tenant choice', (
    tester,
  ) async {
    Json? body;
    final s = session((req) async {
      if (req.url.path.endsWith('/status')) {
        return ok({
          'ai_configured': true,
          'mode': 'groq',
          'provider_label': 'Groq',
          'suggestions': ['Tìm phòng'],
          'disclosure': 'Câu hỏi gửi đến nhà cung cấp AI.',
        });
      }
      body = Json.from(jsonDecode(req.body) as Map);
      return ok({
        'answer': 'Tư vấn từ AI.',
        'rooms': [],
        'mode': 'groq',
        'notice': 'Kiểm tra lại thông tin.',
      });
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: TenantAssistantScreen(session: s),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      false,
    );
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tìm phòng'));
    await tester.pumpAndSettle();
    expect(body?['allowAi'], true);
    expect(body?['aiProvider'], 'groq');
    expect(find.text('Tư vấn · Groq AI'), findsOneWidget);
  });

  testWidgets(
    'inbox shows restriction, marks only selected notification read',
    (tester) async {
      var read = false;
      final calls = <String>[];
      final s = session((req) async {
        calls.add('${req.method} ${req.url.path}');
        if (req.method == 'PUT') {
          read = true;
          return ok({'ok': true});
        }
        if (req.url.path == '/notifications') {
          return ok({
            'unread_count': read ? 0 : 1,
            'items': [
              {
                'id': 'n1',
                'title': 'Đã xử lý',
                'body': 'Thông báo riêng.',
                'created': 1700000000,
                'read_at': read ? 1700000000 : 0,
                'item_id': '',
              },
            ],
          });
        }
        return ok({
          'restricted': true,
          'restricted_until': 1900000000,
          'reason': '3 vi phạm đã xác nhận.',
          'confirmed_count': 3,
          'violations': [],
        });
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: CommunityInboxScreen(session: s),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Đang hạn chế đăng nội dung'), findsOneWidget);
      await tester.tap(find.text('Đánh dấu đã đọc'));
      await tester.pumpAndSettle();
      expect(find.text('0 thông báo chưa đọc'), findsOneWidget);
      expect(calls, contains('PUT /notifications/n1/read'));
      expect(calls.any((c) => c.contains('/admin/')), false);
    },
  );
}
