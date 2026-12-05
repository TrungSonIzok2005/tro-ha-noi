import 'package:flutter/material.dart';

const ink = Color(0xFF203B34);
const forest = Color(0xFF176B51);
const paper = Color(0xFFF6F7F3);

ThemeData appTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: forest, surface: Colors.white),
  );
  final outline = OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: Color(0xFFE4E8E1)),
  );
  return base.copyWith(
    scaffoldBackgroundColor: paper,
    textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
    appBarTheme: const AppBarTheme(
      backgroundColor: paper,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: ink,
        fontSize: 22,
        fontWeight: FontWeight.w800,
        letterSpacing: -.5,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: outline,
      enabledBorder: outline,
      focusedBorder: outline.copyWith(
        borderSide: const BorderSide(color: forest, width: 1.6),
      ),
      prefixIconColor: forest,
      labelStyle: const TextStyle(color: Color(0xFF60736B)),
      hintStyle: const TextStyle(color: Color(0xFF7A8982), fontSize: 14),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: forest,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 46),
        side: const BorderSide(color: Color(0xFFCDDAD1)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFE8EBE5)),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: Colors.white,
      selectedColor: const Color(0xFFDDECE2),
      side: const BorderSide(color: Color(0xFFE1E6DE)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      labelStyle: const TextStyle(
        color: ink,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: const Color(0xFFDCEDE2),
      elevation: 0,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w800
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? forest
              : const Color(0xFF728077),
        ),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: forest,
      foregroundColor: Colors.white,
      elevation: 1,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: ink,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dividerTheme: const DividerThemeData(
      color: Color(0xFFE3E8E1),
      thickness: 1,
    ),
  );
}

class BrandMark extends StatelessWidget {
  const BrandMark({super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: forest,
          borderRadius: BorderRadius.circular(13),
        ),
        child: const Icon(Icons.roofing_rounded, color: Colors.white, size: 24),
      ),
      const SizedBox(width: 10),
      const Text(
        'trọ hà nội',
        style: TextStyle(
          color: ink,
          fontSize: 24,
          fontWeight: FontWeight.w800,
          letterSpacing: -.8,
        ),
      ),
    ],
  );
}

class WelcomeArt extends StatelessWidget {
  const WelcomeArt({super.key});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: SizedBox(
      height: 125,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const RoomIllustration(variant: 0),
          Positioned(
            left: 16,
            bottom: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .94),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.favorite, size: 13, color: forest),
                  SizedBox(width: 6),
                  Text(
                    'Một chỗ ở. Một khởi đầu mới.',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class DiscoverBanner extends StatelessWidget {
  const DiscoverBanner({super.key});
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: const Color(0xFFE5EFE5),
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.location_on_outlined, size: 15, color: forest),
            SizedBox(width: 5),
            Text(
              'KHÁM PHÁ HÀ NỘI',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.8,
                color: forest,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Text(
          'Chỗ ở hợp ý.\nCuộc sống hợp gu.',
          style: TextStyle(
            fontSize: 29,
            fontWeight: FontWeight.w800,
            height: 1.12,
            letterSpacing: -.9,
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Tìm không gian của riêng bạn,\nngay giữa lòng thành phố.',
          style: TextStyle(fontSize: 13, color: Color(0xFF52685C), height: 1.5),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final text in [
              'Theo ngân sách',
              'Theo khu vực',
              'Theo tiện ích',
            ])
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .75),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  text,
                  style: const TextStyle(
                    color: forest,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
      ],
    ),
  );
}

class WorkspaceIntro extends StatelessWidget {
  final String title, subtitle;
  final IconData icon;
  const WorkspaceIntro({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
  });
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: ink,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF36594B),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: const Color(0xFFCEE7BA), size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: Color(0xFFD1DFD5),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// An intentionally illustrated interior: no remote images or misleading room photos.
class RoomIllustration extends StatelessWidget {
  final int variant;
  const RoomIllustration({super.key, this.variant = 0});
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      isComplex: true,
      painter: _InteriorPainter(variant),
      child: const SizedBox.expand(),
    ),
  );
}

class _InteriorPainter extends CustomPainter {
  final int variant;
  const _InteriorPainter(this.variant);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 400, size.height / 220);
    final palettes = [
      [
        const Color(0xFFF0E7D7),
        const Color(0xFF7E9C84),
        const Color(0xFFC2D1AB),
      ],
      [
        const Color(0xFFE8EBE0),
        const Color(0xFF78968F),
        const Color(0xFFB4CAC0),
      ],
      [
        const Color(0xFFF1E2D9),
        const Color(0xFFB77C61),
        const Color(0xFFE1B89A),
      ],
    ];
    final colors = palettes[variant.abs() % palettes.length];
    void rect(
      double x,
      double y,
      double w,
      double h,
      Color color, [
      double radius = 0,
    ]) => canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, w, h),
        Radius.circular(radius),
      ),
      Paint()..color = color,
    );
    void line(Offset a, Offset b, Color color, [double width = 1]) =>
        canvas.drawLine(
          a,
          b,
          Paint()
            ..color = color
            ..strokeWidth = width,
        );
    rect(0, 0, 400, 220, colors[0]);
    rect(0, 164, 400, 56, const Color(0xFFD8C7AC));
    for (var i = 0; i < 8; i++) {
      line(
        Offset(i * 65.0, 164),
        Offset(i * 70.0 - 35, 220),
        const Color(0xFFCAB79A),
      );
    }
    line(
      const Offset(0, 164),
      const Offset(400, 164),
      const Color(0xFFCAB79A),
      2,
    );
    // Window, daylight and curtains.
    rect(251, 26, 112, 111, const Color(0xFFC1D5CB), 5);
    rect(257, 32, 100, 99, const Color(0xFFE4EEE0), 2);
    canvas.drawCircle(
      const Offset(328, 57),
      17,
      Paint()..color = const Color(0xFFF4D39D),
    );
    final hills = Path()
      ..moveTo(257, 112)
      ..quadraticBezierTo(283, 67, 311, 106)
      ..quadraticBezierTo(332, 83, 357, 96)
      ..lineTo(357, 131)
      ..lineTo(257, 131)
      ..close();
    canvas.drawPath(hills, Paint()..color = const Color(0xFFA5BDA8));
    rect(304, 30, 5, 104, const Color(0xFFFAF7EE));
    rect(255, 79, 104, 4, const Color(0xFFFAF7EE));
    rect(242, 22, 13, 119, const Color(0xFFD4C6AE), 3);
    rect(359, 22, 13, 119, const Color(0xFFD4C6AE), 3);
    rect(239, 20, 136, 4, const Color(0xFF9F8D72), 2);
    // Rug and soft shadow.
    canvas.drawOval(
      const Rect.fromLTWH(36, 177, 295, 32),
      Paint()..color = const Color(0xFFF3ECE0),
    );
    canvas.drawOval(
      const Rect.fromLTWH(50, 176, 215, 22),
      Paint()..color = const Color(0xFFB9AA92).withValues(alpha: .35),
    );
    // Bed, pillows and linen.
    rect(52, 89, 180, 80, colors[1], 12);
    rect(59, 100, 166, 45, colors[2], 8);
    rect(49, 132, 190, 52, const Color(0xFFFAF6EB), 9);
    rect(50, 157, 188, 26, colors[1], 7);
    rect(67, 115, 64, 30, const Color(0xFFFFFCF3), 7);
    rect(139, 115, 66, 30, const Color(0xFFF0E7D5), 7);
    rect(124, 143, 105, 41, colors[2], 5);
    for (var i = 0; i < 6; i++) {
      line(
        Offset(136 + i * 14.0, 146),
        Offset(136 + i * 14.0, 181),
        colors[1].withValues(alpha: .22),
      );
    }
    rect(60, 183, 9, 12, const Color(0xFF89745D), 2);
    rect(220, 183, 9, 12, const Color(0xFF89745D), 2);
    // Wall art and pendant light.
    rect(78, 30, 50, 44, const Color(0xFFB99A76), 2);
    rect(82, 34, 42, 36, const Color(0xFFFFFAEF));
    canvas.drawCircle(
      const Offset(102, 49),
      10,
      Paint()..color = const Color(0xFFD4AB78),
    );
    rect(89, 61, 28, 2, colors[1]);
    line(
      const Offset(183, 0),
      const Offset(183, 31),
      const Color(0xFF9A896F),
      2,
    );
    final lamp = Path()
      ..moveTo(165, 48)
      ..lineTo(175, 29)
      ..lineTo(191, 29)
      ..lineTo(202, 48)
      ..close();
    canvas.drawPath(lamp, Paint()..color = const Color(0xFFBCA27A));
    // Side table, book, and plant.
    rect(259, 151, 59, 8, const Color(0xFFAE8964), 3);
    rect(265, 159, 5, 30, const Color(0xFF987555));
    rect(307, 159, 5, 30, const Color(0xFF987555));
    rect(270, 145, 26, 6, colors[1], 1);
    rect(276, 141, 26, 4, const Color(0xFFE3C28C), 1);
    rect(342, 157, 25, 31, const Color(0xFFB88566), 4);
    line(
      const Offset(355, 165),
      const Offset(355, 116),
      const Color(0xFF5D7859),
      3,
    );
    for (var i = 0; i < 4; i++) {
      final y = 120 + i * 9.0;
      canvas.drawOval(
        Rect.fromLTWH(i.isEven ? 337 : 354, y, 19, 10),
        Paint()
          ..color = i.isEven
              ? const Color(0xFF6C8B65)
              : const Color(0xFF8EA77A),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_InteriorPainter oldDelegate) =>
      oldDelegate.variant != variant;
}
