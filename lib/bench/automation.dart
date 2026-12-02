import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'bench_mode.dart';
import 'session_result.dart';

/// URL 파라미터로 설정·자동 실행을 받고, 결과를 JS 전역으로 내보낸다.
///
/// 면접관이 링크 하나로 같은 조건을 재현할 수 있게 하고,
/// 헤드리스 브라우저에서 결과를 긁어 README 수치를 갱신할 수 있게 하는 장치다.
///
///   ?raster=1024&interval=100&seconds=10&auto=all
///   ?mode=worker&auto=1
class Automation {
  static Map<String, String> params() {
    final out = <String, String>{};
    final search = web.window.location.search;
    if (search.isEmpty) return out;
    for (final part in search.replaceFirst('?', '').split('&')) {
      if (part.isEmpty) continue;
      final i = part.indexOf('=');
      if (i < 0) {
        out[part] = '';
      } else {
        out[Uri.decodeComponent(part.substring(0, i))] =
            Uri.decodeComponent(part.substring(i + 1));
      }
    }
    return out;
  }

  static int? intParam(String key) {
    final v = params()[key];
    return v == null ? null : int.tryParse(v);
  }

  static BenchMode? modeParam() => switch (params()['mode']) {
        'main' || 'mainSync' || 'a' || 'A' => BenchMode.mainSync,
        'compute' || 'computeFn' || 'b' || 'B' => BenchMode.computeFn,
        'worker' || 'c' || 'C' => BenchMode.worker,
        _ => null,
      };

  /// 'all' = 세 모드를 차례로, '1'/'true' = 현재 모드만
  static String? autoParam() {
    final v = params()['auto'];
    if (v == null) return null;
    return v.isEmpty ? '1' : v;
  }

  /// 결과를 window.benchResults (JSON 문자열) 로 내보낸다.
  static void publish(
    Map<BenchMode, SessionResult> results, {
    required bool done,
    required Map<String, Object?> config,
  }) {
    final payload = <String, Object?>{
      'done': done,
      'config': config,
      'results': [
        for (final r in results.values)
          {
            'mode': r.mode.name,
            'label': r.mode.label,
            'durationSeconds': r.durationSeconds,
            'refreshHz': r.refreshHz,
            'avgFps': _r(r.avgFps, 2),
            'p95FrameMs': _r(r.p95FrameMs, 2),
            'droppedFrames': r.droppedFrames,
            'totalFrames': r.totalFrames,
            'droppedPct': _r(r.droppedRatio * 100, 1),
            'longTaskSupported': r.longTaskSupported,
            'longTaskCount': r.longTaskCount,
            'longTaskTotalMs': _r(r.longTaskTotalMs, 1),
            'longTaskWorstMs': _r(r.longTaskWorstMs, 1),
            'workerExecMs':
                r.workerExecMs == null ? null : _r(r.workerExecMs!, 2),
            'endToEndMs': _r(r.endToEndMs, 2),
            'updates': r.updates,
          },
      ],
    };
    globalContext.setProperty('benchResults'.toJS, jsonEncode(payload).toJS);
  }

  static double _r(double v, int d) =>
      double.parse(v.toStringAsFixed(d));
}
