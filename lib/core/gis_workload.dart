import 'dart:math' as math;
import 'dart:typed_data';

/// 관제 화면의 기상 레이어 갱신을 재구성한 연산.
/// 성긴 바람벡터 격자를 화면 해상도로 쌍선형 보간해 RGBA 래스터를 만든다.
/// 메인 스레드와 워커가 **같은 코드**를 쓴다 — 이것이 Squadron 을 택한 이유다.
class GisWorkload {
  static Uint8List renderLayer(
    Float32List grid,
    int gw,
    int gh,
    int ow,
    int oh,
    double phase,
  ) {
    final out = Uint8List(ow * oh * 4);
    final sx = (gw - 1) / (ow - 1), sy = (gh - 1) / (oh - 1);
    for (var y = 0; y < oh; y++) {
      final gy = y * sy;
      final y0 = gy.floor(), y1 = math.min(y0 + 1, gh - 1);
      final fy = gy - y0;
      for (var x = 0; x < ow; x++) {
        final gx = x * sx;
        final x0 = gx.floor(), x1 = math.min(x0 + 1, gw - 1);
        final fx = gx - x0;

        final i00 = (y0 * gw + x0) * 2, i10 = (y0 * gw + x1) * 2;
        final i01 = (y1 * gw + x0) * 2, i11 = (y1 * gw + x1) * 2;

        final u = (grid[i00] * (1 - fx) + grid[i10] * fx) * (1 - fy) +
            (grid[i01] * (1 - fx) + grid[i11] * fx) * fy;
        final v = (grid[i00 + 1] * (1 - fx) + grid[i10 + 1] * fx) * (1 - fy) +
            (grid[i01 + 1] * (1 - fx) + grid[i11 + 1] * fx) * fy;

        final mag = math.sqrt(u * u + v * v);
        final dir = math.atan2(v, u) + phase;
        final t = (mag / 40.0).clamp(0.0, 1.0);
        final o = (y * ow + x) * 4;
        out[o] = (40 + 180 * t).toInt();
        out[o + 1] = (90 + 120 * (1 - t)).toInt();
        out[o + 2] = (150 + 90 * math.sin(dir)).toInt();
        out[o + 3] = 210;
      }
    }
    return out;
  }

  /// 기상 격자를 흉내 낸 **부드러운** 벡터장.
  /// 격자점마다 독립 난수를 쓰면 보간해도 노이즈로 보여 실제 기상장과 다르다.
  /// 저주파 사인 합 + 약한 난수로 자연스러운 흐름을 만든다.
  static Float32List makeGrid(int gw, int gh, [int seed = 7]) {
    final r = math.Random(seed);
    final g = Float32List(gw * gh * 2);
    final a = r.nextDouble() * 6.28, b = r.nextDouble() * 6.28;
    for (var y = 0; y < gh; y++) {
      final fy = y / gh;
      for (var x = 0; x < gw; x++) {
        final fx = x / gw;
        final u = 17 * math.sin(fx * 5.5 + a) +
            11 * math.cos(fy * 3.7 - 1.1) +
            6 * math.sin((fx + fy) * 8.5 + b);
        final v = 15 * math.cos(fx * 4.3 - 0.3) +
            12 * math.sin(fy * 6.1 + b) +
            5 * math.cos((fx - fy) * 10.0 + a);
        final i = (y * gw + x) * 2;
        g[i] = u + (r.nextDouble() - 0.5) * 2.0;
        g[i + 1] = v + (r.nextDouble() - 0.5) * 2.0;
      }
    }
    return g;
  }
}
