import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// 브라우저가 보고하는 Long Task 를 센다.
///
/// Long Task 는 **메인 스레드를 50ms 이상 연속으로 점유한 작업**이다.
/// Flutter 의 FrameTiming 은 "프레임이 늦었다"는 결과를 보여주지만, Long Task 는
/// "메인 스레드가 막혔다"는 원인을 브라우저 관점에서 직접 보여준다.
/// 이 사례에서 가장 중요한 지표인 이유다 — 웹에서 compute() 가 메인 스레드에서
/// 돌면 여기에 그대로 잡힌다.
class LongTaskObserver {
  web.PerformanceObserver? _observer;

  int count = 0;
  double totalMs = 0;
  double worstMs = 0;

  /// 브라우저가 longtask 를 지원하는지 (Safari 는 미지원)
  static bool get isSupported {
    try {
      final types = web.PerformanceObserver.supportedEntryTypes.toDart;
      return types.any((t) => t.toDart == 'longtask');
    } catch (_) {
      return false;
    }
  }

  void start() {
    if (_observer != null || !isSupported) return;
    void onEntries(
      web.PerformanceObserverEntryList list,
      web.PerformanceObserver _,
    ) {
      for (final entry in list.getEntries().toDart) {
        final ms = entry.duration;
        count += 1;
        totalMs += ms;
        if (ms > worstMs) worstMs = ms;
      }
    }

    final observer = web.PerformanceObserver(onEntries.toJS);
    observer.observe(
      web.PerformanceObserverInit(
        entryTypes: <JSString>['longtask'.toJS].toJS,
      ),
    );
    _observer = observer;
  }

  void stop() {
    _observer?.disconnect();
    _observer = null;
  }

  void reset() {
    count = 0;
    totalMs = 0;
    worstMs = 0;
  }
}
