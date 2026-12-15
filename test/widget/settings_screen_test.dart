import 'package:beanprofile/data/models.dart';
import 'package:beanprofile/features/settings/settings_screen.dart';
import 'package:beanprofile/services/backup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import '../helpers.dart';

void main() {
  testWidgets('버전은 빌드에 주입된 값을 표시한다', (t) async {
    final db = testDatabase();
    addTearDown(db.close);
    await t.pumpWidget(wrapApp(const SettingsScreen(), db: db, backup: FakeBackupService()));

    // 테스트는 --dart-define 없이 돌므로 폴백이 보여야 한다. 태그 문자열을
    // 상수/위젯에 하드코딩하면(릴리스마다 손으로 올려야 해서 v0.6.1~v0.6.12를
    // 놓쳤던 원인) 이 기대가 깨진다.
    expect(kAppVersion, 'dev');
    expect(find.text('dev'), findsOneWidget);
  });

  testWidgets('내보내기 탭 → 서비스가 호출된다', (t) async {
    final db = testDatabase();
    addTearDown(db.close);
    final fake = FakeBackupService();
    await t.pumpWidget(wrapApp(const SettingsScreen(), db: db, backup: fake));

    await t.tap(find.text('데이터 내보내기'));
    await t.pumpAndSettle();

    expect(fake.exportCalls, 1);
  });

  testWidgets('가져오기 → 파일 선택 → 확인 → replaceAll로 교체', (t) async {
    final db = testDatabase();
    addTearDown(db.close);
    final repo = testRepository(db);
    await repo.createBean(sampleSingle(name: '기존'));

    final restore = TasteSnapshot(
      beans: [beanRow(id: 99, name: '복원됨')],
      components: [compRow(id: 5, beanId: 99, country: 'Kenya')],
      tastings: const [],
    );
    final fake = FakeBackupService(
      backups: [BackupFile(path: '/b/x.json', name: 'x.json', modified: DateTime(2026, 7, 22))],
      readResult: restore,
    );
    await t.pumpWidget(wrapApp(const SettingsScreen(), db: db, backup: fake));

    await t.tap(find.text('데이터 가져오기'));
    await t.pumpAndSettle();
    await t.tap(find.text('x.json')); // 파일 시트 항목
    await t.pumpAndSettle();
    await t.tap(find.text('복원')); // 확인 다이얼로그
    await t.pumpAndSettle();

    final after = await repo.getTasteSnapshot();
    expect(after.beans.map((b) => b.name), ['복원됨']);
  });

  testWidgets('백업 파일이 없으면 안내한다', (t) async {
    final db = testDatabase();
    addTearDown(db.close);
    final fake = FakeBackupService(backups: const []);
    await t.pumpWidget(wrapApp(const SettingsScreen(), db: db, backup: fake));

    await t.tap(find.text('데이터 가져오기'));
    await t.pumpAndSettle();

    expect(find.textContaining('가져올 백업 파일이 없어요'), findsOneWidget);
  });

  testWidgets('가져오기 → 파일 선택 → 취소하면 기존 데이터가 보존된다', (t) async {
    final db = testDatabase();
    addTearDown(db.close);
    final repo = testRepository(db);
    await repo.createBean(sampleSingle(name: '기존'));

    final other = TasteSnapshot(
      beans: [beanRow(id: 99, name: '다른것')],
      components: [compRow(id: 5, beanId: 99, country: 'Kenya')],
      tastings: const [],
    );
    final fake = FakeBackupService(
      backups: [BackupFile(path: '/b/x.json', name: 'x.json', modified: DateTime(2026, 7, 22))],
      readResult: other,
    );
    await t.pumpWidget(wrapApp(const SettingsScreen(), db: db, backup: fake));

    await t.tap(find.text('데이터 가져오기'));
    await t.pumpAndSettle();
    await t.tap(find.text('x.json')); // 파일 시트 항목
    await t.pumpAndSettle();
    await t.tap(find.text('취소')); // 확인 다이얼로그
    await t.pumpAndSettle();

    expect((await repo.getTasteSnapshot()).beans.map((b) => b.name), ['기존']);
  });

  testWidgets('가져오기 → 파일 읽기 실패하면 에러를 안내하고 기존 데이터가 보존된다', (t) async {
    final db = testDatabase();
    addTearDown(db.close);
    final repo = testRepository(db);
    await repo.createBean(sampleSingle(name: '기존'));

    final fake = FakeBackupService(
      backups: [BackupFile(path: '/b/x.json', name: 'x.json', modified: DateTime(2026, 7, 22))],
      throwOnRead: true,
    );
    await t.pumpWidget(wrapApp(const SettingsScreen(), db: db, backup: fake));

    await t.tap(find.text('데이터 가져오기'));
    await t.pumpAndSettle();
    await t.tap(find.text('x.json')); // 파일 시트 항목
    await t.pumpAndSettle();
    await t.tap(find.text('복원')); // 확인 다이얼로그
    await t.pumpAndSettle();

    expect(find.textContaining('백업 파일을 읽을 수 없어요'), findsOneWidget);
    expect((await repo.getTasteSnapshot()).beans.map((b) => b.name), ['기존']);
  });

  group('Android — 기기의 다른 위치에서 백업 고르기', () {
    // Android는 문서 폴더가 앱 내부라 사용자가 파일을 넣을 수 없다. 그래서 시스템
    // 파일 선택 창으로 다운로드 폴더 등에 있는 백업을 고른다.
    final picked = BackupFile(
      path: '/cache/picked.json',
      name: 'beanprofile-backup.json',
      modified: DateTime(2026, 11, 30),
    );
    final restore = TasteSnapshot(
      beans: [beanRow(id: 99, name: '복원됨')],
      components: [compRow(id: 5, beanId: 99, country: 'Kenya')],
      tastings: const [],
    );

    testWidgets('앱 폴더에 백업이 없으면 바로 파일 선택 창을 연다', (t) async {
      final db = testDatabase();
      addTearDown(db.close);
      final repo = testRepository(db);
      await repo.createBean(sampleSingle(name: '기존'));
      final fake = FakeBackupService(
        canPickFile: true,
        pickResult: picked,
        readResult: restore,
      );
      await t.pumpWidget(wrapApp(const SettingsScreen(), db: db, backup: fake));

      await t.tap(find.text('데이터 가져오기'));
      await t.pumpAndSettle();
      expect(fake.pickCalls, 1);
      expect(find.textContaining('가져올 백업 파일이 없어요'), findsNothing);
      await t.tap(find.text('복원')); // 확인 다이얼로그
      await t.pumpAndSettle();

      final after = await repo.getTasteSnapshot();
      expect(after.beans.map((b) => b.name), ['복원됨']);
    });

    testWidgets('앱 폴더에 백업이 있으면 목록 아래에서 파일 선택 창을 고를 수 있다', (t) async {
      final db = testDatabase();
      addTearDown(db.close);
      final repo = testRepository(db);
      final fake = FakeBackupService(
        backups: [BackupFile(path: '/b/x.json', name: 'x.json', modified: DateTime(2026, 7, 22))],
        canPickFile: true,
        pickResult: picked,
        readResult: restore,
      );
      await t.pumpWidget(wrapApp(const SettingsScreen(), db: db, backup: fake));

      await t.tap(find.text('데이터 가져오기'));
      await t.pumpAndSettle();
      expect(fake.pickCalls, 0);
      await t.tap(find.text('기기에서 파일 찾기'));
      await t.pumpAndSettle();
      expect(fake.pickCalls, 1);
      await t.tap(find.text('복원'));
      await t.pumpAndSettle();

      expect((await repo.getTasteSnapshot()).beans.map((b) => b.name), ['복원됨']);
    });

    testWidgets('파일 선택 창을 닫으면 아무것도 바뀌지 않는다', (t) async {
      final db = testDatabase();
      addTearDown(db.close);
      final repo = testRepository(db);
      await repo.createBean(sampleSingle(name: '기존'));
      final fake = FakeBackupService(canPickFile: true, readResult: restore);
      await t.pumpWidget(wrapApp(const SettingsScreen(), db: db, backup: fake));

      await t.tap(find.text('데이터 가져오기'));
      await t.pumpAndSettle();

      expect(fake.pickCalls, 1);
      expect(find.text('복원'), findsNothing);
      expect(fake.readCalls, 0);
      expect((await repo.getTasteSnapshot()).beans.map((b) => b.name), ['기존']);
    });

    testWidgets('iOS에는 파일 선택 창 항목이 없다', (t) async {
      final db = testDatabase();
      addTearDown(db.close);
      final fake = FakeBackupService(
        backups: [BackupFile(path: '/b/x.json', name: 'x.json', modified: DateTime(2026, 7, 22))],
      );
      await t.pumpWidget(wrapApp(const SettingsScreen(), db: db, backup: fake));

      await t.tap(find.text('데이터 가져오기'));
      await t.pumpAndSettle();

      expect(find.text('x.json'), findsOneWidget);
      expect(find.text('기기에서 파일 찾기'), findsNothing);
    });

    testWidgets('iOS에서 앱 폴더가 비면 선택 창 없이 안내만 한다', (t) async {
      final db = testDatabase();
      addTearDown(db.close);
      final fake = FakeBackupService();
      await t.pumpWidget(wrapApp(const SettingsScreen(), db: db, backup: fake));

      await t.tap(find.text('데이터 가져오기'));
      await t.pumpAndSettle();

      expect(find.textContaining('가져올 백업 파일이 없어요'), findsOneWidget);
      expect(fake.pickCalls, 0);
    });

    testWidgets('파일 선택 창이 실패하면 안내하고 아무것도 바꾸지 않는다', (t) async {
      final db = testDatabase();
      addTearDown(db.close);
      final repo = testRepository(db);
      await repo.createBean(sampleSingle(name: '기존'));
      final fake = FakeBackupService(canPickFile: true, throwOnPick: true, readResult: restore);
      await t.pumpWidget(wrapApp(const SettingsScreen(), db: db, backup: fake));

      await t.tap(find.text('데이터 가져오기'));
      await t.pumpAndSettle();

      expect(fake.pickCalls, 1);
      expect(find.textContaining('파일을 열 수 없어요'), findsOneWidget);
      expect(find.text('복원'), findsNothing);
      expect(fake.readCalls, 0);
      expect((await repo.getTasteSnapshot()).beans.map((b) => b.name), ['기존']);
    });

    testWidgets('선택 창으로 고른 뒤 확인을 취소하면 아무것도 바뀌지 않는다', (t) async {
      final db = testDatabase();
      addTearDown(db.close);
      final repo = testRepository(db);
      await repo.createBean(sampleSingle(name: '기존'));
      final fake = FakeBackupService(canPickFile: true, pickResult: picked, readResult: restore);
      await t.pumpWidget(wrapApp(const SettingsScreen(), db: db, backup: fake));

      await t.tap(find.text('데이터 가져오기'));
      await t.pumpAndSettle();
      expect(fake.pickCalls, 1);
      await t.tap(find.text('취소')); // 확인 다이얼로그
      await t.pumpAndSettle();

      expect(fake.readCalls, 0);
      expect((await repo.getTasteSnapshot()).beans.map((b) => b.name), ['기존']);
    });

    testWidgets('선택 창에서 백업이 아닌 파일을 고르면 기존 데이터가 남는다', (t) async {
      final db = testDatabase();
      addTearDown(db.close);
      final repo = testRepository(db);
      await repo.createBean(sampleSingle(name: '기존'));
      final fake = FakeBackupService(canPickFile: true, pickResult: picked, throwOnRead: true);
      await t.pumpWidget(wrapApp(const SettingsScreen(), db: db, backup: fake));

      await t.tap(find.text('데이터 가져오기'));
      await t.pumpAndSettle();
      await t.tap(find.text('복원')); // 확인 다이얼로그
      await t.pumpAndSettle();

      expect(find.textContaining('백업 파일을 읽을 수 없어요'), findsOneWidget);
      expect((await repo.getTasteSnapshot()).beans.map((b) => b.name), ['기존']);
    });
  });
}
