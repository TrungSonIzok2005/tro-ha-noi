import 'package:flutter/material.dart';

class DevelopmentCredits extends StatelessWidget {
  const DevelopmentCredits({super.key});

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'Team Jutipier424',
        style: TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w800,
          color: Color(0xFF176B51),
        ),
      ),
      const SizedBox(height: 10),
      const Text(
        'Phần mềm được nghiên cứu và phát triển bởi Team Jutipier424 và Suport Hoàng.',
        style: TextStyle(fontSize: 13, height: 1.6),
      ),
      const SizedBox(height: 16),
      for (final credit in const [
        ('Leader Dev', 'Trung Sơn'),
        ('Dev', 'Thành Tài'),
        ('Suport Dev', 'Hoàng'),
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${credit.$1}: ',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                TextSpan(text: credit.$2),
              ],
            ),
            style: const TextStyle(fontSize: 13, height: 1.5),
          ),
        ),
    ],
  );
}

void showDevelopmentCredits(BuildContext context) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Đội ngũ phát triển'),
      content: const SingleChildScrollView(child: DevelopmentCredits()),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Đóng'),
        ),
      ],
    ),
  );
}
