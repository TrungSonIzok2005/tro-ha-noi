import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tro_hanoi/api.dart';
import 'package:tro_hanoi/main.dart';
import 'package:tro_hanoi/models.dart';

void main() {
  late Set<String> favorites;
  Session session(String role, {bool loggedIn = true}) {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues(
      loggedIn ? {'session:http://localhost:8000': 'test-token'} : {},
    );
    favorites = {};
    final user = {
      'id': 'user-1',
      'role': role,
      'name': 'Nguyễn An',
      'email': 'an@example.test',
      'phone': '0912345678',
      'blocked': 0,
    };
    final client = MockClient((req) async {
      Object result = {};
      if (req.url.path == '/me') result = user;
      if (req.url.path == '/auth/login' || req.url.path == '/auth/register') {
        result = {'token': 'test-token', 'user': user};
      }
      if (req.url.path == '/rooms') {
        result = sampleRooms
            .map(
              (r) => {
                ...r.toJson(),
                'ownerId': role == 'landlord' ? 'user-1' : 'other',
              },
            )
            .toList();
      }
      if (['/bookings', '/reports', '/reviews'].contains(req.url.path)) {
        result = [];
      }
      if (req.url.path == '/admin/users') result = [user];
      if (req.url.path == '/admin/stats') {
        result = {'users': 1, 'rooms': 5, 'pending': 0, 'reports': 0};
      }
      if (req.url.path.startsWith('/favorites/')) {
        final id = req.url.pathSegments.last;
        (jsonDecode(req.body) as Map)['saved'] == true
            ? favorites.add(id)
            : favorites.remove(id);
        result = {'ok': true};
      }
      if (req.url.path == '/favorites') result = favorites.toList();
      return http.Response(
        jsonEncode(result),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
    return Session(api: Api('http://localhost:8000', client: client));
  }

  Future<void> start(WidgetTester tester, Session s) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(TroApp(session: s));
    await tester.pumpAndSettle();
  }

  testWidgets('Registration only offers tenant and landlord', (tester) async {
    await start(tester, session('tenant', loggedIn: false));
    await tester.tap(find.text('Chưa có tài khoản? Đăng ký'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    expect(find.text('Chủ trọ'), findsWidgets);
    expect(find.text('Sinh viên / Người lao động'), findsWidgets);
    expect(find.text('Quản trị viên'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Tenant searches and saves through API', (tester) async {
    await start(tester, session('tenant'));
    expect(find.text('Quản lý'), findsNothing);
    expect(find.text('Đăng phòng'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'cau giay');
    await tester.pumpAndSettle();
    expect(find.text('1 tòa nhà / nhà trọ'), findsOneWidget);
    final openBuilding = find.text('Xem phòng trong tòa');
    for (
      var i = 0;
      i < 15 && openBuilding.hitTestable().evaluate().isEmpty;
      i++
    ) {
      await tester.drag(
        find.byType(Scrollable).hitTestable().first,
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
    }
    await tester.tap(openBuilding);
    await tester.pumpAndSettle();
    expect(find.text('1 phòng trống'), findsOneWidget);
    final save = find.widgetWithIcon(IconButton, Icons.favorite_border).first;
    for (var i = 0; i < 15 && save.hitTestable().evaluate().isEmpty; i++) {
      await tester.drag(
        find.byType(Scrollable).hitTestable().first,
        const Offset(0, -180),
      );
      await tester.pumpAndSettle();
    }
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(favorites, {'sample-1'});
    await tester.tap(find.text('Đã lưu'));
    await tester.pumpAndSettle();
    expect(find.text('1 phòng'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Landlord has rooms and appointment workflow only', (
    tester,
  ) async {
    await start(tester, session('landlord'));
    expect(find.text('Đăng phòng'), findsOneWidget);
    expect(find.text('Đã lưu'), findsNothing);
    expect(find.text('Tài khoản'), findsNothing);
    await tester.tap(find.text('Lịch hẹn'));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có lịch hẹn xem phòng.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Admin has moderation users reviews and reports', (tester) async {
    await start(tester, session('admin'));
    expect(find.text('Đăng phòng'), findsNothing);
    for (final tab in ['Tài khoản', 'Đánh giá', 'Báo cáo']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(find.text(tab), findsWidgets);
      expect(tester.takeException(), isNull);
    }
  });
  testWidgets('Login persists session, logout clears it', (tester) async {
    final s = session('tenant', loggedIn: false);
    await start(tester, s);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'an@example.test',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Mật khẩu'),
      'password-12345',
    );
    await tester.tap(find.text('Đăng nhập'));
    await tester.pumpAndSettle();
    expect(s.userId, 'user-1');
    expect(await s.storage.read(key: s.tokenKey), 'test-token');
    await tester.tap(find.text('Cá nhân'));
    await tester.pumpAndSettle();
    final logout = find.text('Đăng xuất');
    await tester.ensureVisible(logout);
    await tester.pumpAndSettle();
    await tester.tap(logout);
    await tester.pumpAndSettle();
    expect(s.user, isNull);
    expect(await s.storage.read(key: s.tokenKey), isNull);
    expect(find.text('Đăng nhập'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
