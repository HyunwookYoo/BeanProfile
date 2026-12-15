# Android 백업 가져오기 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Android에서 앱 밖(다운로드 폴더·카톡 받은 파일·Google Drive)의 백업 JSON을 시스템 파일 선택 창으로 골라 복원한다.

**Architecture:** `BackupService` seam에 `canPickFile`·`pickBackupFile()`을 더하고, `SharePlusBackupService`는 `FileSelectorPlatform.instance.openFile()`로 고른 파일을 임시 폴더에 복사해 기존 `readBackup` 경로에 넘긴다. 설정 화면 가져오기는 Android에서 빈 목록이면 선택 창을 바로 열고, 목록이 있으면 시트 맨 아래에 "기기에서 파일 찾기"를 둔다. 확인 다이얼로그 → `readBackup` → `replaceAll`은 M5 그대로.

**Tech Stack:** Flutter 3.44.6 · Riverpod 3 · drift · `file_selector_android` ^0.5.2+11 · `file_selector_platform_interface` ^2.7.0

**Spec:** [`docs/plans/android-backup-import-design.md`](./android-backup-import-design.md)

## 출발점 — 작업 트리에 시험 구현이 있다

브랜치 `android-backup-import`에 **커밋 안 된** 시험 구현이 있다(설계 이전에 만든 스파이크). 설계와 거의 같으므로 버리지 않고 이 계획의 기반으로 쓴다.

| 파일 | 이미 있는 것 |
|---|---|
| `pubspec.yaml`/`pubspec.lock` | `file_selector_android: ^0.5.2+11`, `file_selector_platform_interface: ^2.7.0` |
| `lib/services/backup_service.dart` | `canPickFile`(`Platform.isAndroid`) · `pickBackupFile()`(임시 폴더 `picked-backup.json`) |
| `lib/features/settings/settings_screen.dart` | `_import`의 빈 목록 → 선택 창 분기 · `_FileSheet(canPickFile:)` 타일 · `_PickFromDevice` · 선택 창 예외 스낵 |
| `test/helpers.dart` | `FakeBackupService(canPickFile:, pickResult:)` · `pickCalls` |
| `test/widget/settings_screen_test.dart` | 그룹 "Android — 기기의 다른 위치에서 백업 고르기" 테스트 4개 |

각 태스크는 이 코드를 **검토하고 빈 곳을 채운다.** 이미 있는 테스트가 통과한다고 끝이 아니다 — 가드를 지워 빨개지는지 확인해야 한다.

## Global Constraints

- iOS 흐름·빌드 무변경. 앱용 `file_selector` 패키지(iOS 구현 동반)는 **넣지 않는다.** 런타임 의존성은 `file_selector_android`·`file_selector_platform_interface` 둘만.
- 선택 창에 파일 형식 필터(`acceptedTypeGroups`)를 **걸지 않는다.**
- 고른 파일은 `getTemporaryDirectory()/picked-backup.json`으로 복사한다. 문서 폴더에 넣지 않는다.
- 가져오기는 전체 교체(`replaceAll`) + 기존 확인 다이얼로그. DB 스키마·백업 포맷(`schemaVersion` 1) 무수정.
- 문구(정확히): 시트 타일 `기기에서 파일 찾기` · 선택 창 예외 스낵 `파일을 열 수 없어요: $e` · 읽기 실패 스낵 `백업 파일을 읽을 수 없어요: $e`(기존).
- `dart format`을 파일 전체에 돌리지 않는다(기존 코드가 리플로됨). 바꾼 줄만 손으로 맞춘다.
- 커밋은 파일을 이름으로 `git add`한다. `git add -A`/`.` 금지. `AGENTS.md`·`data/`·`samples/cards`·사용자 백업 JSON은 절대 스테이징하지 않는다.
- 폰에 로컬 빌드를 설치하지 않는다. 실측은 에뮬레이터만, 끝나면 끈다.

## Review Focus

1. **백업이 아닌 파일을 고름**(사진·다른 JSON) — 확인 후 `백업 파일을 읽을 수 없어요` 스낵, 기존 원두 그대로. → Task 2 테스트 `선택 창에서 백업이 아닌 파일을 고르면 기존 데이터가 남는다`.
2. **두 번째로 고른 파일이 첫 번째 임시 복사본에 덮여 읽힘**(같은 `picked-backup.json` 이름) — 두 번째 고름은 두 번째 바이트를 돌려줘야 한다. → Task 1 테스트 `두 번 고르면 두 번째 파일 내용이 남는다`.
3. **선택 창 자체가 예외** — 스낵만, 다이얼로그·복원 없음. → Task 2 테스트 `파일 선택 창이 실패하면 안내하고 아무것도 바꾸지 않는다`.
4. **선택 창으로 고른 뒤 확인 다이얼로그에서 취소** — 읽지도 바꾸지도 않는다. → Task 2 테스트 `선택 창으로 고른 뒤 확인을 취소하면 아무것도 바뀌지 않는다`.
5. **선택 창 호출에 필터가 몰래 들어감** — 카톡·Drive 파일이 목록에서 숨는다. → Task 1 테스트 `파일 형식 필터 없이 선택 창을 연다`.

---

### Task 1: `SharePlusBackupService.pickBackupFile` 호스트 테스트

지금 `pickBackupFile`은 기기 전용이라 아무 테스트도 없다. 플랫폼 인터페이스 두 개(`FileSelectorPlatform`·`PathProviderPlatform`)를 가짜로 바꿔 호스트에서 검증한다. `canPickFile`(`Platform.isAndroid`)은 호스트에서 시험하지 않는다.

**Files:**
- Modify: `pubspec.yaml` (dev_dependencies)
- Modify (검토만, 필요 시 수정): `lib/services/backup_service.dart:88-99`
- Create: `test/unit/backup_service_pick_test.dart`

**Interfaces:**
- Consumes: 작업 트리의 `SharePlusBackupService.pickBackupFile(): Future<BackupFile?>`, `BackupFile{path, name, modified}`
- Produces: 없음(Task 2는 seam의 가짜만 쓴다)

- [ ] **Step 1: dev 의존성 추가** — `pubspec.yaml` `dev_dependencies`에 `plugin_platform_interface: ^2.1.8`, `path_provider_platform_interface: ^2.1.2`(이미 lock에 transitive로 있는 버전). `flutter pub get`. `depend_on_referenced_packages` 린트 때문에 테스트에서 직접 import하려면 필요하다.

- [ ] **Step 2: 테스트 작성** — 가짜 두 개는 `MockPlatformInterfaceMixin`을 섞는다.
  - `_FakeSelector extends FileSelectorPlatform`: `openFile(...)`이 큐에서 다음 `XFile?`을 돌려주고, 받은 `acceptedTypeGroups`를 `lastGroups`에 기록.
  - `_FakePaths extends PathProviderPlatform`: `getTemporaryPath()` → `setUp`에서 만든 `Directory.systemTemp.createTempSync()` 경로.
  - `setUp`에서 `FileSelectorPlatform.instance = ...; PathProviderPlatform.instance = ...;`, `tearDown`에서 임시 폴더 삭제.

```dart
test('고른 파일을 임시 폴더로 복사하고 원래 이름을 돌려준다', () async {
  selector.queue.add(XFile.fromData(utf8.encode('{"a":1}'), name: 'beanprofile-backup-x.json'));
  final f = await SharePlusBackupService().pickBackupFile();
  expect(f!.name, 'beanprofile-backup-x.json');
  expect(f.path, '${tmp.path}${Platform.pathSeparator}picked-backup.json'); // 경로 구분자는 구현이 '/'면 그대로 맞춘다
  expect(await File(f.path).readAsString(), '{"a":1}');
});

test('선택 창을 닫으면 null이고 파일을 만들지 않는다', () async {
  selector.queue.add(null);
  expect(await SharePlusBackupService().pickBackupFile(), isNull);
  expect(tmp.listSync(), isEmpty);
});

test('두 번 고르면 두 번째 파일 내용이 남는다', () async {
  selector.queue..add(XFile.fromData(utf8.encode('first-longer'), name: 'a.json'))
                ..add(XFile.fromData(utf8.encode('second'), name: 'b.json'));
  final s = SharePlusBackupService();
  await s.pickBackupFile();
  final second = await s.pickBackupFile();
  expect(await File(second!.path).readAsString(), 'second');
});

test('파일 형식 필터 없이 선택 창을 연다', () async {
  selector.queue.add(null);
  await SharePlusBackupService().pickBackupFile();
  expect(selector.lastGroups == null || selector.lastGroups!.isEmpty, isTrue);
});
```

  경로 단언은 구현이 만드는 문자열(`'${dir.path}/picked-backup.json'`)에 맞춘다 — 핵심은 **임시 폴더 안**이고 **문서 폴더가 아니라는 것**이다. `PathProviderPlatform` 가짜의 `getApplicationDocumentsPath()`는 다른 폴더를 돌려주게 하고, 그 폴더가 비어 있음도 단언한다.

- [ ] **Step 3: 실행** — `flutter test test/unit/backup_service_pick_test.dart`. 기대: 4개 PASS(구현이 이미 있음). 실패하면 구현을 설계 §4대로 고친다.

- [ ] **Step 4: 변이 확인** — 하나씩 바꾸고 실행, 되돌린다.
  - `if (picked == null) return null;` 삭제 → "닫으면 null" 빨강.
  - `writeAsBytes`를 `FileMode.append`로 → "두 번 고르면" 빨강.
  - `openFile(acceptedTypeGroups: [XTypeGroup(extensions: ['json'])])` → "필터 없이" 빨강.
  - `getTemporaryDirectory()` → `getApplicationDocumentsDirectory()` → 경로 단언 빨강.

- [ ] **Step 5: 커밋**

```bash
git add pubspec.yaml pubspec.lock lib/services/backup_service.dart test/unit/backup_service_pick_test.dart
git commit -m "feat(backup): pick an Android backup file from anywhere on the device"
```

---

### Task 2: 설정 화면 가져오기 흐름 테스트 보강

**Files:**
- Modify (검토, 필요 시 수정): `lib/features/settings/settings_screen.dart:120-215`
- Modify: `test/helpers.dart` (`FakeBackupService`)
- Modify: `test/widget/settings_screen_test.dart` (그룹 "Android — 기기의 다른 위치에서 백업 고르기")

**Interfaces:**
- Consumes: `BackupService.canPickFile: bool`, `BackupService.pickBackupFile(): Future<BackupFile?>` (Task 1과 같은 seam)
- Produces: `FakeBackupService({..., bool canPickFile = false, BackupFile? pickResult, bool throwOnPick = false})`, 카운터 `pickCalls`, `readCalls`

- [ ] **Step 1: 가짜 보강** — `FakeBackupService`에 `throwOnPick`(true면 `pickBackupFile`이 `pickCalls++` 후 `Exception('picker')` throw).

- [ ] **Step 2: 테스트 3개 추가** (기존 4개 옆, 같은 `picked`·`restore` 픽스처 사용)

```dart
testWidgets('파일 선택 창이 실패하면 안내하고 아무것도 바꾸지 않는다', (t) async {
  // canPickFile: true, throwOnPick: true, 기존 원두 '기존'
  // 데이터 가져오기 탭 → pumpAndSettle
  expect(fake.pickCalls, 1);
  expect(find.textContaining('파일을 열 수 없어요'), findsOneWidget);
  expect(find.text('복원'), findsNothing);
  expect(fake.readCalls, 0);
  expect((await repo.getTasteSnapshot()).beans.map((b) => b.name), ['기존']);
});

testWidgets('선택 창으로 고른 뒤 확인을 취소하면 아무것도 바뀌지 않는다', (t) async {
  // canPickFile: true, pickResult: picked, 기존 원두 '기존'
  // 데이터 가져오기 → 다이얼로그의 '취소' 탭
  expect(fake.pickCalls, 1);
  expect(fake.readCalls, 0);
  expect((await repo.getTasteSnapshot()).beans.map((b) => b.name), ['기존']);
});

testWidgets('선택 창에서 백업이 아닌 파일을 고르면 기존 데이터가 남는다', (t) async {
  // canPickFile: true, pickResult: picked, throwOnRead: true, 기존 원두 '기존'
  // 데이터 가져오기 → '복원' 탭
  expect(find.textContaining('백업 파일을 읽을 수 없어요'), findsOneWidget);
  expect((await repo.getTasteSnapshot()).beans.map((b) => b.name), ['기존']);
});
```

  기존 "iOS에는 파일 선택 창 항목이 없다"에 **빈 목록 + `canPickFile: false`면 기존 스낵 `가져올 백업 파일이 없어요`가 뜨고 `pickCalls == 0`** 단언을 별도 테스트로 둔다(이미 M5 테스트가 스낵을 보지만 `pickCalls`는 안 본다).

- [ ] **Step 3: 실행** — `flutter test test/widget/settings_screen_test.dart --concurrency=1 -r expanded`. 기대: 전부 PASS.

- [ ] **Step 4: 변이 확인** — 하나씩, 각자 **자기** 테스트가 빨개지는지 기록하고 되돌린다.

| 변이 (`settings_screen.dart`) | 빨개져야 할 테스트 |
|---|---|
| `files.isEmpty ? const _PickFromDevice() : ...` → 항상 시트 | 앱 폴더에 백업이 없으면 바로 파일 선택 창을 연다 |
| `if (files.isEmpty && !service.canPickFile)`의 `&& !service.canPickFile` 삭제 | 같은 테스트 |
| `_FileSheet`의 `if (canPickFile)` → `if (true)` | iOS에는 파일 선택 창 항목이 없다 |
| 선택 창 `try/catch` 제거 | 파일 선택 창이 실패하면 안내하고… |
| `if (picked == null \|\| ...) return;`의 `picked == null` 삭제 | 파일 선택 창을 닫으면 아무것도 바뀌지 않는다 |

  하나라도 초록이면 테스트를 고친다(가드가 다른 가드에 가려진 것 — 프로젝트에 두 번 있었다).

- [ ] **Step 5: 전체 확인** — `flutter analyze`(0 issues) · `flutter test --concurrency=1`(전부 PASS) · `flutter test test/unit/ocr_corpus_test.dart`(베이스라인 무변화).

- [ ] **Step 6: 커밋**

```bash
git add lib/features/settings/settings_screen.dart test/helpers.dart test/widget/settings_screen_test.dart
git commit -m "feat(settings): offer the device file picker when importing a backup on Android"
```

---

### Task 3: 에뮬레이터 실측 (코드 변경 없음)

호스트 테스트는 SAF·`content://`·실제 임시 폴더를 못 본다. 재설치 상황을 에뮬레이터에서 재현한다. **폰에 설치하지 않는다.**

- [ ] **Step 1: 에뮬레이터 기동** — `"$LOCALAPPDATA/Android/Sdk/emulator/emulator.exe" -avd flutter_emulator`(백그라운드). `adb wait-for-device`, `adb shell getprop sys.boot_completed` = `1`.

- [ ] **Step 2: 백업 파일 확인** — `MSYS_NO_PATHCONV=1 adb shell ls -l /sdcard/Download/`에 `beanprofile-backup-20261130-014557.json`(사용자 백업, 원두 3개)이 있어야 한다. 없으면 `MSYS_NO_PATHCONV=1 adb push "C:/Users/hyunw/AppData/Local/Temp/beanprofile-backup-20261130-014557.json" /sdcard/Download/`. 비백업 파일도 하나 둔다: `adb shell 'echo hello > /sdcard/Download/not-a-backup.json'`.

- [ ] **Step 3: 빌드·설치·데이터 비우기** — `flutter build apk --debug` → `adb install -r build/app/outputs/flutter-apk/app-debug.apk` → `adb shell pm clear com.hyunwook.beanprofile`(재설치 직후 상태).

- [ ] **Step 4: 비백업 파일 먼저** — 앱 실행 → 원두 1개 수동 추가(이름 `실측`) → 설정 → 데이터 가져오기 → 선택 창이 **바로** 뜨는지 → `not-a-backup.json` → 복원 → 스낵 `백업 파일을 읽을 수 없어요` → 원두 탭에 `실측`이 남았는지. 화면은 `adb exec-out screencap -p > build/shot-N.png`로 확인, 조작은 `adb shell uiautomator dump` 좌표 + `adb shell input tap`.

- [ ] **Step 5: 진짜 백업** — 데이터 가져오기 → 앱 폴더가 비었으므로 선택 창이 바로 뜸 → 다운로드에서 백업 선택 → 복원 → 스낵 `복원했어요 · 원두 3개` → 원두 탭 3개, 사진 있는 원두의 사진 표시.

- [ ] **Step 6: 목록 경로** — 설정 → 내보내기(공유 시트는 뒤로가기로 닫음 — 파일은 문서 폴더에 남음) → 데이터 가져오기 → 시트에 내보낸 파일 + `기기에서 파일 찾기` 둘 다 보이는지.

- [ ] **Step 7: 정리** — `adb shell rm /sdcard/Download/not-a-backup.json`, 스크린샷은 `build/`(gitignore)에만, `adb emu kill`. 결과(통과/실패, 스낵 문구, 원두 수)를 설계 §6 아래에 "실측 (날짜)" 한 문단으로 기록 — Task 4에서 함께 커밋.

실패하면 멈추고 `superpowers:systematic-debugging`으로 원인부터 찾는다(예: SAF가 돌려준 `XFile.readAsBytes` 실패, 임시 폴더 권한).

---

### Task 4: 문서 갱신

**Files:**
- Modify: `docs/deployment.md` (154행 근처 §3-4 · 259행 근처 §6-A)
- Modify: `docs/plans/android-play-release-design.md:196`
- Modify: `docs/plans/android-backup-import-design.md` (상태 · §6 실측 문단)
- Modify: `CLAUDE.md` (Deployment constraints · Status)

- [ ] **Step 1: `deployment.md`**
  - 154행: "Android에선 백업으로도 되돌릴 수 없다" → "마지막으로 내보낸 백업까지만 되돌릴 수 있다(가져오기 → `기기에서 파일 찾기`)". "앱을 지우지 말고 멈춘다"는 유지.
  - 259행: "재설치 뒤 백업 복원이 지금은 불가능하다 … 후속 작업이다" 문장을 교체 — 재설치 뒤 가져오기의 `기기에서 파일 찾기`로 앱 밖 백업을 복원할 수 있다. 앱 문서 폴더의 내보내기 원본은 앱과 함께 지워지므로, 내보낸 파일은 **공유 시트로 Drive나 카톡 "나에게 보내기"에 보관**해야 한다.
  - §6-A에 절차 한 블록: **APK 업데이트 전: 설정 → 내보내기 → Drive/카톡에 보관. 사고 시: 재설치 → 설정 → 데이터 가져오기 → 선택 창에서 그 파일 → 복원.**
- [ ] **Step 2: `android-play-release-design.md:196`** — 항목 앞에 `~~…~~` 대신 "**완료(2026-12-15, `android-backup-import-design.md`)** —"를 붙인다.
- [ ] **Step 3: `CLAUDE.md`** — Deployment constraints의 "a JSON backup cannot be restored on Android after a reinstall today (import only sees the app's own documents folder, which uninstall deletes)"를 "a JSON backup restores only what was last exported and kept outside the app (Drive/KakaoTalk) — import's `기기에서 파일 찾기` picks it after a reinstall"로 교체. Status 끝에 한 문장: Android 백업 가져오기 DONE(코드) + 설계/계획 경로 + 결정 요약(SAF 선택 창, 필터 없음, `file_selector_android`만, 임시 폴더 복사).
- [ ] **Step 4: 설계 문서** — 상태 줄에 "구현 완료(코드)", §6 아래 Task 3 실측 문단.
- [ ] **Step 5: 확인** — `grep -n "복원이 지금은 불가능\|cannot be restored on Android" docs/deployment.md CLAUDE.md` 결과 없음.
- [ ] **Step 6: 커밋**

```bash
git add docs/deployment.md docs/plans/android-play-release-design.md docs/plans/android-backup-import-design.md docs/plans/android-backup-import-plan.md CLAUDE.md
git commit -m "docs: restore Android backups picked from outside the app"
```

---

## 범위 밖 (설계 §8)

자동 백업 · "기기에 저장"(B안) · 병합 가져오기 · 확인 다이얼로그 내용 미리 보기 · 고아 사진 정리. 릴리스 태그(`v1.0.9`)는 사용자가 요청할 때.
