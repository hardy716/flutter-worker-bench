import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_worker_bench/core/gis_workload.dart';

void main() {
  group('GisWorkload', () {
    test('격자는 요청한 크기의 u·v 쌍을 만든다', () {
      final g = GisWorkload.makeGrid(8, 6);
      expect(g.length, 8 * 6 * 2);
      expect(g, isA<Float32List>());
    });

    test('격자는 부드럽다 — 이웃 간 변화가 작다', () {
      // 격자점마다 독립 난수면 보간해도 노이즈로 보인다. 이웃 차이로 그걸 막는다.
      const n = 64;
      final g = GisWorkload.makeGrid(n, n);
      var worst = 0.0;
      for (var y = 0; y < n; y++) {
        for (var x = 0; x < n - 1; x++) {
          final a = g[(y * n + x) * 2], b = g[(y * n + x + 1) * 2];
          final d = (a - b).abs();
          if (d > worst) worst = d;
        }
      }
      expect(worst, lessThan(6.0), reason: '이웃 격자점 간 변화가 너무 큼 (노이즈)');
    });

    test('래스터는 RGBA 4바이트 × 픽셀 수', () {
      final g = GisWorkload.makeGrid(16, 16);
      final out = GisWorkload.renderLayer(g, 16, 16, 32, 24, 0);
      expect(out.length, 32 * 24 * 4);
      expect(out.every((b) => b >= 0 && b <= 255), isTrue);
    });

    test('알파는 항상 채워진다 — 투명 픽셀이 생기면 레이어가 사라진다', () {
      final g = GisWorkload.makeGrid(16, 16);
      final out = GisWorkload.renderLayer(g, 16, 16, 20, 20, 0.5);
      for (var i = 3; i < out.length; i += 4) {
        expect(out[i], greaterThan(0));
      }
    });

    test('phase 가 바뀌면 결과도 바뀐다 — 애니메이션이 멈추지 않는다', () {
      final g = GisWorkload.makeGrid(16, 16);
      final a = GisWorkload.renderLayer(g, 16, 16, 20, 20, 0.0);
      final b = GisWorkload.renderLayer(g, 16, 16, 20, 20, 1.0);
      expect(a, isNot(equals(b)));
    });

    test('같은 입력은 같은 결과 — 모드 간 비교가 성립하려면 결정적이어야 한다', () {
      final g = GisWorkload.makeGrid(16, 16);
      expect(
        GisWorkload.renderLayer(g, 16, 16, 20, 20, 0.3),
        equals(GisWorkload.renderLayer(g, 16, 16, 20, 20, 0.3)),
      );
    });
  });
}
