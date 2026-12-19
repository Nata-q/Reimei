import 'package:material_ui/material_ui.dart';

import '../../core/models/resource_item.dart';

/// Icône de catégorie : bouteille, conserve, œuf, viande et poisson.
class ResourceCategoryIcon extends StatelessWidget {
  const ResourceCategoryIcon({
    super.key,
    required this.category,
    this.size = 28,
    this.color,
  });

  final ResourceCategory category;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final iconColor = color ?? Theme.of(context).colorScheme.primary;
    return switch (category) {
      ResourceCategory.water => CustomPaint(
          size: Size.square(size),
          painter: _WaterBottlePainter(iconColor),
        ),
      ResourceCategory.food => CustomPaint(
          size: Size.square(size),
          painter: _CannedFoodPainter(iconColor),
        ),
      ResourceCategory.eggs => Icon(
          Icons.egg_outlined,
          size: size,
          color: iconColor,
        ),
      ResourceCategory.meatFish => CustomPaint(
          size: Size.square(size),
          painter: _MeatFishPainter(iconColor),
        ),
      ResourceCategory.medicine ||
      ResourceCategory.battery ||
      ResourceCategory.shelter ||
      ResourceCategory.other =>
        Icon(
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

class _MeatFishPainter extends CustomPainter {
  const _MeatFishPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.08
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;

    final w = size.width;
    final h = size.height;

    // Viande : côtelette à gauche.
    final meat = Path()
      ..moveTo(w * 0.06, h * 0.38)
      ..quadraticBezierTo(w * 0.08, h * 0.14, w * 0.30, h * 0.12)
      ..quadraticBezierTo(w * 0.48, h * 0.14, w * 0.46, h * 0.40)
      ..lineTo(w * 0.40, h * 0.62)
      ..quadraticBezierTo(w * 0.22, h * 0.70, w * 0.08, h * 0.58)
      ..close();
    canvas.drawPath(meat, stroke);
    canvas.drawCircle(Offset(w * 0.24, h * 0.36), w * 0.055, stroke);

    // Poisson à droite.
    final fish = Path()
      ..moveTo(w * 0.48, h * 0.62)
      ..quadraticBezierTo(w * 0.62, h * 0.42, w * 0.82, h * 0.60)
      ..quadraticBezierTo(w * 0.64, h * 0.80, w * 0.48, h * 0.62)
      ..close();
    canvas.drawPath(fish, stroke);
    final tail = Path()
      ..moveTo(w * 0.80, h * 0.60)
      ..lineTo(w * 0.94, h * 0.48)
      ..lineTo(w * 0.94, h * 0.74)
      ..close();
    canvas.drawPath(tail, stroke);
    canvas.drawCircle(
      Offset(w * 0.58, h * 0.60),
      w * 0.03,
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _MeatFishPainter oldDelegate) =>
      oldDelegate.color != color;
}
