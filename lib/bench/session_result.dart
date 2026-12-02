import 'bench_mode.dart';

/// 한 번의 측정 세션 결과. 지표 표의 6개 항목에 대응한다.
class SessionResult {
  const SessionResult({
    required this.mode,
    required this.durationSeconds,
    required this.avgFps,
    required this.p95FrameMs,
    required this.droppedFrames,
    required this.totalFrames,
    required this.longTaskCount,
    required this.longTaskTotalMs,
    required this.longTaskWorstMs,
    required this.workerExecMs,
    required this.endToEndMs,
    required this.updates,
    required this.longTaskSupported,
    required this.rasterW,
    required this.rasterH,
    required this.intervalMs,
    required this.refreshHz,
  });

  final BenchMode mode;
  final int durationSeconds;

  final double avgFps;          // 평균 FPS — 높음
  final double p95FrameMs;      // P95 Frame Time — 매우 높음
  final int droppedFrames;      // Dropped Frames — 매우 높음
  final int totalFrames;
  final int longTaskCount;      // Main Thread Long Tasks — 매우 높음
  final double longTaskTotalMs;
  final double longTaskWorstMs;
  /// Worker Execution Time — 보통. 워커 모드가 아니면 null (측정 대상 없음)
  final double? workerExecMs;
  final double endToEndMs;      // End-to-End Latency — 높음
  final int updates;
  final bool longTaskSupported;
  final int rasterW;
  final int rasterH;
  final int intervalMs;
  final double refreshHz;

  /// 설정한 주기대로라면 나왔어야 할 갱신 횟수
  int get expectedUpdates =>
      intervalMs == 0 ? 0 : (durationSeconds * 1000) ~/ intervalMs;

  /// 갱신이 설정보다 크게 모자라면 비교가 성립하지 않는다.
  /// (탭이 백그라운드로 가 타이머가 조절됐거나, 연산이 주기를 못 따라간 경우)
  bool get updateStarved =>
      expectedUpdates > 0 && updates < expectedUpdates * 0.7;

  double get droppedRatio => totalFrames == 0 ? 0 : droppedFrames / totalFrames;
}
