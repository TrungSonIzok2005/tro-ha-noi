import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tro_hanoi/api.dart';
import 'package:tro_hanoi/auth_screen.dart';
import 'package:tro_hanoi/home_screen.dart';
import 'package:tro_hanoi/tenant_assistant.dart';

Session inputSession({bool tenant = false}) {
  final s = Session(
    api: Api(
      'https://example.test',
      client: MockClient((request) async {
        final Object body = request.url.path.endsWith('/status')
            ? {'ai_configured': false, 'suggestions': <String>[]}
            : request.url.path == '/notifications'
            ? {'unread_count': 0, 'items': <Object>[]}
            : <Object>[];
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    ),
  );
  if (tenant) s.user = {'id': 'u1', 'role': 'tenant', 'name': 'Nguyễn An'};
  return s;
}

// Simulate IMEs replacing a composing word, committing it, moving the caret
// back into a sentence and replacing that word. Rebuild/debounce must leave
// both the text and the IME's composing range intact.
Future<void> checkComposition(WidgetTester tester, Finder field) async {
  await tester.showKeyboard(field);
  final editable = find.descendant(
    of: field,
    matching: find.byType(EditableText),
  );
  final config = tester.testTextInput.setClientArgs!;
  expect(config['autocorrect'], false);
  expect(config['enableSuggestions'], true);
  expect(config['hintLocales'], contains('vi-VN'));

  for (final word in [
    'T',
    'Ti',
    'Tì',
    'Tìm',
    'Tìm phòng',
    'Tìm phòng Cầu Giấy dưới 3 triệu',
  ]) {
    final value = TextEditingValue(
      text: word,
      selection: TextSelection.collapsed(offset: word.length),
      composing: TextRange(start: word.lastIndexOf(' ') + 1, end: word.length),
    );
    tester.testTextInput.updateEditingValue(value);
    await tester.pump(const Duration(milliseconds: 150));
    expect(tester.widget<EditableText>(editable).controller.value, value);
    expect(tester.widget<EditableText>(editable).focusNode.hasFocus, true);
  }
  const sentence = 'Tìm phòng Cầu Giấy dưới 3 triệu';
  const finished = TextEditingValue(
    text: sentence,
    selection: TextSelection.collapsed(offset: sentence.length),
  );
  tester.testTextInput.updateEditingValue(finished);
  await tester.pump(const Duration(milliseconds: 150));
  expect(tester.widget<EditableText>(editable).controller.value, finished);
  const edited = TextEditingValue(
    text: 'Tìm phòng Hà Đông dưới 3 triệu',
    selection: TextSelection.collapsed(offset: 17),
    composing: TextRange(start: 10, end: 17),
  );
  tester.testTextInput.updateEditingValue(edited);
  await tester.pump(const Duration(milliseconds: 150));
  expect(tester.widget<EditableText>(editable).controller.value, edited);
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('Chat preserves Vietnamese composition, edits and caret', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TenantAssistantScreen(session: inputSession(tenant: true)),
      ),
    );
    await tester.pumpAndSettle();
    await checkComposition(tester, find.byType(TextField));
  });

  testWidgets('Registration name preserves Vietnamese composition and caret', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: AuthScreen(session: inputSession())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chưa có tài khoản? Đăng ký'));
    await tester.pumpAndSettle();
    await checkComposition(tester, find.byType(TextFormField).first);
  });

  testWidgets('Building search debounce preserves Vietnamese IME state', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: HomeScreen(session: inputSession(tenant: true))),
    );
    await tester.pumpAndSettle();
    await checkComposition(
      tester,
      find.byKey(const ValueKey('building-search')),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
