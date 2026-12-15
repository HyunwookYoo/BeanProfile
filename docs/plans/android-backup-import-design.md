# 📂 BeanProfile — Android 백업 가져오기(기기의 파일 고르기) 설계

| 항목 | 내용 |
|---|---|
| 작성일 | 2026-12-15 |
| 상태 | 설계 승인(브레인스토밍 2026-12-15) → 구현 계획 [`android-backup-import-plan.md`](./android-backup-import-plan.md) → **구현 완료(코드, 2026-12-15)** — 에뮬레이터 실측 통과 |
| 계기 | 사용자 — 아이폰 백업(`beanprofile-backup-20261130-014557.json`)을 Android 폰에 넣으려 했으나 넣을 경로가 없음 |
| 상위 문서 | [`milestone-5-design.md`](./milestone-5-design.md)(백업 원설계) · [`deployment.md`](../deployment.md) §6-A · [`android-play-release-design.md`](./android-play-release-design.md) §7(후속 항목) |
| 영향 범위 | `BackupService` seam · 설정 화면 가져오기 흐름 · `pubspec.yaml`(Android 전용 플러그인 1개) · 위젯 테스트 · 배포 문서. **DB·백업 포맷·iOS 무수정** |

---

## 1. 문제

백업 가져오기는 **앱 자신의 문서 폴더 최상위 `.json`만** 본다(M5 결정). iOS는 `UIFileSharingEnabled`로 그 폴더가 Files 앱에 노출돼 사용자가 파일을 넣을 수 있다. Android는 그 폴더가 앱 전용 저장소라 **사용자가 파일을 넣을 방법이 없고**, 앱을 지우면 폴더째 사라진다.

그래서 지금 Android에서 가져오기는 "이 앱이 직접 내보낸 파일로 되돌리기"로만 동작한다. 사용자의 두 목적이 둘 다 막힌다.

1. **아이폰 → Android 이전(1회).** 아이폰에서 내보낸 JSON을 Android 앱이 읽을 수 없다.
2. **APK 직접 설치 업데이트 중 사고 대비.** 정상 업데이트(같은 키 · 높은 versionCode)는 데이터를 그대로 둔다(2026-10-07 에뮬레이터 실측). 위험은 예외 상황이다 — 설치 거부 뒤 지우고 재설치, 폰 교체, 초기화, 실수로 삭제. 이 경우들에서 복원하려면 백업이 **앱 밖**에 있어야 하고, 재설치한 앱이 **그 파일을 고를 수** 있어야 한다.

두 목적의 핵심은 같다: **Android에서 앱 밖의 백업 파일을 골라 복원한다.**

## 2. 결정

| 결정 | 내용 | 근거 |
|---|---|---|
| 백업 시점 | **수동** — 업데이트 전에 사용자가 내보내기를 누른다 | 사용자 답(2026-12-15). 자동·주기 백업은 만들지 않는다 |
| 가져오기 | Android에 **시스템 파일 선택 창**(SAF `ACTION_OPEN_DOCUMENT`) 추가 | 다운로드 폴더 · 카톡 받은 파일 · Google Drive 모두 한 창에서 고른다. 재설치 뒤에도 권한 없이 읽힌다 |
| 내보내기 | **무변경** — 공유 시트 | Drive에 저장하면 기기 밖에 남아 폰 교체·초기화까지 견딘다. 카톡 "나에게 보내기"는 보조 — 받은 파일은 보관 기간이 지나면 사라질 수 있고, 선택 창에 보이려면 먼저 기기에 저장해야 한다(최종 리뷰 반영) |
| 의존성 | `file_selector_android` + `file_selector_platform_interface`만 | 앱용 `file_selector`는 iOS 구현(`file_selector_ios`)을 끌고 온다. M5가 `file_picker`를 피한 이유(iOS CI 위험)를 그대로 지킨다 |
| 파일 형식 필터 | **걸지 않는다** | 카톡·Drive가 JSON에 붙이는 MIME이 제각각(`application/octet-stream`·`text/plain` 등)이라 필터가 백업을 숨길 수 있다. 판별은 디코드가 한다 |
| 가져오기 방식 | **전체 교체 유지**(M5) | 이전은 빈 Android에 받고, 사고 복구는 통째 되돌리기다. 병합은 필요 없다 |

**기각한 대안.**

- **B. Android 내보내기에 "기기에 저장"(다운로드 폴더 직접 저장).** `file_selector_android` 0.5.2+11에는 저장 위치 선택(`getSaveLocation`)이 없다(실측 — `openFile`·`openFiles`·`getDirectoryPath`뿐). Kotlin 채널이나 플러그인이 더 필요하고, 폰 안에만 남아 폰 교체·초기화엔 도움이 안 된다. A를 써 보고 공유 시트가 불편하면 덧붙인다.
- **C. "BeanProfile로 열기"(인텐트 수신).** 네이티브 코드가 더 필요하고 기기마다 JSON 연결이 들쭉날쭉하다.
- **다운로드 폴더에 쓰고 거기서 읽기(MediaStore).** Android 10+는 재설치한 앱이 예전 설치가 쓴 파일을 권한 없이 못 읽는다 — 결국 선택 창이 필요해진다.

## 3. 흐름

설정 → **가져오기**:

```
listBackups()  (앱 문서 폴더)
 ├─ 비었고 canPickFile=false (iOS)  → 스낵 "가져올 백업 파일이 없어요 — Files 앱…"   (기존)
 ├─ 비었고 canPickFile=true (Android) → 시스템 파일 선택 창을 바로 연다
 └─ 있음 → 목록 시트 (+ Android면 맨 아래 "기기에서 파일 찾기")
              ├─ 목록 파일 선택        → 그 파일
              └─ "기기에서 파일 찾기"  → 시스템 파일 선택 창
선택 창: 취소 → 아무 일 없음 / 고름 → 임시 폴더로 복사한 BackupFile
→ 전체 교체 확인 다이얼로그 (기존) → readBackup → replaceAll → "복원했어요 · 원두 N개" (기존)
```

- 재설치 직후는 목록이 비어 있으므로 선택 창이 바로 뜬다 — 한 번의 탭이 줄어든다.
- 목록에 남는 파일은 이 설치에서 직접 내보낸 것뿐이다(선택 창에서 고른 파일은 문서 폴더로 들이지 않는다 — §4).
- **iOS 흐름은 바뀌지 않는다.**

## 4. 구성

**`BackupService`(seam) 추가 멤버**

```dart
/// 시스템 파일 선택 창으로 기기 어디서든 백업을 고를 수 있는지. Android만.
bool get canPickFile;

/// 시스템 파일 선택 창에서 고른 파일을 임시 폴더로 복사해 돌려준다. 닫으면 null.
Future<BackupFile?> pickBackupFile();
```

- `SharePlusBackupService`: `canPickFile => Platform.isAndroid`. `pickBackupFile`은 `FileSelectorPlatform.instance.openFile()`(필터 없음) → 바이트를 `getTemporaryDirectory()/picked-backup.json`에 쓴다 → `BackupFile(path, name: 원래 파일명, modified: now)`.
- **임시 폴더로 복사하는 이유:** SAF가 주는 건 `content://` URI라 기존 `readBackup(BackupFile)`(파일 경로 입력)을 그대로 쓰려면 실파일이 필요하다. 문서 폴더가 아닌 임시 폴더라 백업이 아닌 파일을 골라도 다음 목록에 남지 않는다. 같은 이름으로 덮어쓰므로 쌓이지 않는다.
- `FakeBackupService`(테스트): `canPickFile`·`pickResult`·`pickCalls`.
- 설정 화면: 시트의 두 종류 선택(목록 파일 vs 선택 창)을 사적 표시 클래스 `_PickFromDevice`로 구분한다.

## 5. 오류 처리

| 상황 | 결과 | 데이터 |
|---|---|---|
| 선택 창 취소 | 아무 일 없음(다이얼로그도 안 뜸) | 그대로 |
| 선택 창 자체 실패(예외) | 스낵 "파일을 열 수 없어요: …" | 그대로 |
| 백업이 아닌 파일 · 깨진 JSON · 다른 `schemaVersion` | 확인 뒤 스낵 "백업 파일을 읽을 수 없어요: …"(기존 경로) | **그대로** — `readBackup`이 끝나야 `replaceAll`이 돈다 |

마지막 줄의 "그대로"는 기존 구조의 성질이다(디코드 → 사진 기록 → 교체 순). 디코드 실패 때 사진도 안 쓰인다. 사진 기록 뒤 `replaceAll` 실패 시 고아 사진이 남는 건 M5부터 있던 동작이고 이번 범위 밖이다.

## 6. 검증

**위젯 테스트** (`test/widget/settings_screen_test.dart`, 그룹 "Android — 기기의 다른 위치에서 백업 고르기"):

1. 앱 폴더가 비면 선택 창을 바로 열고, 고른 파일로 확인 → 복원한다.
2. 목록 시트에 "기기에서 파일 찾기"가 있고, 누르면 선택 창으로 고른 파일을 복원한다.
3. 선택 창을 닫으면 다이얼로그도 복원도 없다.
4. 선택 창이 예외를 던지면 안내 스낵이 뜨고 복원하지 않는다.
5. (비회귀) `canPickFile=false`면 시트에 "기기에서 파일 찾기"가 없고, 빈 목록이면 기존 스낵이 뜬다.

**가드 지워보기(변이):** 빈 목록 → 선택 창 분기, 시트 타일, 취소 null 가드, 예외 catch를 하나씩 지우고 각자 자기 테스트가 빨개지는지 확인한다(이 프로젝트의 "지워도 초록" 사례 2건 — `CLAUDE.md` Status).

**에뮬레이터 실측**(폰엔 설치하지 않는다): 백업 JSON을 에뮬레이터 `/sdcard/Download/`에 두고, 앱 데이터를 지운 상태(재설치 상황 재현)에서 가져오기 → 선택 창이 바로 뜨는지 → 파일 선택 → 확인 → 원두 수가 백업과 같은지. 백업이 아닌 파일을 골랐을 때 기존 데이터가 남는지도 본다. 끝나면 에뮬레이터를 끈다.

**`flutter analyze` 0 · 전체 테스트 초록 · 코퍼스 게이트 무변화.**

**실측 (2026-12-15, Android 에뮬레이터 · `pm clear`로 재설치 상태 재현).** 가져오기가 시스템 파일 선택 창을 바로 열었고, 다운로드 폴더의 `.json` 두 개가 필터 없이 다 보였다. 실제 백업(9 MB, 사진 포함) → `복원했어요 · 원두 3개`, 원두 3개가 사진·시음과 함께 복원. `not-a-backup.json`(`hello`) → `백업 파일을 읽을 수 없어요: FormatException…`, 원두 3개 유지. 내보내기 뒤 가져오기 → 시트에 내보낸 파일과 `기기에서 파일 찾기`가 함께 보임. 선택 창으로 고른 파일은 목록에 나타나지 않음. 공유 시트에 Drive가 뜸.

**구현하며 확인한 사실.** `file_selector_android`는 고른 문서를 **자기 캐시에 먼저 복사한 경로**를 주고(`FileUtils.getPathFromCopyOfFileFromUri`), 읽기가 실패하면 `Exception("Failed to read file: <uri>")`로 완료돼 `파일을 열 수 없어요` 스낵이 된다 — `null`은 사용자가 창을 닫았을 때뿐이다(`FileSelectorApiImpl.java` `onResult`; 최종 리뷰가 정정). 복사와 바이트 읽기가 액티비티 결과 콜백(메인 스레드)에서 일어나므로, 기기에 캐시되지 않은 Drive 파일을 고르면 내려받는 동안 앱이 멈출 수 있다 — 에뮬레이터 실측은 다운로드 폴더만 했고 Drive·release 빌드는 온디바이스 확인 대상이다.

## 7. 문서 갱신

- `docs/deployment.md` §3-4(154행 근처)·§6-A(259행 근처): "Android에서는 재설치 뒤 백업 복원이 지금은 불가능하다" → 가능하다로 바꾸고 절차를 적는다: **업데이트 전 내보내기 → Drive나 카톡 "나에게 보내기"로 보관 → 사고 시 재설치 후 가져오기 → "기기에서 파일 찾기".** 단 "설치가 거부되면 앱을 지우지 말고 멈춘다"는 그대로 둔다 — 백업은 마지막 수단이고, 마지막 내보내기 이후 기록은 잃는다.
- `CLAUDE.md` Deployment constraints의 "a JSON backup cannot be restored on Android after a reinstall today" 문장을 고치고, Status에 이 작업을 한 줄로 기록한다.
- `android-play-release-design.md` §7 후속 항목 "Android 가져오기 경로"를 완료로 표시한다.

## 8. 범위 밖

- 자동·주기 백업
- Android "기기에 저장"(B안)
- 병합 가져오기
- 확인 다이얼로그에 백업 내용(원두 수·내보낸 날짜) 미리 보이기
- 고아 사진 정리(M5 기존 동작)
