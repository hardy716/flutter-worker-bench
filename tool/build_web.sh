#!/usr/bin/env bash
# 워커는 런타임 파일이 따로 필요해서, 한 단계라도 빠지면 런타임에야 실패가 드러난다.
# 그래서 모든 단계를 한 명령에 묶는다 — EYEMAP 에서 `eyemap deploy web` 으로 묶었던 것과 같은 이유다.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "[1/4] 의존성"
flutter pub get

echo "[2/4] Squadron 코드 생성"
dart run build_runner build

echo "[3/4] 워커 JS 컴파일 → web/workers/"
mkdir -p web/workers
dart compile js lib/worker/gis_service.web.g.dart -O2 \
  -o web/workers/gis_service.web.g.dart.js

echo "[4/4] 웹 빌드"
flutter build web --release

echo
echo "완료 — build/web"
echo "  로컬 확인:  (cd build/web && python3 -m http.server 8777)"
echo "  자동 실행:  http://localhost:8777/?auto=all&seconds=8&raster=2048&interval=200"
