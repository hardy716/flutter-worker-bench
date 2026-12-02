import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'theme.dart';

/// 관제 화면을 흉내 낸 캔버스.
/// 기상 레이어(워커가 만든 래스터) 위에 매 프레임 움직이는 타겟·항적을 겹친다.
/// 레이어 갱신과 무관하게 항상 애니메이션이 돌아야 FPS 가 의미를 갖는다.
class MapCanvas extends StatelessWidget {
  const MapCanvas({super.key, required this.layer, required this.t});

  final ui.Image? layer;
  final double t;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: CustomPaint(
          painter: _MapPainter(layer, t),
          size: Size.infinite,
        ),
      );
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.layer, this.t);
  final ui.Image? layer;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF0B1320));

    if (layer != null) {
      paintImage(
        canvas: canvas,
        rect: Offset.zero & size,
        image: layer!,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.low,
      );
    }

    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 64) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (var y = 0.0; y < size.height; y += 64) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    // 매 프레임 움직이는 타겟 — 메인 스레드가 막히면 여기서 눈으로 보인다
    final track = Paint()
      ..color = T.accent.withValues(alpha: 0.55)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    final dot = Paint()..color = T.accent;

    for (var i = 0; i < 14; i++) {
      final phase = t * (0.25 + i * 0.035) + i * 0.7;
      final cx = size.width * (0.5 + 0.40 * math.cos(phase));
      final cy = size.height * (0.5 + 0.34 * math.sin(phase * 1.3));

      final path = Path();
      for (var k = 0; k < 18; k++) {
        final p = phase - k * 0.045;
        final x = size.width * (0.5 + 0.40 * math.cos(p));
        final y = size.height * (0.5 + 0.34 * math.sin(p * 1.3));
        k == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      canvas.drawPath(path, track);
      canvas.drawCircle(Offset(cx, cy), 3.2, dot);
    }

    // 스윕 — 멈추면 바로 티가 난다
    final sweep = (t * 0.6) % 1.0;
    canvas.drawLine(
      Offset(size.width * sweep, 0),
      Offset(size.width * sweep, size.height),
      Paint()
        ..color = T.good.withValues(alpha: 0.35)
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_MapPainter old) => true;
}
