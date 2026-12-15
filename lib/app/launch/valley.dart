part of 'launch_scene.dart';

const _pine = Color(0xFF10463C);
const _cream = Color(0xFFFFF2CE);
const _gold = AppColors.yellow;

Paint _fill(Color color) => Paint()..color = color;

void _shape(Canvas c, Color color, List<Offset> points) =>
    c.drawPath(Path()..addPolygon(points, true), _fill(color));

void _valley(Canvas c, Size size, double mountains, double town, double drive) {
  // Stretch only the terrain to the edges. Keep the truck, houses and sun round.
  final unit = math.min(size.width / 360, size.height / 640);
  final wide = size.width / (360 * unit);
  final height = math.min(size.height * 0.48, unit * 358);
  c.save();
  c.translate(size.width / 2, size.height - height);
  c.scale(unit);
  final depth = height / (300 * unit);
  c.save();
  c.translate(0, (1 - mountains) * 310 * depth);
  c.drawCircle(
    Offset(83 * wide, 86 * depth),
    55,
    _fill(const Color(0x1AFFE497)),
  );
  c.drawCircle(
    Offset(83 * wide, 86 * depth),
    42,
    _fill(const Color(0xFFFFD670)),
  );
  for (final (x, y, w) in [
    (-157.0, 39.0, 45.0),
    (42.0, 78.0, 54.0),
    (124.0, 57.0, 30.0),
  ]) {
    c.drawRRect(
      RRect.fromLTRBR(
        x * wide + mountains * 8,
        y * depth,
        x * wide + w + mountains * 8,
        y * depth + 3,
        const Radius.circular(2),
      ),
      _fill(const Color(0x66E3FADE)),
    );
  }
  c.scale(wide, depth);
  c.translate(-180, 0);
  _mountains(c);
  c.restore();

  c.save();
  c.translate(0, (1 - town) * 213 * depth);
  c.save();
  c.scale(wide, depth);
  c.translate(-180, 0);
  c.drawPath(
    Path()
      ..moveTo(0, 107)
      ..cubicTo(105, 92, 126, 180, 237, 142)
      ..quadraticBezierTo(311, 106, 360, 122)
      ..lineTo(360, 310)
      ..lineTo(0, 310)
      ..close(),
    _fill(const Color(0xFF339064)),
  );
  c.drawPath(
    Path()
      ..moveTo(0, 163)
      ..cubicTo(85, 196, 164, 107, 256, 133)
      ..quadraticBezierTo(335, 161, 360, 156)
      ..lineTo(360, 310)
      ..lineTo(0, 310)
      ..close(),
    _fill(const Color(0xFF77B96D)),
  );
  c.drawPath(
    Path()
      ..moveTo(0, 152)
      ..cubicTo(135, 122, 146, 214, 360, 141)
      ..lineTo(360, 310)
      ..lineTo(0, 310)
      ..close(),
    _fill(const Color(0xFF1D6A50)),
  );
  c.restore();

  for (final (x, y, s) in [
    (-123, 174, 0.9),
    (-90, 176, 0.64),
    (98, 172, 0.78),
    (132, 169, 1.08),
  ]) {
    _house(c, x * wide, y * depth, s);
  }
  for (final (x, y, h) in [
    (-164, 181, 66),
    (-148, 178, 40),
    (-68, 179, 39),
    (-57, 181, 27),
    (70, 177, 48),
    (82, 177, 35),
    (160, 174, 63),
    (175, 174, 39),
  ]) {
    _tree(c, x * wide, y * depth, h.toDouble());
  }

  c.save();
  c.scale(wide, depth);
  c.translate(-180, 0);
  c.drawPath(
    Path()
      ..moveTo(0, 176)
      ..cubicTo(105, 142, 196, 200, 360, 157)
      ..lineTo(360, 310)
      ..lineTo(0, 310)
      ..close(),
    _fill(const Color(0xFF99CC79)),
  );
  c.drawPath(
    Path()
      ..moveTo(0, 173)
      ..quadraticBezierTo(110, 215, 360, 161)
      ..lineTo(360, 310)
      ..lineTo(0, 310)
      ..close(),
    _fill(const Color(0xFF3B9465)),
  );

  // A quadratic road shared by the lane, the route trace and the axle position.
  final road = Path()
    ..moveTo(-8, 232)
    ..quadraticBezierTo(180, 188, 368, 232);
  final lane = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  c.drawPath(
    road,
    lane
      ..strokeWidth = 32
      ..color = const Color(0xFFBADB91),
  );
  c.drawPath(
    road,
    lane
      ..strokeWidth = 27
      ..color = _pine,
  );
  final metric = road.computeMetrics().first;
  for (double d = 0; d < metric.length; d += 20) {
    c.drawPath(
      metric.extractPath(d, d + 9),
      lane
        ..strokeWidth = 1.8
        ..color = const Color(0x75D7EBCD),
    );
  }
  final distance = (metric.length * 0.5 + 42) * drive - 42;
  c.drawPath(
    metric.extractPath(0, math.max(0, distance)),
    lane
      ..strokeWidth = 4.5
      ..color = _gold,
  );
  final tangent = metric.getTangentForOffset(math.max(0, distance))!;
  c.drawPath(
    Path()
      ..moveTo(0, 239)
      ..cubicTo(133, 283, 284, 213, 360, 232)
      ..lineTo(360, 310)
      ..lineTo(0, 310)
      ..close(),
    _fill(const Color(0xFF1B6B4C)),
  );
  c.drawPath(
    Path()
      ..moveTo(0, 244)
      ..cubicTo(99, 218, 177, 310, 360, 249)
      ..lineTo(360, 310)
      ..lineTo(0, 310)
      ..close(),
    _fill(_pine),
  );
  c.drawPath(
    Path()
      ..moveTo(0, 255)
      ..quadraticBezierTo(219, 321, 360, 263)
      ..lineTo(360, 310)
      ..lineTo(0, 310)
      ..close(),
    _fill(const Color(0xFF0E3A34)),
  );
  c.restore();

  final point = tangent.position + tangent.vector * math.min(0, distance);
  c.translate((point.dx - 180) * wide, point.dy * depth);
  c.rotate(math.atan2(tangent.vector.dy * depth, tangent.vector.dx * wide));
  c.scale(0.91);
  _truck(c, distance * wide / 0.91);
  c.restore();
  c.restore();
}

void _mountains(Canvas c) {
  _shape(c, const Color(0xFF9BD9AB), const [
    Offset(0, 75),
    Offset(44, 101),
    Offset(99, 28),
    Offset(127, 53),
    Offset(145, 47),
    Offset(197, 103),
    Offset(226, 81),
    Offset(244, 94),
    Offset(299, 50),
    Offset(360, 110),
    Offset(360, 301),
    Offset(0, 301),
  ]);
  _shape(c, const Color(0xFF63AF8D), const [
    Offset(99, 28),
    Offset(96, 68),
    Offset(129, 111),
    Offset(142, 99),
    Offset(200, 125),
    Offset(177, 82),
    Offset(145, 47),
    Offset(127, 53),
  ]);
  _shape(c, const Color(0xFFE5F5D8), const [
    Offset(69, 68),
    Offset(99, 28),
    Offset(127, 53),
    Offset(145, 47),
    Offset(163, 66),
    Offset(145, 57),
    Offset(128, 65),
    Offset(98, 45),
    Offset(102, 56),
    Offset(92, 51),
  ]);
  _shape(c, const Color(0xFF438F78), const [
    Offset(0, 56),
    Offset(70, 112),
    Offset(114, 88),
    Offset(153, 118),
    Offset(203, 90),
    Offset(227, 109),
    Offset(318, 59),
    Offset(360, 75),
    Offset(360, 186),
    Offset(0, 186),
  ]);
  _shape(c, const Color(0xFF24755C), const [
    Offset(0, 74),
    Offset(37, 93),
    Offset(93, 139),
    Offset(180, 154),
    Offset(270, 99),
    Offset(319, 79),
    Offset(360, 45),
    Offset(360, 301),
    Offset(0, 301),
  ]);
}

void _tree(Canvas c, double x, double y, double height) {
  c.drawRect(Rect.fromLTWH(x - 1.2, y - height, 2.4, height), _fill(_pine));
  c.drawOval(
    Rect.fromCenter(
      center: Offset(x, y - height * 0.6),
      width: height * 0.27,
      height: height * 0.95,
    ),
    _fill(_pine),
  );
  c.drawOval(
    Rect.fromCenter(
      center: Offset(x - 1.5, y - height * 0.65),
      width: height * 0.16,
      height: height * 0.74,
    ),
    _fill(const Color(0xFF287956)),
  );
}

void _house(Canvas c, double x, double y, double scale) {
  c.save();
  c.translate(x, y);
  c.scale(scale);
  c.drawRect(const Rect.fromLTWH(-20, -29, 40, 29), _fill(_cream));
  c.drawRect(
    const Rect.fromLTWH(6, -29, 14, 29),
    _fill(const Color(0xFFE9AD61)),
  );
  _shape(c, const Color(0xFFC75733), const [
    Offset(-24, -27),
    Offset(-8, -41),
    Offset(11, -41),
    Offset(24, -27),
  ]);
  _shape(c, const Color(0xFFF68E43), const [
    Offset(-24, -27),
    Offset(-8, -41),
    Offset(9, -27),
  ]);
  for (final dx in [-16.0, -5.0, 10.0]) {
    c.drawRRect(
      RRect.fromLTRBR(dx, -21, dx + 6, -14, const Radius.circular(1.3)),
      _fill(_pine),
    );
  }
  c.drawRect(
    const Rect.fromLTWH(-12, -10, 7, 10),
    _fill(const Color(0xFFAE592D)),
  );
  c.restore();
}

void _truck(Canvas c, double distance) {
  c.drawOval(
    const Rect.fromLTWH(-50, -4, 100, 9),
    _fill(const Color(0x660A3228)),
  );
  c.save();
  c.translate(0, math.sin(distance / 6) * 0.5);
  void panel(
    double x,
    double y,
    double w,
    double h,
    Color color, [
    double r = 2,
  ]) => c.drawRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
    _fill(color),
  );
  panel(-46, -20, 92, 13, _pine, 4);
  _shape(c, _gold, const [
    Offset(-51, -17),
    Offset(-42, -49),
    Offset(-28, -49),
    Offset(-34, -13),
  ]);
  panel(-40, -51, 54, 36, _cream, 5);
  panel(-40, -46, 54, 28, AppColors.brandGreen, 3);
  panel(-40, -50, 54, 4, _gold);
  panel(16, -45, 9, 5, _gold);
  _shape(c, _cream, const [
    Offset(15, -40),
    Offset(35, -40),
    Offset(47, -24),
    Offset(47, -11),
    Offset(15, -11),
  ]);
  _shape(c, _pine, const [
    Offset(21, -36),
    Offset(33, -36),
    Offset(42, -24),
    Offset(21, -24),
  ]);
  panel(16, -16, 33, 5, _gold);
  panel(41, -22, 6, 4, Colors.white);
  panel(20, -22, 5, 2, _pine);
  // Leaf on the collection box.
  c.drawPath(
    Path()
      ..moveTo(-22, -26)
      ..quadraticBezierTo(-28, -40, -4, -41)
      ..quadraticBezierTo(-4, -24, -19, -25)
      ..lineTo(-10, -36)
      ..close(),
    _fill(_cream),
  );
  c.restore();
  for (final x in [-29.0, 31.0]) {
    c.save();
    c.translate(x, -9);
    c.drawCircle(Offset.zero, 10.5, _fill(const Color(0xFF0A352E)));
    c.drawCircle(Offset.zero, 5.5, _fill(_cream));
    c.rotate(distance / 10.5);
    c.drawCircle(Offset.zero, 2.7, _fill(_pine));
    c.drawCircle(const Offset(0, -4), 0.9, _fill(_pine));
    c.restore();
  }
}
