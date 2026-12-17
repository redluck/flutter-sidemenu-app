import 'package:flutter/material.dart';

class CountryFlagIcon extends StatelessWidget {
  const CountryFlagIcon.unitedKingdom({super.key}) : _isUnitedKingdom = true;

  const CountryFlagIcon.poland({super.key}) : _isUnitedKingdom = false;

  final bool _isUnitedKingdom;

  @override
  Widget build(BuildContext context) {
    final flagHeight = _isUnitedKingdom ? 16.0 : 20.0;

    return ExcludeSemantics(
      child: SizedBox(
        width: 36,
        height: 24,
        child: Center(
          child: Container(
            width: 32,
            height: flagHeight,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1F000000),
                  blurRadius: 2,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0x52000000)),
                borderRadius: BorderRadius.circular(4),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: _isUnitedKingdom
                    ? const CustomPaint(painter: _UnionJackPainter())
                    : const CustomPaint(painter: _PolishFlagPainter()),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UnionJackPainter extends CustomPainter {
  const _UnionJackPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 60, size.height / 30);

    final blue = Paint()..color = const Color(0xFF012169);
    final white = Paint()..color = Colors.white;
    final red = Paint()..color = const Color(0xFFC8102E);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 60, 30), blue);

    _drawBand(canvas, white, const [
      Offset(0, 0),
      Offset(6, 0),
      Offset(60, 27),
      Offset(60, 30),
      Offset(54, 30),
      Offset(0, 3),
    ]);
    _drawBand(canvas, white, const [
      Offset(60, 0),
      Offset(60, 3),
      Offset(6, 30),
      Offset(0, 30),
      Offset(0, 27),
      Offset(54, 0),
    ]);
    _drawBand(canvas, red, const [
      Offset(0, 0),
      Offset(2.5, 0),
      Offset(60, 28.75),
      Offset(60, 30),
      Offset(57.5, 30),
      Offset(0, 1.25),
    ]);
    _drawBand(canvas, red, const [
      Offset(60, 0),
      Offset(60, 1.25),
      Offset(2.5, 30),
      Offset(0, 30),
      Offset(0, 28.75),
      Offset(57.5, 0),
    ]);

    canvas.drawRect(const Rect.fromLTWH(25, 0, 10, 30), white);
    canvas.drawRect(const Rect.fromLTWH(0, 10, 60, 10), white);
    canvas.drawRect(const Rect.fromLTWH(27, 0, 6, 30), red);
    canvas.drawRect(const Rect.fromLTWH(0, 12, 60, 6), red);
    canvas.restore();
  }

  void _drawBand(Canvas canvas, Paint paint, List<Offset> points) {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(path..close(), paint);
  }

  @override
  bool shouldRepaint(covariant _UnionJackPainter oldDelegate) => false;
}

class _PolishFlagPainter extends CustomPainter {
  const _PolishFlagPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height / 2),
      Paint()..color = Colors.white,
    );
    canvas.drawRect(
      Rect.fromLTWH(0, size.height / 2, size.width, size.height / 2),
      Paint()..color = const Color(0xFFDC143C),
    );
  }

  @override
  bool shouldRepaint(covariant _PolishFlagPainter oldDelegate) => false;
}
