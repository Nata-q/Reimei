import 'package:material_ui/material_ui.dart';

/// Icône de catégorie : bouteille, conserve, médical, énergie, ou libellé.
class ResourceCategoryIcon extends StatelessWidget {
  const ResourceCategoryIcon({
    super.key,
    required this.iconKey,
    this.size = 28,
    this.color,
  });

  final String iconKey;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final iconColor = color ?? Theme.of(context).colorScheme.primary;
    return switch (iconKey) {
      'water' => CustomPaint(
          size: Size.square(size),
          painter: _WaterBottlePainter(iconColor),
        ),
      'food' => CustomPaint(
          size: Size.square(size),
          painter: _CannedFoodPainter(iconColor),
        ),
      'medical' => Icon(
          Icons.medical_services_outlined,
          size: size,
          color: iconColor,
        ),
      'energy' => Icon(
          Icons.handyman_outlined,
          size: size,
          color: iconColor,
        ),
      'custom' => Icon(
          Icons.label_outline,
          size: size,
          color: iconColor,
        ),
      _ => Icon(
          Icons.category_outlined,
          size: size,
          color: iconColor,
        ),
    };
  }
}

class _WaterBottlePainter extends CustomPainter {
  const _WaterBottlePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.08
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final w = size.width;
    final h = size.height;
    final path = Path()
      ..moveTo(w * 0.40, h * 0.08)
      ..lineTo(w * 0.60, h * 0.08)
      ..lineTo(w * 0.60, h * 0.20)
      ..lineTo(w * 0.68, h * 0.30)
      ..lineTo(w * 0.68, h * 0.88)
      ..quadraticBezierTo(w * 0.68, h * 0.94, w * 0.60, h * 0.94)
      ..lineTo(w * 0.40, h * 0.94)
      ..quadraticBezierTo(w * 0.32, h * 0.94, w * 0.32, h * 0.88)
      ..lineTo(w * 0.32, h * 0.30)
      ..lineTo(w * 0.40, h * 0.20)
      ..close();
    canvas.drawPath(path, paint);

    final cap = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromLTRBR(
        w * 0.38,
        h * 0.04,
        w * 0.62,
        h * 0.12,
        Radius.circular(w * 0.04),
      ),
      cap,
    );

    canvas.drawLine(
      Offset(w * 0.38, h * 0.52),
      Offset(w * 0.62, h * 0.52),
      paint..strokeWidth = size.width * 0.06,
    );
  }

  @override
  bool shouldRepaint(covariant _WaterBottlePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _CannedFoodPainter extends CustomPainter {
  const _CannedFoodPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.08
      ..strokeJoin = StrokeJoin.round;

    final w = size.width;
    final h = size.height;
    final body = RRect.fromLTRBR(
      w * 0.22,
      h * 0.22,
      w * 0.78,
      h * 0.88,
      Radius.circular(w * 0.08),
    );
    canvas.drawRRect(body, stroke);
    canvas.drawOval(
      Rect.fromLTRB(w * 0.22, h * 0.12, w * 0.78, h * 0.34),
      stroke,
    );
    canvas.drawLine(
      Offset(w * 0.30, h * 0.52),
      Offset(w * 0.70, h * 0.52),
      stroke..strokeWidth = size.width * 0.06,
    );
    canvas.drawLine(
      Offset(w * 0.30, h * 0.64),
      Offset(w * 0.70, h * 0.64),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _CannedFoodPainter oldDelegate) =>
      oldDelegate.color != color;
}
