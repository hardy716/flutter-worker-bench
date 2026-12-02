import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_worker_bench/metrics/rolling_stats.dart';

void main() {
  group('RollingWindow', () {
    test('용량을 넘으면 오래된 표본부터 버린다', () {
      final w = RollingWindow(3);
      for (var i = 1; i <= 5; i++) {
        w.add(i.toDouble(), i * 1000000);
      }
      expect(w.length, 3);
      expect(w.values, [3.0, 4.0, 5.0]);
    });

    test('백분위는 선형 보간으로 낸다', () {
      final w = RollingWindow(100);
      for (var i = 1; i <= 100; i++) {
        w.add(i.toDouble(), i);
      }
      expect(w.percentile(0.0), 1.0);
      expect(w.percentile(1.0), 100.0);
      // (100-1)*0.95 = 94.05 → sorted[94] + 0.05*(sorted[95]-sorted[94]) = 95.05
      expect(w.percentile(0.95), closeTo(95.05, 0.01));
      expect(w.percentile(0.5), closeTo(50.5, 0.01));
    });

    test('표본이 하나면 백분위는 그 값이다', () {
      final w = RollingWindow(10)..add(42, 0);
      expect(w.percentile(0.95), 42.0);
    });

    test('비어 있으면 0을 돌려주고 터지지 않는다', () {
      final w = RollingWindow(10);
      expect(w.percentile(0.95), 0);
      expect(w.mean, 0);
      expect(w.max, 0);
      expect(w.spanSeconds, 0);
    });

    test('임계 초과 개수를 센다', () {
      final w = RollingWindow(10);
      for (final v in [10.0, 20.0, 30.0, 16.0]) {
        w.add(v, 0);
      }
      expect(w.countAbove(16.67), 2);
    });

    test('spanSeconds 는 표본이 덮는 실제 시간이다', () {
      final w = RollingWindow(10)
        ..add(1, 1000000)
        ..add(2, 3000000);
      expect(w.spanSeconds, closeTo(2.0, 1e-9));
    });
  });
}
