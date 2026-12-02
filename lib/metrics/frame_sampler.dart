import 'dart:ui' show FramePhase;

import 'package:flutter/scheduler.dart';

import 'rolling_stats.dart';

/// 엔진이 보고하는 프레임 타이밍을 모은다.
///
/// **중요** — `FrameTiming.totalSpan` 은 "그 프레임을 만드는 데 든 비용"이라,
/// 메인 스레드가 막혀 **프레임이 아예 생성되지 않은 구간**은 잡지 못한다.
/// 끊김을 보려면 연속한 프레임의 vsync 시각 간격을 봐야 한다. 그래서 이 샘플러는
/// 간격(interval)을 1차 지표로 쓰고, 제작 비용(totalSpan)은 보조로 함께 둔다.
class FrameSampler {
  FrameSampler({this.windowFrames = 240});

  final int windowFrames;

  /// 연속한 프레임의 vsync 간격 — 화면에 실제로 보이는 지연
  late final RollingWindow intervalMs = RollingWindow(windowFrames);

  /// build + raster 비용 — 프레임 하나를 만드는 데 든 시간
  late final RollingWindow buildMs = RollingWindow(windowFrames);

  bool _attached = false;
  int? _lastVsyncUs;

  int sessionFrames = 0;
  int sessionDropped = 0;
  double sessionWorstMs = 0;
  int _sessionSpanUs = 0;

  static const double budgetMs = 1000 / 60;

  void attach() {
    if (_attached) return;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    _attached = true;
  }

  void detach() {
    if (!_attached) return;
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    _attached = false;
  }

  void resetSession() {
    sessionFrames = 0;
    sessionDropped = 0;
    sessionWorstMs = 0;
    _sessionSpanUs = 0;
    _lastVsyncUs = null;
    intervalMs.clear();
    buildMs.clear();
  }

  void _onTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      final vsyncUs = t.timestampInMicroseconds(FramePhase.vsyncStart);
      final stamp = DateTime.now().microsecondsSinceEpoch;

      buildMs.add(t.totalSpan.inMicroseconds / 1000.0, stamp);
      sessionFrames += 1;

      final last = _lastVsyncUs;
      if (last != null) {
        final gapUs = vsyncUs - last;
        if (gapUs > 0) {
          final gapMs = gapUs / 1000.0;
          intervalMs.add(gapMs, stamp);
          _sessionSpanUs += gapUs;
          if (gapMs > sessionWorstMs) sessionWorstMs = gapMs;
          // 간격이 예산의 1.5배(25ms)를 넘은 프레임 = 눈에 띄게 늦게 나온 프레임.
          // vsync 타임스탬프가 흔들릴 수 있어 "건너뛴 슬롯 수"를 추정하기보다
          // **늦은 프레임의 개수**를 센다. 정의가 단순하고 과장되지 않는다.
          if (gapMs > budgetMs * 1.5) sessionDropped += 1;
        }
      }
      _lastVsyncUs = vsyncUs;
    }
  }

  /// 실제 vsync 간격 기준 FPS — 건너뛴 프레임이 그대로 반영된다.
  double get fps {
    if (_sessionSpanUs <= 0) return 0;
    return sessionFrames / (_sessionSpanUs / 1e6);
  }

  /// 최근 윈도우 기준 FPS (실시간 표시용)
  double get liveFps {
    final mean = intervalMs.mean;
    return mean <= 0 ? 0 : 1000.0 / mean;
  }

  double get p95Ms => intervalMs.percentile(0.95);
  double get p50Ms => intervalMs.percentile(0.50);
  double get buildP95Ms => buildMs.percentile(0.95);

  /// 늦은 프레임 비율 — 전체 보고된 프레임 중 25ms 를 넘긴 비율
  double get droppedRatio =>
      sessionFrames == 0 ? 0 : sessionDropped / sessionFrames;
}
