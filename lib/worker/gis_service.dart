import 'dart:async';
import 'dart:typed_data';

import 'package:squadron/squadron.dart';

import '../core/gis_workload.dart';

// activator 는 플랫폼별 진입점을 조건부 import 하므로 part 가 아니라 import 다
import 'gis_service.activator.g.dart';

part 'gis_service.worker.g.dart';

/// Native 에서는 Isolate, Web 에서는 Web Worker(JS·WASM) 로 내려간다.
/// 호출부는 어느 쪽인지 알 필요가 없다 — 분기는 빌드 단계가 담당한다.
@SquadronService(baseUrl: 'workers', targetPlatform: TargetPlatform.all)
base class GisService {
  /// [elapsedMicros, pixels] 를 돌려준다.
  /// 커스텀 마샬러 없이 Worker Execution Time 을 함께 싣기 위한 최소 형태다.
  @SquadronMethod()
  FutureOr<List<Object?>> renderLayer(
    Float32List grid,
    int gw,
    int gh,
    int ow,
    int oh,
    double phase,
  ) {
    final sw = Stopwatch()..start();
    final pixels = GisWorkload.renderLayer(grid, gw, gh, ow, oh, phase);
    sw.stop();
    return [sw.elapsedMicroseconds, pixels];
  }
}
