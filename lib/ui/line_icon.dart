import 'package:flutter/material.dart';

import 'app_tokens.dart';

/// 线性图标集合（对应 design/standards.html 图标库：24×24 / stroke 1.8 / 圆角端点）。
enum LineIcon {
  image,
  crop,
  resize,
  swap,
  compress,
  annotate,
  batch,
  info,
  upload,
  download,
  undo,
  redo,
  check,
  close,
  plus,
  brush,
  text,
  mosaic,
  blur,
  sliders,
  folder,
  lock,
  shield,
  chevronRight,
  reset,
}

/// 线性 SVG 图标：以 24×24 视口按 [AppTokens] 描边风格绘制。
///
/// 设计稿图标全部为内联 SVG（禁用 emoji），这里用 CustomPainter 按同一份
/// 路径数据还原，不引入第三方图标库。
class LineDraw extends StatelessWidget {
  const LineDraw(this.icon, {super.key, this.size = 22, this.color});

  final LineIcon icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _LineIconPainter(icon, color ?? AppTokens.ink1),
    );
  }
}

class _LineIconPainter extends CustomPainter {
  const _LineIconPainter(this.icon, this.color);

  final LineIcon icon;
  final Color color;

  static const _view = 24.0;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / _view;
    // 设计稿描边统一 1.8（首页大图标 1.9，误差可忽略），随视口缩放。
    final stroke = 1.8 * scale;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.scale(scale);
    _draw(icon, canvas, paint, stroke);
  }

  void _dot(Canvas canvas, Paint paint, Offset center, double stroke) {
    // SVG 「h.01」式圆点：round cap 端点，半径为半描边。
    canvas.drawCircle(center, stroke / 2, paint..style = PaintingStyle.fill);
    paint.style = PaintingStyle.stroke;
  }

  void _draw(LineIcon icon, Canvas canvas, Paint paint, double stroke) {
    final path = Path();
    switch (icon) {
      case LineIcon.image:
        path.addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(3, 4, 18, 16),
            const Radius.circular(3),
          ),
        );
        canvas.drawPath(path, paint);
        canvas.drawCircle(const Offset(9, 10), 2, paint);
        canvas.drawPath(
          Path()
            ..moveTo(4, 18)
            ..lineTo(9, 13)
            ..lineTo(13, 17)
            ..lineTo(16, 14)
            ..lineTo(20, 18),
          paint,
        );
      case LineIcon.crop:
        canvas.drawPath(
          Path()
            ..moveTo(6, 2)
            ..lineTo(6, 18)
            ..lineTo(22, 18),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(2, 6)
            ..lineTo(18, 6)
            ..lineTo(18, 22),
          paint,
        );
      case LineIcon.resize:
        path
          ..moveTo(3, 9)
          ..lineTo(3, 3)
          ..lineTo(9, 3);
        canvas.drawPath(path, paint);
        canvas.drawPath(
          Path()
            ..moveTo(21, 15)
            ..lineTo(21, 21)
            ..lineTo(15, 21),
          paint,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(8, 8, 8, 8),
            const Radius.circular(1),
          ),
          paint,
        );
      case LineIcon.swap:
        canvas.drawPath(
          Path()
            ..moveTo(4, 8)
            ..lineTo(18, 8)
            ..lineTo(15, 5),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(20, 16)
            ..lineTo(6, 16)
            ..lineTo(9, 19),
          paint,
        );
      case LineIcon.compress:
        for (final (x, y1, y2) in const [
          (4.0, 10.0, 14.0),
          (8.0, 7.0, 17.0),
          (12.0, 4.0, 20.0),
          (16.0, 7.0, 17.0),
          (20.0, 10.0, 14.0),
        ]) {
          canvas.drawPath(
            Path()
              ..moveTo(x, y1)
              ..lineTo(x, y2),
            paint,
          );
        }
      case LineIcon.annotate:
        canvas.drawPath(
          Path()
            ..moveTo(12, 20)
            ..lineTo(21, 20),
          paint,
        );
        final body = Path()
          ..moveTo(16.5, 3.5)
          // a2.1 2.1 0 0 1 3 3：笔头圆弧
          ..arcToPoint(
            const Offset(19.5, 6.5),
            radius: const Radius.circular(2.1),
            clockwise: true,
          )
          ..lineTo(7, 19)
          ..lineTo(3, 20)
          ..lineTo(4, 16)
          ..close();
        canvas.drawPath(body, paint);
      case LineIcon.brush:
        // M4 20c3 0 5-1 5-4 0-2-2-3-4-2：笔锋弧线
        path
          ..moveTo(4, 20)
          ..cubicTo(7, 20, 9, 19, 9, 16)
          ..cubicTo(9, 14, 7, 13, 5, 14);
        canvas.drawPath(path, paint);
        final body = Path()
          ..moveTo(9, 16)
          ..lineTo(20, 5)
          ..arcToPoint(
            const Offset(17, 2),
            radius: const Radius.circular(2),
            clockwise: true,
          )
          ..lineTo(6, 13);
        canvas.drawPath(body, paint);
      case LineIcon.batch:
      case LineIcon.mosaic:
        for (final offset in const [
          Offset(3, 3),
          Offset(14, 3),
          Offset(3, 14),
          Offset(14, 14),
        ]) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(offset.dx, offset.dy, 7, 7),
              const Radius.circular(1),
            ),
            paint,
          );
        }
      case LineIcon.info:
        canvas.drawCircle(const Offset(12, 12), 9, paint);
        canvas.drawPath(
          Path()
            ..moveTo(12, 11)
            ..lineTo(12, 16),
          paint,
        );
        _dot(canvas, paint, const Offset(12, 8), stroke);
      case LineIcon.upload:
        canvas.drawPath(
          Path()
            ..moveTo(12, 16)
            ..lineTo(12, 4),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(7, 9)
            ..lineTo(12, 4)
            ..lineTo(17, 9),
          paint,
        );
        path
          ..moveTo(4, 16)
          ..lineTo(4, 19)
          ..arcToPoint(
            const Offset(6, 21),
            radius: const Radius.circular(2),
            clockwise: false,
          )
          ..lineTo(18, 21)
          ..arcToPoint(
            const Offset(20, 19),
            radius: const Radius.circular(2),
            clockwise: false,
          )
          ..lineTo(20, 16);
        canvas.drawPath(path, paint);
      case LineIcon.download:
        canvas.drawPath(
          Path()
            ..moveTo(12, 4)
            ..lineTo(12, 16),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(7, 11)
            ..lineTo(12, 16)
            ..lineTo(17, 11),
          paint,
        );
        path
          ..moveTo(4, 17)
          ..lineTo(4, 19)
          ..arcToPoint(
            const Offset(6, 21),
            radius: const Radius.circular(2),
            clockwise: false,
          )
          ..lineTo(18, 21)
          ..arcToPoint(
            const Offset(20, 19),
            radius: const Radius.circular(2),
            clockwise: false,
          )
          ..lineTo(20, 17);
        canvas.drawPath(path, paint);
      case LineIcon.undo:
        canvas.drawPath(
          Path()
            ..moveTo(9, 14)
            ..lineTo(4, 9)
            ..lineTo(9, 4),
          paint,
        );
        path
          ..moveTo(4, 9)
          ..lineTo(15, 9)
          ..arcToPoint(
            const Offset(15, 19),
            radius: const Radius.circular(5),
            clockwise: true,
          )
          ..lineTo(12, 19);
        canvas.drawPath(path, paint);
      case LineIcon.redo:
        canvas.drawPath(
          Path()
            ..moveTo(15, 14)
            ..lineTo(20, 9)
            ..lineTo(15, 4),
          paint,
        );
        path
          ..moveTo(20, 9)
          ..lineTo(9, 9)
          ..arcToPoint(
            const Offset(9, 19),
            radius: const Radius.circular(5),
            clockwise: false,
          )
          ..lineTo(12, 19);
        canvas.drawPath(path, paint);
      case LineIcon.check:
        canvas.drawPath(
          Path()
            ..moveTo(4, 12)
            ..lineTo(9, 17)
            ..lineTo(20, 6),
          paint,
        );
      case LineIcon.close:
        canvas.drawPath(
          Path()
            ..moveTo(6, 6)
            ..lineTo(18, 18),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(18, 6)
            ..lineTo(6, 18),
          paint,
        );
      case LineIcon.plus:
        canvas.drawPath(
          Path()
            ..moveTo(12, 5)
            ..lineTo(12, 19),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(5, 12)
            ..lineTo(19, 12),
          paint,
        );
      case LineIcon.text:
        canvas.drawPath(
          Path()
            ..moveTo(4, 6)
            ..lineTo(4, 4)
            ..lineTo(20, 4)
            ..lineTo(20, 6),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(12, 4)
            ..lineTo(12, 20),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(8, 20)
            ..lineTo(16, 20),
          paint,
        );
      case LineIcon.blur:
        for (final (y, x1, x2) in const [
          (6.0, 6.0, 18.0),
          (12.0, 4.0, 20.0),
          (18.0, 6.0, 18.0),
        ]) {
          canvas.drawPath(
            Path()
              ..moveTo(x1, y)
              ..lineTo(x2, y),
            paint,
          );
        }
      case LineIcon.sliders:
        canvas.drawPath(
          Path()
            ..moveTo(4, 7)
            ..lineTo(14, 7),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(18, 7)
            ..lineTo(20, 7),
          paint,
        );
        canvas.drawCircle(const Offset(16, 7), 2, paint);
        canvas.drawPath(
          Path()
            ..moveTo(4, 17)
            ..lineTo(8, 17),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(12, 17)
            ..lineTo(20, 17),
          paint,
        );
        canvas.drawCircle(const Offset(10, 17), 2, paint);
      case LineIcon.folder:
        path
          ..moveTo(3, 7)
          ..arcToPoint(
            const Offset(5, 5),
            radius: const Radius.circular(2),
            clockwise: false,
          )
          ..lineTo(9, 5)
          ..lineTo(11, 7)
          ..lineTo(19, 7)
          ..arcToPoint(
            const Offset(21, 9),
            radius: const Radius.circular(2),
            clockwise: false,
          )
          ..lineTo(21, 18)
          ..arcToPoint(
            const Offset(19, 20),
            radius: const Radius.circular(2),
            clockwise: false,
          )
          ..lineTo(5, 20)
          ..arcToPoint(
            const Offset(3, 18),
            radius: const Radius.circular(2),
            clockwise: false,
          )
          ..close();
        canvas.drawPath(path, paint);
      case LineIcon.lock:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(4, 10, 16, 11),
            const Radius.circular(2),
          ),
          paint,
        );
        path
          ..moveTo(8, 10)
          ..lineTo(8, 7)
          ..arcToPoint(
            const Offset(16, 7),
            radius: const Radius.circular(4),
            clockwise: false,
          )
          ..lineTo(16, 10);
        canvas.drawPath(path, paint);
      case LineIcon.shield:
        path
          ..moveTo(12, 3)
          ..lineTo(20, 6)
          ..lineTo(20, 12)
          ..cubicTo(20, 17, 16.5, 20, 12, 21)
          ..cubicTo(7.5, 20, 4, 17, 4, 12)
          ..lineTo(4, 6)
          ..close();
        canvas.drawPath(path, paint);
        canvas.drawPath(
          Path()
            ..moveTo(9, 12)
            ..lineTo(11, 14)
            ..lineTo(15, 10),
          paint,
        );
      case LineIcon.chevronRight:
        canvas.drawPath(
          Path()
            ..moveTo(9, 6)
            ..lineTo(15, 12)
            ..lineTo(9, 18),
          paint,
        );
      case LineIcon.reset:
        // rotate-ccw（设计稿重置按钮）：近整圆缺口朝左上 + 箭头角标
        canvas.drawArc(
          const Rect.fromLTRB(3, 3, 21, 21),
          3.98,
          5.45,
          false,
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(3, 4)
            ..lineTo(3, 9)
            ..lineTo(8, 9),
          paint,
        );
    }
  }

  @override
  bool shouldRepaint(_LineIconPainter old) =>
      old.icon != icon || old.color != color;
}
