import 'dart:math' as math;

/// 고정 길이 롤링 윈도우. 표본을 모아 평균·백분위를 낸다.
class RollingWindow {
  RollingWindow(this.capacity);

  final int capacity;
  final _values = <double>[];
  final _stamps = <int>[]; // epoch micros

  void add(double value, int stampMicros) {
    _values.add(value);
    _stamps.add(stampMicros);
    if (_values.length > capacity) {
      _values.removeAt(0);
      _stamps.removeAt(0);
    }
  }

  void clear() {
    _values.clear();
    _stamps.clear();
  }

  int get length => _values.length;
  bool get isEmpty => _values.isEmpty;
  List<double> get values => List.unmodifiable(_values);

  double get mean =>
      _values.isEmpty ? 0 : _values.reduce((a, b) => a + b) / _values.length;

  /// 선형 보간 백분위. p 는 0~1.
  double percentile(double p) {
    if (_values.isEmpty) return 0;
    final sorted = [..._values]..sort();
    if (sorted.length == 1) return sorted.first;
    final pos = (sorted.length - 1) * p;
    final lo = pos.floor(), hi = pos.ceil();
    if (lo == hi) return sorted[lo];
    return sorted[lo] + (sorted[hi] - sorted[lo]) * (pos - lo);
  }

  int countAbove(double threshold) =>
      _values.where((v) => v > threshold).length;

  /// 윈도우가 실제로 덮는 시간(초). 표본 수 / 이 값 = 초당 표본 수.
  double get spanSeconds {
    if (_stamps.length < 2) return 0;
    return (_stamps.last - _stamps.first) / 1e6;
  }

  double get max => _values.isEmpty ? 0 : _values.reduce(math.max);
}
