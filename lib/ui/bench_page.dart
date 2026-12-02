import 'package:flutter/material.dart';

import '../bench/bench_controller.dart';
import '../bench/bench_mode.dart';
import 'comparison_table.dart';
import 'frame_chart.dart';
import 'map_canvas.dart';
import 'metric_card.dart';
import 'theme.dart';

class BenchPage extends StatefulWidget {
  const BenchPage({super.key});
  @override
  State<BenchPage> createState() => _BenchPageState();
}

class _BenchPageState extends State<BenchPage>
    with SingleTickerProviderStateMixin {
  late final BenchController c = BenchController(vsync: this);

  @override
  void initState() {
    super.initState();
    c.init();
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: AnimatedBuilder(
          animation: c,
          builder: (context, _) => LayoutBuilder(
            builder: (context, box) {
              final narrow = box.maxWidth < 1100;
              final panel = SizedBox(
                width: narrow ? box.maxWidth : 400,
                child: _panel(),
              );
              final canvas = Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _header(),
                    const SizedBox(height: 10),
                    Expanded(child: MapCanvas(layer: c.image, t: c.sceneT)),
                    const SizedBox(height: 10),
                    FrameChart(samples: c.frames.intervalMs.values, lateMs: c.frames.lateMs),
                  ],
                ),
              );
              return narrow
                  ? SingleChildScrollView(
                      child: Column(children: [
                        SizedBox(height: 420, child: canvas),
                        panel,
                      ]),
                    )
                  : Row(children: [Expanded(child: canvas), panel]);
            },
          ),
        ),
      ),
    );
  }

  Widget _header() => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const Text('Flutter Web 워커 성능 비교',
              style: TextStyle(
                  color: T.text, fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '격자 ${c.gridSide}×${c.gridSide} (${c.gridPoints} pts) → '
              '래스터 ${c.rasterW}×${c.rasterH} (${c.rasterPixels} px) · '
              '갱신 ${c.updateIntervalMs}ms · 유휴 실측 ${c.frames.refreshHz.toInt()}Hz',
              style: const TextStyle(color: T.dim, fontSize: 11.5),
            ),
          ),
        ],
      );

  Widget _panel() => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(4, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _modeSelector(),
            const SizedBox(height: 10),
            _controls(),
            const SizedBox(height: 10),
            if (c.status != null) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: T.bad.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: T.bad.withValues(alpha: 0.4)),
                ),
                child: Text(c.status!,
                    style: const TextStyle(color: T.bad, fontSize: 11)),
              ),
              const SizedBox(height: 10),
            ],
            _metrics(),
            const SizedBox(height: 10),
            ComparisonTable(results: c.results),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: c.results.isEmpty ? null : c.clearResults,
                child: const Text('비교표 비우기',
                    style: TextStyle(fontSize: 11, color: T.dim)),
              ),
            ),
          ],
        ),
      );

  Widget _modeSelector() => Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: T.panel,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: T.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final m in BenchMode.values)
              InkWell(
                onTap: c.sessionActive ? null : () => c.setMode(m),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Radio<BenchMode>(
                        value: m,
                        groupValue: c.mode,
                        onChanged:
                            c.sessionActive ? null : (v) => c.setMode(v!),
                        visualDensity: VisualDensity.compact,
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m.label,
                                style: const TextStyle(
                                    color: T.text,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600)),
                            Text(m.description,
                                style: const TextStyle(
                                    color: T.dim, fontSize: 10.5, height: 1.3)),
                          ],
                        ),
                      ),
                      if (c.results.containsKey(m))
                        const Icon(Icons.check_circle,
                            size: 14, color: T.good),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _controls() => Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(
          color: T.panel,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: T.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _slider('래스터 가로', c.rasterW.toDouble(), 256, 2048, 256,
                (v) => c.setRaster(v.toInt(), (v * 0.75).toInt()),
                '${c.rasterW}×${c.rasterH}'),
            _slider('갱신 주기', c.updateIntervalMs.toDouble(), 50, 1000, 50,
                (v) => c.setInterval(v.toInt()), '${c.updateIntervalMs}ms'),
            const SizedBox(height: 2),
            Row(children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.running ? T.good : T.dim,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                c.sessionActive
                    ? '측정 중 — ${c.mode.label.split('. ').first} · ${c.sessionRemaining}초 남음'
                    : (c.running
                        ? '실행 중 — ${c.mode.label.split('. ').first} · 초당 ${(1000 / c.updateIntervalMs).toStringAsFixed(1)}회 갱신'
                        : '정지됨 — 연속 실행을 눌러야 연산이 돕니다'),
                style: TextStyle(
                    color: c.running ? T.text : T.dim, fontSize: 10.5),
              ),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: c.sessionActive ? null : c.toggleRunning,
                  icon: Icon(c.running ? Icons.stop : Icons.play_arrow,
                      size: 17),
                  label: Text(c.running ? '중지' : '연속 실행',
                      style: const TextStyle(fontSize: 12)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: c.sessionActive ? null : c.runSession,
                  icon: const Icon(Icons.timer_outlined, size: 17),
                  label: Text(
                      c.sessionActive
                          ? '측정 ${c.sessionRemaining}s'
                          : '측정 세션 ${c.sessionSeconds}s',
                      style: const TextStyle(fontSize: 12)),
                ),
              ),
            ]),
          ],
        ),
      );

  Widget _slider(String label, double value, double min, double max,
          double step, ValueChanged<double> onChanged, String display) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(label, style: const TextStyle(color: T.dim, fontSize: 11)),
            const Spacer(),
            Text(display,
                style: const TextStyle(color: T.text, fontSize: 11.5)),
          ]),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 13),
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: ((max - min) / step).round(),
              onChanged: c.sessionActive ? null : onChanged,
            ),
          ),
        ],
      );

  Widget _metrics() {
    final f = c.frames;
    final budget = f.budgetMs;
    final hz = f.refreshHz;
    final isWorker = c.mode == BenchMode.worker;
    Color fpsColor(double v) =>
        v >= hz * 0.92 ? T.good : (v >= hz * 0.67 ? T.warn : T.bad);
    Color msColor(double v) =>
        v <= budget ? T.good : (v <= budget * 2 ? T.warn : T.bad);

    return Column(children: [
      Row(children: [
        Expanded(
          child: MetricCard(
            title: '평균 FPS',
            value: f.liveFps.toStringAsFixed(1),
            unit: 'fps',
            purpose: '전반적인 화면 응답성 확인',
            importance: Importance.high,
            valueColor: fpsColor(f.liveFps),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: MetricCard(
            title: 'P95 Frame Time',
            value: f.p95Ms.toStringAsFixed(1),
            unit: 'ms',
            sub: '예산 ${budget.toStringAsFixed(1)}ms (유휴 ${hz.toInt()}Hz) · '
                'p50 ${f.p50Ms.toStringAsFixed(1)} · build p95 ${f.buildP95Ms.toStringAsFixed(1)}',
            purpose: '순간적인 프레임 지연 확인',
            importance: Importance.veryHigh,
            valueColor: msColor(f.p95Ms),
          ),
        ),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: MetricCard(
            title: 'Dropped Frames',
            value: '${f.sessionDropped}',
            unit: '/ ${f.sessionFrames}',
            sub: '간격 ${f.lateMs.toStringAsFixed(1)}ms 초과 · ${(f.droppedRatio * 100).toStringAsFixed(1)}%',
            purpose: '실제 화면 끊김 확인',
            importance: Importance.veryHigh,
            valueColor: f.droppedRatio > 0.1 ? T.bad : T.good,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: MetricCard(
            title: 'Main Thread Long Tasks',
            value: c.longTaskSupported ? '${c.longTasks.count}' : '—',
            unit: c.longTaskSupported ? '회' : '미지원',
            sub: c.longTaskSupported
                ? '합 ${c.longTasks.totalMs.toStringAsFixed(0)}ms · 최악 ${c.longTasks.worstMs.toStringAsFixed(0)}ms'
                : '이 브라우저는 longtask 를 보고하지 않음',
            purpose: 'Web 메인 스레드의 장시간 차단 여부 확인',
            importance: Importance.veryHigh,
            valueColor: c.longTasks.count > 0 ? T.bad : T.good,
          ),
        ),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: MetricCard(
            title: 'Worker Execution Time',
            value: isWorker ? c.workerExec.mean.toStringAsFixed(1) : '—',
            unit: isWorker ? 'ms' : '해당 없음',
            sub: isWorker
                ? '워커 내부 측정 · E2E 와의 차이 '
                    '${(c.e2e.mean - c.workerExec.mean).toStringAsFixed(1)}ms 가 경계 비용'
                : '워커가 없어 측정 대상이 없다',
            purpose: '백그라운드 연산 수행 시간 확인',
            importance: Importance.normal,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: MetricCard(
            title: 'End-to-End Latency',
            value: c.e2e.mean.toStringAsFixed(1),
            unit: 'ms',
            sub: '요청 → 결과 수신',
            purpose: '워커 도입에 따른 전체 처리 비용 확인',
            importance: Importance.high,
          ),
        ),
      ]),
    ]);
  }
}
