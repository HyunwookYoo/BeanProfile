import 'package:beanprofile/data/enums.dart';
import 'package:beanprofile/data/models.dart';
import 'package:beanprofile/features/beans/bean_form_screen.dart';
import 'package:beanprofile/features/beans/ocr/ocr_draft.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers.dart';

BeanInput _bean({DateTime? roastDate, String? altitude}) => BeanInput(
      name: '구지', roaster: '프릳츠', type: BeanType.singleOrigin,
      roastLevel: null, roastDate: roastDate, cupNotes: const [], memo: null,
      components: [
        ComponentInput(country: 'Ethiopia', process: Process.washed, altitude: altitude),
      ],
    );

// 폼은 ListView라 기본 800×600 화면에서는 아래쪽 칸(로스팅 날짜, 두 번째 구성 원두)이
// 그려지지 않는다. 화면을 세로로 늘려 모든 칸을 한 번에 그린다.
void _tall(WidgetTester t) {
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

void main() {
  group('고도', () {
    testWidgets('입력한 고도를 구성 원두와 함께 저장한다', (t) async {
      _tall(t);
      final db = testDatabase();
      addTearDown(db.close);
      await t.pumpWidget(wrapApp(const BeanFormScreen(), db: db));
      await t.pump();

      await t.enterText(find.byKey(const Key('field-name')), '구지');
      await t.enterText(find.byKey(const Key('field-country-0')), 'Ethiopia');
      await t.enterText(find.byKey(const Key('field-altitude-0')), ' 1,900–2,100m ');
      await t.tap(find.byKey(const Key('save-bean')));
      await t.pumpAndSettle();

      final saved = await testRepository(db).getBeanDetail(1);
      expect(saved!.components.single.altitude, '1,900–2,100m');
    });

    testWidgets('공백만 적은 고도는 저장하지 않는다', (t) async {
      _tall(t);
      final db = testDatabase();
      addTearDown(db.close);
      await t.pumpWidget(wrapApp(const BeanFormScreen(), db: db));
      await t.pump();

      await t.enterText(find.byKey(const Key('field-name')), '구지');
      await t.enterText(find.byKey(const Key('field-country-0')), 'Ethiopia');
      await t.enterText(find.byKey(const Key('field-altitude-0')), '   ');
      await t.tap(find.byKey(const Key('save-bean')));
      await t.pumpAndSettle();

      final saved = await testRepository(db).getBeanDetail(1);
      expect(saved!.components.single.altitude, isNull);
    });

    testWidgets('편집 화면이 저장된 고도를 채우고, 다시 저장해도 유지한다', (t) async {
      _tall(t);
      final db = testDatabase();
      addTearDown(db.close);
      final repo = testRepository(db);
      final id = await repo.createBean(_bean(altitude: '2000m'));

      await t.pumpWidget(
          wrapApp(BeanFormScreen(existing: await repo.getBeanDetail(id)), db: db));
      await t.pump();

      expect(t.widget<TextField>(find.byKey(const Key('field-altitude-0'))).controller!.text,
          '2000m');
      await t.tap(find.byKey(const Key('save-bean')));
      await t.pumpAndSettle();

      expect((await repo.getBeanDetail(id))!.components.single.altitude, '2000m');
    });

    testWidgets('블렌드는 구성 원두마다 고도 칸이 있다', (t) async {
      _tall(t);
      final db = testDatabase();
      addTearDown(db.close);
      await t.pumpWidget(
          wrapApp(const BeanFormScreen(initialType: BeanType.blend), db: db));
      await t.pump();

      await t.enterText(find.byKey(const Key('field-name')), '하우스');
      await t.enterText(find.byKey(const Key('field-altitude-1')), '1800m');
      await t.enterText(find.byKey(const Key('field-country-0')), 'Brazil');
      await t.enterText(find.byKey(const Key('field-country-1')), 'Ethiopia');
      await t.tap(find.byKey(const Key('save-bean')));
      await t.pumpAndSettle();

      final comps = (await testRepository(db).getBeanDetail(1))!.components;
      expect(comps.map((c) => c.altitude), [null, '1800m']);
    });
  });

  group('로스팅 날짜 칸', () {
    testWidgets('저장된 날짜를 칸에 보여 주고, ✕로 지운 뒤 저장하면 날짜가 없어진다', (t) async {
      _tall(t);
      final db = testDatabase();
      addTearDown(db.close);
      final repo = testRepository(db);
      final id = await repo.createBean(_bean(roastDate: DateTime(2026, 7, 1)));

      await t.pumpWidget(
          wrapApp(BeanFormScreen(existing: await repo.getBeanDetail(id)), db: db));
      await t.pump();

      expect(find.text('2026-07-01'), findsOneWidget);
      await t.tap(find.byKey(const Key('roast-date-clear')));
      await t.pump();
      expect(find.text('2026-07-01'), findsNothing);
      expect(find.byKey(const Key('roast-date-clear')), findsNothing,
          reason: '지울 날짜가 없으면 ✕도 없다');

      await t.tap(find.byKey(const Key('save-bean')));
      await t.pumpAndSettle();

      expect((await repo.getBeanDetail(id))!.bean.roastDate, isNull);
    });

    testWidgets('날짜가 있으면 선택 창이 그 달에서 열리고, 고른 날짜를 저장한다', (t) async {
      _tall(t);
      final db = testDatabase();
      addTearDown(db.close);
      final repo = testRepository(db);
      final id = await repo.createBean(_bean(roastDate: DateTime(2026, 3, 5)));

      await t.pumpWidget(
          wrapApp(BeanFormScreen(existing: await repo.getBeanDetail(id)), db: db));
      await t.pump();

      await t.tap(find.byKey(const Key('field-roast-date')));
      await t.pumpAndSettle();
      // 선택 창이 오늘이 아닌 3월로 열려야 20을 누르면 3월 20일이 된다.
      await t.tap(find.text('20'));
      await t.tap(find.text('확인'));
      await t.pumpAndSettle();
      expect(find.text('2026-03-20'), findsOneWidget);

      await t.tap(find.byKey(const Key('save-bean')));
      await t.pumpAndSettle();

      expect((await repo.getBeanDetail(id))!.bean.roastDate, DateTime(2026, 3, 20));
    });

    testWidgets('OCR로 채운 날짜는 OCR 자동 표시를 달고, 지우면 표시도 사라진다', (t) async {
      _tall(t);
      final db = testDatabase();
      addTearDown(db.close);
      await t.pumpWidget(wrapApp(
          BeanFormScreen(draft: OcrDraft(roastDate: DateTime(2026, 7, 2))), db: db));
      await t.pump();

      expect(find.text('2026-07-02'), findsOneWidget);
      expect(find.byKey(const Key('ocr-auto-roast-date')), findsOneWidget);

      await t.tap(find.byKey(const Key('roast-date-clear')));
      await t.pump();

      expect(find.byKey(const Key('ocr-auto-roast-date')), findsNothing);
    });

    testWidgets('OCR 날짜를 선택 창에서 바꾸면 OCR 자동 표시가 사라진다', (t) async {
      _tall(t);
      final db = testDatabase();
      addTearDown(db.close);
      await t.pumpWidget(wrapApp(
          BeanFormScreen(draft: OcrDraft(roastDate: DateTime(2026, 7, 2))), db: db));
      await t.pump();

      await t.tap(find.byKey(const Key('field-roast-date')));
      await t.pumpAndSettle();
      await t.tap(find.text('15'));
      await t.tap(find.text('확인'));
      await t.pumpAndSettle();

      expect(find.text('2026-07-15'), findsOneWidget);
      expect(find.byKey(const Key('ocr-auto-roast-date')), findsNothing);
    });

    testWidgets('날짜가 없으면 ✕ 없이 빈 칸으로 보인다', (t) async {
      _tall(t);
      final db = testDatabase();
      addTearDown(db.close);
      await t.pumpWidget(wrapApp(const BeanFormScreen(), db: db));
      await t.pump();

      expect(find.byKey(const Key('field-roast-date')), findsOneWidget);
      expect(find.text('로스팅 날짜'), findsOneWidget);
      expect(find.byKey(const Key('roast-date-clear')), findsNothing);
    });
  });
}
