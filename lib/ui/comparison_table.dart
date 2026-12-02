import 'package:flutter/material.dart';

import '../bench/bench_mode.dart';
import '../bench/session_result.dart';
import 'theme.dart';

/// 모드별 세션 결과 비교표. 지표 표의 6개 항목을 행으로 둔다.
class ComparisonTable extends StatelessWidget {
  const ComparisonTable({super.key, required this.results});
  final Map<BenchMode, SessionResult> results;

  @override
  Widget build(BuildContext context) {
    final modes = BenchMode.values.where(results.containsKey).toList();
    if (modes.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: T.panel,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: T.line),
        ),
        child: const Text(
          '모드를 바꿔가며 "측정 세션"을 돌리면 여기에 비교표가 쌓입니다.',
          style: TextStyle(color: T.dim, fontSize: 11.5),
        ),
      );
    }

    String fmt(double v, [int d = 1]) => v.toStringAsFixed(d);
    final rows = <(String, String Function(SessionResult), bool)>[
      ('평균 FPS', (r) => fmt(r.avgFps), true),
      ('P95 Frame Time', (r) => '${fmt(r.p95FrameMs)} ms', false),
      ('Dropped Frames',
          (r) => '${r.droppedFrames} / ${r.totalFrames}', false),
      ('Main Thread Long Tasks',
          (r) => r.longTaskSupported
              ? '${r.longTaskCount}회 · ${fmt(r.longTaskTotalMs, 0)}ms'
              : '미지원', false),
      ('Worker Execution Time', (r) => '${fmt(r.workerExecMs)} ms', false),
      ('End-to-End Latency', (r) => '${fmt(r.endToEndMs)} ms', false),
      ('갱신 횟수', (r) => '${r.updates}', true),
    ];

    return Container(
      decoration: BoxDecoration(
        color: T.panel,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: T.line),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text('모드별 비교',
                      style: TextStyle(
                          color: T.text,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600)),
                ),
                Text('${results.values.first.durationSeconds}초 세션',
                    style: const TextStyle(color: T.dim, fontSize: 10.5)),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 34,
              dataRowMinHeight: 30,
              dataRowMaxHeight: 34,
              horizontalMargin: 10,
              columnSpacing: 10,
              columns: [
                const DataColumn(
                    label: Text('지표',
                        style: TextStyle(color: T.dim, fontSize: 11))),
                for (final m in modes)
                  DataColumn(
                      label: Text(m.label.split('. ').first,
                          style: const TextStyle(
                              color: T.text,
                              fontSize: 11,
                              fontWeight: FontWeight.w600))),
              ],
              rows: [
                for (final (name, get, higherBetter) in rows)
                  DataRow(cells: [
                    DataCell(Text(name,
                        style: const TextStyle(color: T.dim, fontSize: 11))),
                    for (final m in modes)
                      DataCell(Text(get(results[m]!),
                          style: TextStyle(
                              color: _tint(name, results, m, higherBetter),
                              fontSize: 11.5,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ]))),
                  ]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 같은 행에서 가장 좋은 값에 색을 준다. 비교가 한눈에 되도록.
  Color _tint(String name, Map<BenchMode, SessionResult> rs, BenchMode m,
      bool higherBetter) {
    double? metric(SessionResult r) => switch (name) {
          '평균 FPS' => r.avgFps,
          'P95 Frame Time' => r.p95FrameMs,
          'Dropped Frames' => r.droppedRatio,
          'Main Thread Long Tasks' =>
            r.longTaskSupported ? r.longTaskTotalMs : null,
          'End-to-End Latency' => r.endToEndMs,
          _ => null,
        };
    final mine = metric(rs[m]!);
    if (mine == null) return T.text;
    final all = rs.values.map(metric).whereType<double>().toList();
    if (all.length < 2) return T.text;
    final best = higherBetter ? all.reduce((a, b) => a > b ? a : b)
                              : all.reduce((a, b) => a < b ? a : b);
    final worst = higherBetter ? all.reduce((a, b) => a < b ? a : b)
                               : all.reduce((a, b) => a > b ? a : b);
    if (mine == best) return T.good;
    if (mine == worst) return T.bad;
    return T.text;
  }
}
