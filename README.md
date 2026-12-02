# Flutter Web 워커 성능 비교

Flutter Web에서 **CPU 집약 연산을 메인 스레드에 두는 것과 Web Worker로 옮기는 것**이
사용자 체감에 어떤 차이를 만드는지, 실행 중에 실시간으로 재서 비교하는 데모다.

![스크린샷](docs/screenshot.png)

## 왜 만들었나

Flutter에서 무거운 연산은 보통 `compute()`로 감싼다. 네이티브에서는 실제로 isolate가 뜨지만,
**웹에서는 아무 일도 일어나지 않는다.**

```dart
// flutter/lib/src/foundation/isolates.dart — 구현이 컴파일 타깃에 따라 갈린다
import '_isolates_io.dart'
    if (dart.library.js_interop) '_isolates_web.dart' as isolates;
```

```dart
// _isolates_io.dart — 네이티브: 진짜 isolate
return Isolate.run<R>(() => callback(message), debugName: debugLabel);

// _isolates_web.dart — 웹: 턴 한 번 양보하고 메인 스레드에서 그대로 실행
await null;
return callback(message);
```

`dart:isolate`를 직접 쓰는 길도 막혀 있다. 웹 계열 타깃은 patch에서 예외를 던진다.

| 타깃 | `Isolate.spawn` |
|---|---|
| VM (네이티브) | VM external `Isolate_spawnFunction` → 실제 생성 |
| dart2js | `throw UnsupportedError("Isolate.spawn")` |
| Wasm | `throw UnsupportedError("Isolate.spawn")` |
| DDC | `_unsupported()` |

> 확인 환경: Flutter 3.50.1 · Dart 3.14.0

그래서 웹에서는 **브라우저의 Web Worker**를 써야 하고, 네이티브와 코드를 한 벌로 유지하려면
그 분기를 빌드 단계로 밀어내야 한다. 이 저장소는 [Squadron](https://pub.dev/packages/squadron)으로
그렇게 하고, **효과를 숫자로 보여준다.**

## 측정 지표

| 측정 지표 | 중요도 | 측정 목적 | 구현 |
|---|---|---|---|
| 평균 FPS | 높음 | 전반적인 화면 응답성 확인 | 연속 프레임의 vsync 간격 |
| P95 Frame Time | 매우 높음 | 순간적인 프레임 지연 확인 | vsync 간격의 95 백분위 |
| Dropped Frames | 매우 높음 | 실제 화면 끊김 확인 | 간격 25ms(예산 1.5배) 초과 프레임 수 |
| Main Thread Long Tasks | 매우 높음 | Web 메인 스레드의 장시간 차단 여부 확인 | 브라우저 `PerformanceObserver('longtask')` |
| Worker Execution Time | 보통 | 백그라운드 연산 수행 시간 확인 | 워커 내부 `Stopwatch` (워커 모드에만 존재) |
| End-to-End Latency | 높음 | 워커 도입에 따른 전체 처리 비용 확인 | 메인 스레드에서 요청 → 결과 픽셀 수신 (이미지 디코드 제외) |

### 프레임 예산 — 유휴 실측에서 구한다

프레임 예산을 60Hz(16.67ms)로 고정하면 120Hz 디스플레이에서 틀린 판정을 한다.
74fps 가 "나쁘지 않음"으로 보이고, 늦은 프레임 기준 25ms 도 너무 헐거워진다.

그래서 **시작 직후 유휴 상태에서 프레임 간격을 재 예산을 정한다.**
하드웨어 주사율을 조회하는 게 아니라 실측값이다 — ProMotion 처럼 적응형 패널은
120Hz 라도 100Hz 로 돌 수 있고, 판정 기준으로는 "이 환경이 실제로 낼 수 있는 상한"이 맞다.
부하 중에 재면 안 된다 — 메인 스레드가 막힌 뒤 따라잡는 짧은 간격이 몰려
60Hz 화면이 75Hz 로 읽혔다. 보정값은 세션 결과에도 함께 기록된다.

### 프레임 측정에서 주의한 점

Flutter의 `FrameTiming.totalSpan`은 **그 프레임을 만드는 데 든 비용**이라,
메인 스레드가 막혀 **프레임이 아예 생성되지 않은 구간은 잡지 못한다.**
실제로 `totalSpan`으로 재면 메인 스레드를 26ms씩 막아도 "60fps, 끊김 없음"으로 나온다.

그래서 이 저장소는 연속한 프레임의 **vsync 타임스탬프 간격**을 1차 지표로 쓴다.
`totalSpan`은 `build p95`로 따로 병기한다.

## 측정 결과

격자 194×194(37636점) → 래스터 1536×1152(1,769,472px), 갱신 150ms, 10초 세션 — **앱 기본값**.
Chrome 158 · Apple Silicon macOS. 원본: [`docs/sample-result.json`](docs/sample-result.json)

| 지표 | A. 메인 스레드 (동기) | B. `compute()` | C. Squadron 워커 |
|---|---|---|---|
| 평균 FPS | 49.3 | 53.0 | **60.1** |
| P95 Frame Time | 62.4 ms | 60.1 ms | **17.9 ms** |
| Dropped Frames | 66 / 493 (13.4%) | 66 / 530 (12.5%) | **0 / 600 (0%)** |
| Main Thread Long Tasks | 66회 · 3,593 ms | 66회 · 3,495 ms | **0회** |
| Worker Execution Time | 54.8 ms | 53.4 ms | **51.4 ms** |
| End-to-End Latency | 54.8 ms | 53.4 ms | **53.2 ms** |

**읽는 법**

- **`compute()`는 웹에서 해결책이 아니다.** B가 A와 사실상 같다 — SDK 소스가 예고한 그대로다.
- **10초 중 3.5초 동안 메인 스레드가 막혀 있었다.** Long Task 66회 × 평균 54ms.
  워커로 옮기면 0회가 된다.
- **총 연산 시간은 줄지 않는다.** Worker Execution Time은 세 모드가 비슷하다.
  워커의 이득은 "더 빨라진다"가 아니라 **"UI를 붙잡지 않는다"** 는 것이다.
- **부하를 올리면 격차가 커진다.** 래스터 2048×1536 · 갱신 200ms 에서는
  39.8fps / P95 101.9ms / Long Task 39회 3,797ms 대 60.1fps / 17.6ms / 0회 가 된다.

### A 와 B 는 통계적으로 구분되지 않는다

평균 FPS 만 보면 어떤 때는 A 가, 어떤 때는 B 가 높다. 각 4회씩 반복한 결과다.

| run | A. 메인 동기 | B. `compute()` | 높은 쪽 |
|---|---|---|---|
| 1 | 52.3 | 53.0 | B |
| 2 | 52.3 | 52.5 | B |
| 3 | 48.8 | 46.7 | A |
| 4 | 53.2 | 53.1 | A |

A 의 자체 변동폭(48.8~53.2, 4.4fps)이 A·B 간 최대 차이(2.1fps)보다 크다.
반면 **8회 전부** 늦은 프레임 53개 · Long Task 53회로 완전히 같았고,
Long Task 총합도 A 2,750~2,811ms / B 2,780~2,846ms 로 겹친다.

`compute()` 가 웹에서 아무것도 하지 않는다는 가장 강한 증거다.
평균 FPS 는 노이즈가 커서 단독으로 읽으면 안 된다.

### Worker Execution Time 은 워커 모드에만 있다

A·B 에서는 `—` 로 비워 둔다. 워커가 없으니 잴 대상이 없고,
메인 스레드에서 재면 End-to-End Latency 와 **같은 구간**이라 숫자만 중복된다.

C 에서는 두 값의 차이가 **워커를 쓴 대가**다 — 요청·결과 직렬화와 스케줄링.
3MB 가까운 RGBA 를 주고받고도 2ms 안팎이고, 그 대가로 메인 스레드 점유가 0 이 된다.

### 지표 하나만 보면 놓친다

부하가 가벼우면(래스터 1024, 연산 약 25ms) 끊김이 전체 프레임의 2% 수준이다.
**P95는 상위 5%만 보므로 이 2%를 걸러내 세 모드가 모두 17.0ms 로 같게 나온다.**
그때도 Dropped Frames 는 13 대 0 으로 차이를 잡는다.

지표 표에서 P95 Frame Time 과 Dropped Frames 가 **둘 다** "매우 높음"인 이유가 여기 있다.
하나는 지연의 크기를, 다른 하나는 빈도를 본다. 앱 기본값을 1536×1152 · 150ms 로 둔 것도
기본 상태에서 두 지표가 모두 반응하게 하기 위해서다.

## 실행

```bash
./tool/build_web.sh                      # 코드 생성 → 워커 JS 컴파일 → 웹 빌드
(cd build/web && python3 -m http.server 8777)
open http://localhost:8777
```

열면 바로 연산 루프가 돈다. **모드를 바꾸면 지도가 즉시 반응한다** —
A·B 에서는 타겟과 스윕선이 끊기고, C 로 바꾸면 같은 연산량인데 부드러워진다.
`측정 세션` 버튼은 고정 시간 동안 재서 비교표에 한 줄을 남긴다.

개발 중에는:

```bash
flutter pub get
dart run build_runner build
dart compile js lib/worker/gis_service.web.g.dart -O2 \
  -o web/workers/gis_service.web.g.dart.js
flutter run -d chrome
```

> 워커 JS 컴파일을 빠뜨리면 **런타임에야** 실패가 드러난다(화면에 워커 시작 실패가 표시된다).
> 그래서 모든 단계를 `tool/build_web.sh` 한 명령에 묶었다.

### URL 파라미터

링크 하나로 같은 조건을 재현할 수 있다.

| 파라미터 | 의미 | 예 |
|---|---|---|
| `mode` | `main` · `compute` · `worker` | `?mode=worker` |
| `raster` | 래스터 가로 (세로는 3:4) | `?raster=2048` |
| `grid` | 격자 한 변 | `?grid=194` |
| `interval` | 갱신 주기(ms) | `?interval=200` |
| `seconds` | 세션 길이(초) | `?seconds=8` |
| `auto` | `all`=세 모드 차례로, `1`=현재 모드만 | `?auto=all` |

```
http://localhost:8777/?auto=all&seconds=8&raster=2048&interval=200
```

자동 실행이 끝나면 결과가 `window.benchResults`(JSON 문자열)에 들어간다.
헤드리스 브라우저로 긁어 CI에 붙이거나 수치를 갱신할 수 있다.

## 구조

```
lib/
├── core/gis_workload.dart        순수 연산 — 메인 스레드와 워커가 같은 코드를 쓴다
├── worker/gis_service.dart       @SquadronService — 타깃별 진입점이 생성된다
├── metrics/
│   ├── frame_sampler.dart        vsync 간격 기반 FPS · P95 · 늦은 프레임
│   ├── long_task_observer.dart   PerformanceObserver('longtask')
│   └── rolling_stats.dart        롤링 윈도우 · 백분위
├── bench/
│   ├── bench_controller.dart     모드 전환 · 세션 실행 · 지표 수집
│   └── automation.dart           URL 파라미터 · 결과 JSON 내보내기
└── ui/                           실시간 대시보드
```

워크로드는 관제 화면의 기상 레이어 갱신을 재구성한 것이다 —
성긴 바람벡터 격자를 화면 해상도로 쌍선형 보간해 RGBA 래스터를 만든다.
메인 스레드와 워커가 **같은 함수**를 호출하므로, 비교되는 것은 연산이 아니라 **실행 공간**이다.

## 한계

- **합성 워크로드다.** 실제 제품 코드가 아니라 같은 형태·규모로 재구성한 연산이다.
- **절대 수치는 기기·브라우저에 따라 달라진다.** 모드 간 **비교**가 이 저장소의 주장이다.
- **Long Task는 50ms 임계가 있다.** 래스터 1024(연산 ~26ms)에서는 Long Task가 0으로 나오지만
  프레임은 이미 끊긴다. 임계 아래의 차단은 P95 Frame Time으로 봐야 한다.
- **Safari는 `longtask`를 보고하지 않는다.** 해당 카드는 "미지원"으로 표시된다.
- **탭을 백그라운드에 두면 브라우저가 타이머를 늦춘다.** 갱신 횟수가 설정값에 못 미치면
  비교가 성립하지 않으므로, 앱이 비교표 위에 경고를 띄운다.
- **WASM 워커 경로는 포함하지 않았다.** Squadron은 지원하지만 이 데모는 JS 워커만 컴파일한다.
