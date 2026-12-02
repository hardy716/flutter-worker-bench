import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../core/gis_workload.dart';
import '../metrics/frame_sampler.dart';
import '../metrics/long_task_observer.dart';
import '../metrics/rolling_stats.dart';
import '../worker/gis_service.dart';
import 'automation.dart';
import 'bench_mode.dart';
import 'session_result.dart';

/// compute() 진입점. 최상위 함수여야 하고 인자는 하나만 받는다.
Uint8List _computeEntry(List<Object?> a) => GisWorkload.renderLayer(
      a[0] as Float32List,
      a[1] as int,
      a[2] as int,
      a[3] as int,
      a[4] as int,
      a[5] as double,
    );

class BenchController extends ChangeNotifier {
  BenchController({required TickerProvider vsync}) {
    _ticker = vsync.createTicker(_onTick);
  }

  // ---- 설정 ----------------------------------------------------------------
  BenchMode mode = BenchMode.mainSync;
  int gridSide = 194;        // 194x194 = 37,636 격자점
  // 기본값은 "차이가 바로 보이는" 쪽으로 둔다. 래스터 1024(연산 약 25ms)에서는
  // 끊김이 전체 프레임의 2% 수준이라 P95(상위 5%)가 걸러내 버린다.
  int rasterW = 1536;
  int rasterH = 1152;
  int updateIntervalMs = 150;
  int sessionSeconds = 10;

  // ---- 상태 ----------------------------------------------------------------
  late final Ticker _ticker;
  Timer? _updateTimer;
  Timer? _sessionTimer;
  Timer? _uiTimer;

  final frames = FrameSampler();
  final longTasks = LongTaskObserver();
  final e2e = RollingWindow(120);
  final workerExec = RollingWindow(120);

  GisServiceWorker? _worker;
  Float32List _grid = GisWorkload.makeGrid(194, 194);
  ui.Image? image;
  double _phase = 0;
  bool _busy = false;
  int _updates = 0;

  bool running = false;
  bool sessionActive = false;
  int sessionRemaining = 0;
  String? status;

  final results = <BenchMode, SessionResult>{};

  int get gridPoints => gridSide * gridSide;
  int get rasterPixels => rasterW * rasterH;
  bool get longTaskSupported => LongTaskObserver.isSupported;

  // ---- 수명주기 -------------------------------------------------------------
  Future<void> init() async {
    _applyUrlParams();
    frames.attach();
    longTasks.start();
    _ticker.start();
    _uiTimer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (hasListeners) notifyListeners();
    });
    // 부하를 걸기 전에 유휴 상태에서 주사율을 잰다
    await frames.calibrate();
    notifyListeners();
    await _ensureWorker();
    _publish(done: false);
    if (Automation.autoParam() == null) {
      start(); // 열자마자 돌아가야 모드 전환 효과가 즉시 보인다
    } else {
      await _maybeAutoRun();
      start(); // 자동 실행이 끝나도 멈춰 두지 않는다
    }
  }

  void _applyUrlParams() {
    final raster = Automation.intParam('raster');
    if (raster != null && raster >= 128 && raster <= 4096) {
      rasterW = raster;
      rasterH = (raster * 0.75).round();
    }
    final grid = Automation.intParam('grid');
    if (grid != null && grid >= 16 && grid <= 512) {
      gridSide = grid;
      _grid = GisWorkload.makeGrid(grid, grid);
    }
    final interval = Automation.intParam('interval');
    if (interval != null && interval >= 16 && interval <= 5000) {
      updateIntervalMs = interval;
    }
    final seconds = Automation.intParam('seconds');
    if (seconds != null && seconds >= 2 && seconds <= 120) {
      sessionSeconds = seconds;
    }
    final m = Automation.modeParam();
    if (m != null) mode = m;
  }

  /// ?auto=all → 세 모드를 차례로, ?auto=1 → 현재 모드만
  Future<void> _maybeAutoRun() async {
    final auto = Automation.autoParam();
    if (auto == null) return;
    final modes = auto == 'all' ? BenchMode.values : <BenchMode>[mode];
    for (final m in modes) {
      setMode(m);
      // 모드 전환 직후의 과도 구간을 측정에 섞지 않는다
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await runSession();
      while (sessionActive) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      _publish(done: false);
    }
    _publish(done: true);
  }

  void _publish({required bool done}) => Automation.publish(
        results,
        done: done,
        config: {
          'gridSide': gridSide,
          'gridPoints': gridPoints,
          'rasterW': rasterW,
          'rasterH': rasterH,
          'rasterPixels': rasterPixels,
          'updateIntervalMs': updateIntervalMs,
          'sessionSeconds': sessionSeconds,
          'longTaskSupported': longTaskSupported,
          'refreshHz': frames.refreshHz,
          'frameBudgetMs': double.parse(frames.budgetMs.toStringAsFixed(2)),
        },
      );

  Future<void> _ensureWorker() async {
    if (_worker != null) return;
    try {
      final w = GisServiceWorker();
      await w.start();
      _worker = w;
      status = null;
    } catch (e) {
      status = '워커 시작 실패: $e';
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _updateTimer?.cancel();
    _sessionTimer?.cancel();
    _uiTimer?.cancel();
    _ticker.dispose();
    frames.detach();
    longTasks.stop();
    _worker?.stop();
    image?.dispose();
    super.dispose();
  }

  // ---- 애니메이션 -----------------------------------------------------------
  // 레이어 갱신과 무관하게 매 프레임 움직이는 요소가 있어야 FPS 가 의미를 갖는다.
  double sceneT = 0;
  void _onTick(Duration elapsed) {
    sceneT = elapsed.inMicroseconds / 1e6;
    notifyListeners();
  }

  // ---- 설정 변경 -----------------------------------------------------------
  void setMode(BenchMode m) {
    if (m == mode) return;
    mode = m;
    _resetMetrics();
    if (running) _startLoop(); // 주기 타이머를 새 모드로 다시 건다
    notifyListeners();
  }

  void setGridSide(int v) {
    gridSide = v;
    _grid = GisWorkload.makeGrid(v, v);
    notifyListeners();
  }

  void setRaster(int w, int h) {
    rasterW = w;
    rasterH = h;
    notifyListeners();
  }

  void setInterval(int ms) {
    updateIntervalMs = ms;
    if (running) {
      _startLoop();
    }
    notifyListeners();
  }

  // ---- 실행 ----------------------------------------------------------------
  void toggleRunning() {
    running ? stop() : start();
  }

  void start() {
    running = true;
    _resetMetrics();
    _startLoop();
    notifyListeners();
  }

  void stop() {
    running = false;
    _updateTimer?.cancel();
    _updateTimer = null;
    notifyListeners();
  }

  void _startLoop() {
    _updateTimer?.cancel();
    _updateTimer = Timer.periodic(
      Duration(milliseconds: updateIntervalMs),
      (_) => _tickUpdate(),
    );
  }

  void _resetMetrics() {
    frames.resetSession();
    longTasks.reset();
    e2e.clear();
    workerExec.clear();
    _updates = 0;
  }

  /// 고정 시간 측정 세션 — 모드별 결과를 저장해 비교표를 만든다.
  Future<void> runSession() async {
    if (sessionActive) return;
    if (mode == BenchMode.worker) await _ensureWorker();
    sessionActive = true;
    sessionRemaining = sessionSeconds;
    running = true;
    _resetMetrics();
    _startLoop();
    notifyListeners();

    _sessionTimer?.cancel();
    _sessionTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      sessionRemaining -= 1;
      if (sessionRemaining <= 0) {
        t.cancel();
        _finishSession();
      }
      notifyListeners();
    });
  }

  void _finishSession() {
    results[mode] = SessionResult(
      mode: mode,
      durationSeconds: sessionSeconds,
      avgFps: frames.fps,
      p95FrameMs: frames.p95Ms,
      droppedFrames: frames.sessionDropped,
      totalFrames: frames.sessionFrames,
      longTaskCount: longTasks.count,
      longTaskTotalMs: longTasks.totalMs,
      longTaskWorstMs: longTasks.worstMs,
      workerExecMs: workerExec.mean,
      endToEndMs: e2e.mean,
      updates: _updates,
      longTaskSupported: longTaskSupported,
      rasterW: rasterW,
      rasterH: rasterH,
      intervalMs: updateIntervalMs,
      refreshHz: frames.refreshHz,
    );
    sessionActive = false;
    // 멈추면 부하가 사라져 실시간 FPS 가 유휴 수준(= 워커 모드처럼)으로 올라간다.
    // 라디오는 A 인데 지표는 C 처럼 보이게 되므로, 측정이 끝나도 계속 돌린다.
    // 기록된 결과는 위에서 이미 확정됐으므로 영향받지 않는다.
    _resetMetrics();
    _startLoop();
    _publish(done: false);
    notifyListeners();
  }

  void clearResults() {
    results.clear();
    notifyListeners();
  }

  // ---- 한 번의 레이어 갱신 ---------------------------------------------------
  Future<void> _tickUpdate() async {
    if (_busy) return; // 이전 갱신이 안 끝났으면 건너뛴다
    _busy = true;
    _phase += 0.08;
    final sw = Stopwatch()..start();
    Uint8List? pixels;
    double execMs = 0;

    try {
      switch (mode) {
        case BenchMode.mainSync:
          final inner = Stopwatch()..start();
          pixels = GisWorkload.renderLayer(
              _grid, gridSide, gridSide, rasterW, rasterH, _phase);
          execMs = inner.elapsedMicroseconds / 1000.0;

        case BenchMode.computeFn:
          final inner = Stopwatch()..start();
          pixels = await compute(_computeEntry,
              <Object?>[_grid, gridSide, gridSide, rasterW, rasterH, _phase]);
          execMs = inner.elapsedMicroseconds / 1000.0;

        case BenchMode.worker:
          final w = _worker;
          if (w == null) {
            _busy = false;
            return;
          }
          final res = await w.renderLayer(
              _grid, gridSide, gridSide, rasterW, rasterH, _phase);
          execMs = (res[0] as int) / 1000.0;
          pixels = res[1] as Uint8List;
      }
    } catch (e) {
      status = '갱신 실패: $e';
      _busy = false;
      notifyListeners();
      return;
    }

    sw.stop();
    final now = DateTime.now().microsecondsSinceEpoch;
    e2e.add(sw.elapsedMicroseconds / 1000.0, now);
    workerExec.add(execMs, now);
    _updates += 1;

    if (pixels != null) await _decode(pixels);
    _busy = false;
  }

  Future<void> _decode(Uint8List pixels) async {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      rasterW,
      rasterH,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    final img = await completer.future;
    image?.dispose();
    image = img;
  }
}
