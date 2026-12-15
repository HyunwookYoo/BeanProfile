import 'dart:convert';
import 'dart:io';

import 'package:beanprofile/services/backup_service.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// 시스템 파일 선택 창 가짜 — 큐에서 다음 결과를 돌려주고 받은 필터를 기록한다.
/// 실제 `file_selector_android`처럼 `XFile.fromData(bytes, path:)`를 돌려준다 —
/// io `XFile.name`은 `name:` 인자를 무시하고 `path`의 마지막 조각을 쓴다.
class _FakeSelector extends FileSelectorPlatform with MockPlatformInterfaceMixin {
  final queue = <XFile?>[];
  List<XTypeGroup>? lastGroups;

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async {
    lastGroups = acceptedTypeGroups;
    return queue.removeAt(0);
  }
}

class _FakePaths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _FakePaths(this.temp, this.docs);
  final Directory temp;
  final Directory docs;

  @override
  Future<String?> getTemporaryPath() async => temp.path;

  @override
  Future<String?> getApplicationDocumentsPath() async => docs.path;
}

void main() {
  late Directory root;
  late Directory tmp;
  late Directory docs;
  late _FakeSelector selector;

  setUp(() {
    root = Directory.systemTemp.createTempSync('pick_test');
    tmp = Directory('${root.path}/tmp')..createSync();
    docs = Directory('${root.path}/docs')..createSync();
    selector = _FakeSelector();
    FileSelectorPlatform.instance = selector;
    PathProviderPlatform.instance = _FakePaths(tmp, docs);
  });

  tearDown(() => root.deleteSync(recursive: true));

  // 플러그인은 고른 문서를 자기 캐시에 복사한 경로를 준다(FileUtils.getPathFromCopyOfFileFromUri).
  XFile pickedFile(String body, String name) =>
      XFile.fromData(utf8.encode(body), path: '${root.path}${Platform.pathSeparator}$name');

  test('고른 파일을 임시 폴더로 복사하고 원래 이름을 돌려준다', () async {
    selector.queue.add(pickedFile('{"a":1}', 'beanprofile-backup-x.json'));

    final f = await SharePlusBackupService().pickBackupFile();

    expect(f!.name, 'beanprofile-backup-x.json');
    expect(File(f.path).parent.absolute.path, tmp.absolute.path);
    expect(await File(f.path).readAsString(), '{"a":1}');
    expect(docs.listSync(), isEmpty, reason: '문서 폴더(가져오기 목록)에 들이지 않는다');
  });

  test('선택 창을 닫으면 null이고 파일을 만들지 않는다', () async {
    selector.queue.add(null);

    expect(await SharePlusBackupService().pickBackupFile(), isNull);
    expect(tmp.listSync(), isEmpty);
  });

  test('두 번 고르면 두 번째 파일 내용이 남는다', () async {
    selector.queue
      ..add(pickedFile('first-longer', 'a.json'))
      ..add(pickedFile('second', 'b.json'));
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
}
