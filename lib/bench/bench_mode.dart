/// 비교할 세 가지 실행 전략.
enum BenchMode {
  /// 메인 스레드에서 동기 실행 — 개선 전 상태
  mainSync('A. 메인 스레드 (동기)', 'UI 스레드에서 그대로 연산한다'),

  /// Flutter 의 compute() — 웹에서는 메인 스레드로 폴백된다
  computeFn('B. compute()', '웹에서는 await null 뒤 메인 스레드에서 동기 실행'),

  /// Squadron 워커 — 웹에서는 Web Worker, 네이티브에서는 Isolate
  worker('C. Squadron 워커', '실행 공간이 분리된다 (Web Worker / Isolate)');

  const BenchMode(this.label, this.description);
  final String label;
  final String description;
}
