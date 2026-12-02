import 'package:flutter/material.dart';

import 'theme.dart';

/// 최근 프레임 시간 추이. 예산선(16.67ms)을 넘는 막대는 붉게 칠한다.
class FrameChart extends StatelessWidget {
  const FrameChart({super.key, required this.samples, required this.lateMs});
  final List<double> samples;

  /// 이 값을 넘으면 늦은 프레임 — 감지한 주사율에서 계산된다
  final double lateMs;

  @override
  Widget build(BuildContext context) => Container(
        height: 86,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
        decoration: BoxDecoration(
          color: T.panel,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: T.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                '최근 프레임 간격 — 붉은 막대 = ${lateMs.toStringAsFixed(1)}ms 초과(늦은 프레임)',
                style: const TextStyle(color: T.dim, fontSize: 10.5)),
            const SizedBox(height: 6),
            Expanded(
              child: CustomPaint(
                painter: _ChartPainter(samples, lateMs),
                size: Size.infinite,
              ),
            ),
          ],
        ),
      );
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.samples, this.lateMs);
  final List<double> samples;
  final double lateMs;

  @override
  void paint(Canvas canvas, Size size) {
    // 눈금은 예산의 4배까지, 실제 최대값이 더 크면 그에 맞춘다
    var scale = lateMs * 2;
    for (final s in samples) {
      if (s > scale) scale = s;
    }

    final budgetY = size.height * (1 - lateMs / scale);
    canvas.drawLine(
      Offset(0, budgetY),
      Offset(size.width, budgetY),
      Paint()
        ..color = T.warn.withValues(alpha: 0.55)
        ..strokeWidth = 1,
    );

    if (samples.isEmpty) return;
    final n = samples.length;
    final bw = size.width / n;
    for (var i = 0; i < n; i++) {
      final v = samples[i];
      final h = (v / scale).clamp(0.0, 1.0) * size.height;
      canvas.drawRect(
        Rect.fromLTWH(i * bw, size.height - h, bw * 0.85, h),
        Paint()..color = v > lateMs ? T.bad : T.accent.withValues(alpha: 0.75),
      );
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) => true;
}
