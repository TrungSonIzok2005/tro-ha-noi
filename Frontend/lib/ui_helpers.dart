import 'package:flutter/material.dart';

// Tell Android IMEs to prefer Vietnamese without replacing their composing
// range or selection. Keep suggestions available for Telex/VNI composition.
const vietnameseInputLocales = [Locale('vi', 'VN'), Locale('en', 'US')];

void message(BuildContext context, Object text) {
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(text.toString())));
  }
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String content,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Xác nhận'),
          ),
        ],
      ),
    ) ??
    false;
Future<String?> askText(
  BuildContext context,
  String title, {
  String initial = '',
  int minimum = 5,
  int maximum = 1500,
  bool secret = false,
}) async {
  final controller = TextEditingController(text: initial);
  final key = GlobalKey<FormState>();
  final result = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Form(
        key: key,
        child: TextFormField(
          controller: controller,
          autocorrect: false,
          enableSuggestions: !secret,
          hintLocales: secret ? const [] : vietnameseInputLocales,
          autofocus: true,
          obscureText: secret,
          maxLines: secret ? 1 : 4,
          maxLength: maximum,
          validator: (v) => (v?.trim().length ?? 0) < minimum
              ? 'Nhập ít nhất $minimum ký tự'
              : null,
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Hủy')),
        FilledButton(
          onPressed: () {
            if (key.currentState!.validate()) {
              Navigator.pop(c, controller.text.trim());
            }
          },
          child: const Text('Lưu'),
        ),
      ],
    ),
  );
  await Future<void>.delayed(const Duration(milliseconds: 300));
  controller.dispose();
  return result;
}

Widget empty(String text) => Padding(
  padding: const EdgeInsets.all(32),
  child: Center(
    child: Column(
      children: [
        const Icon(Icons.inbox_outlined, size: 48, color: Colors.grey),
        const SizedBox(height: 16),
        Text(text, textAlign: TextAlign.center),
      ],
    ),
  ),
);
String localDate(String value) {
  final date = DateTime.tryParse(value)?.toLocal();
  if (date == null) return value;
  return '${date.day}/${date.month}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
}
