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

  /// 60Hz 가정값. 실제 예산은 [budgetMs] 가 감지한 주사율로 계산한다.
  static const double fallbackBudgetMs = 1000 / 60;

  /// 흔한 주사율 — 측정값을 여기로 스냅해 잡음을 없앤다.
  static const _knownHz = <double>[60, 75, 90, 100, 120, 144, 165, 240];

  double? _calibratedHz;

  /// 유휴 상태에서 **실측한** 프레임 주기(Hz). 하드웨어 주사율을 조회한 값이 아니다.
  /// ProMotion 처럼 적응형 패널은 120Hz 라도 100Hz 로 돌 수 있어, 여기서 나오는 값은
  /// "이 환경이 실제로 낼 수 있는 상한"으로 읽어야 한다. 예산 판정에는 그쪽이 맞다.
  ///
  /// 부하가 걸린 중에는 재지 않는다 — 메인 스레드가 막히면 긴 간격 뒤에 따라잡는
  /// 짧은 간격이 몰려 실제보다 높은 주사율로 읽힌다(60Hz 화면이 75Hz 로 나왔다).
  /// 그래서 **시작 직후 유휴 상태에서 한 번만** 재고 고정한다.
  double get refreshHz => _calibratedHz ?? 60;

  bool get isCalibrated => _calibratedHz != null;

  /// 유휴 상태에서 프레임 간격을 모아 주사율을 정한다.
  /// 호출 시점에 애니메이션이 돌고 있어야 하고, 연산 부하는 없어야 한다.
  Future<void> calibrate({
    Duration window = const Duration(milliseconds: 1500),
  }) async {
    intervalMs.clear();
    _lastVsyncUs = null;
    await Future<void>.delayed(window);
    if (intervalMs.length < 20) return; // 표본 부족 — 60 유지
    final hz = 1000 / intervalMs.percentile(0.5);
    if (hz < 30 || hz > 300) return;   // 탭이 백그라운드였던 경우 등
    var best = _knownHz.first;
    for (final k in _knownHz) {
      if ((k - hz).abs() < (best - hz).abs()) best = k;
    }
    _calibratedHz = best;
    resetSession();
  }

  /// 이 디스플레이의 프레임 예산
  double get budgetMs => 1000 / refreshHz;

  /// 이 간격을 넘으면 "늦은 프레임" 으로 본다 (예산의 1.5배)
  double get lateMs => budgetMs * 1.5;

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
          if (gapMs > lateMs) sessionDropped += 1;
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
