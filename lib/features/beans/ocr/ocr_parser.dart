import '../../../data/enums.dart';
import '../../../services/ocr_service.dart';
import 'ocr_component_parser.dart';
import 'ocr_draft.dart';
import 'ocr_type_inference.dart';

/// 복합어(라이트미디엄·미디엄다크·풀시티)를 단일어보다 먼저.
const Map<String, RoastLevel> _roastKeywords = {
  '라이트미디엄': RoastLevel.lightMedium, 'light medium': RoastLevel.lightMedium,
  'light-medium': RoastLevel.lightMedium, 'cinnamon': RoastLevel.lightMedium,
  '미디엄다크': RoastLevel.mediumDark, 'medium dark': RoastLevel.mediumDark,
  'medium-dark': RoastLevel.mediumDark, 'full city': RoastLevel.mediumDark, '풀시티': RoastLevel.mediumDark,
  '미디엄': RoastLevel.medium, 'medium': RoastLevel.medium, 'city': RoastLevel.medium, '시티': RoastLevel.medium,
  '라이트': RoastLevel.light, 'light': RoastLevel.light,
  '다크': RoastLevel.dark, 'dark': RoastLevel.dark, 'french': RoastLevel.dark, 'italian': RoastLevel.dark,
};

final List<RegExp> _datePatterns = [
  RegExp(r'(20\d{2})[.\-/](\d{1,2})[.\-/](\d{1,2})'),      // 2026-07-02
  RegExp(r'(\d{4})\s*년\s*(\d{1,2})\s*월\s*(\d{1,2})\s*일'), // 2026년 7월 2일
  RegExp(r'(\d{2})[.\-/](\d{1,2})[.\-/](\d{1,2})'),        // 26.07.02
];

// 부분 문자열(앞 3글자) 대조가 아니라 전체 단어를 정확히 대조한다 — 'Marcala'
// 처럼 'Mar'로 시작하는 카드 어휘(온두라스 산지명)가 3월로 오인되는 걸 막는다.
// 'sept'는 부분매칭이 우연히 커버하던 흔한 축약형이라 명시적으로 남긴다.
const _englishMonths = <String, int>{
  'jan': 1, 'january': 1,
  'feb': 2, 'february': 2,
  'mar': 3, 'march': 3,
  'apr': 4, 'april': 4,
  'may': 5,
  'jun': 6, 'june': 6,
  'jul': 7, 'july': 7,
  'aug': 8, 'august': 8,
  'sep': 9, 'sept': 9, 'september': 9,
  'oct': 10, 'october': 10,
  'nov': 11, 'november': 11,
  'dec': 12, 'december': 12,
};

/// `13 JUL 2026` · `13 July 2026`. 구분자는 `[ \t]`로 같은 줄 안으로 제한한다 —
/// Dart 정규식의 `\s`는 줄바꿈도 삼켜서, 제한이 없으면 라벨 없는 날짜 도장처럼
/// `_matchDate`가 카드 전체를 이어붙인 문자열에 도는 경우 서로 무관한 세 줄
/// (일·월이름·연도)이 하나의 날짜로 조립된다. `74110 peaberry`가 날짜로 안
/// 잡히는 건 연도 제한이 아니라 일 그룹의 모양 때문이다 — `\b(\d{1,2})` 뒤에
/// 공백이 바로 와야 하는데 `74110`은 5자리라 1~2자리만 떼어도 다음 글자가
/// 여전히 숫자다. `20xx` 제한은 이와 별개로 범위 밖 4자리 숫자가 우연히 이
/// 모양과 겹치는 걸 추가로 막는 독립적인 안전장치다. `JUL 13 2026`(미국식
/// 순서)은 관측된 적이 없어 넣지 않는다.
final RegExp _englishMonthDate = RegExp(
  r'\b(\d{1,2})[ \t]+([A-Za-z]{3,})[ \t]+(20\d{2})\b',
);

final RegExp _noteLabel = RegExp(
  r'^(cup\s*notes?|tasting\s*notes?|notes?|컵\s*노트|노트|향미)\s*[:：]\s*(.+)$',
  caseSensitive: false,
);

final RegExp _regionLabel = RegExp(
  r'^(region|지역)\s*[:：]\s*(.+)$',
  caseSensitive: false,
);

final RegExp _nameLabel = RegExp(
  r'^(제품명|상품명|product\s*name|name)\s*[:：]\s*(.+)$',
  caseSensitive: false,
);

final RegExp _roasterLabel = RegExp(
  r'^(로스터리|로스터|roaster)\s*[:：]\s*(.+)$',
  caseSensitive: false,
);

final RegExp _beanTypeOnly = RegExp(
  r'^(?:blend|블렌드|single[\s-]*origin|싱글\s*오리진)$',
  caseSensitive: false,
);

final RegExp _beanTypeSuffix = RegExp(
  r'\s+(?:blend|블렌드|single[\s-]*origin|싱글\s*오리진)$',
  caseSensitive: false,
);

/// 이브로우 끝의 원두 타입 토큰을 뗀다 — `UNSPECIALTY BLEND` → `UNSPECIALTY`.
/// 앞에 다른 글자가 있을 때만(`\s+` 요구) 뗀다. 토큰 단독이면 그대로 두어
/// `parseOcr`의 기존 `_beanTypeOnly` 처리가 null로 만들게 한다.
String? _stripBeanTypeSuffix(String? text) {
  if (text == null) return null;
  final stripped = text.replaceFirst(_beanTypeSuffix, '').trim();
  return stripped.isEmpty ? text : stripped;
}

final RegExp _genericCardHeader = RegExp(
  r'^(?:coffee\s*(?:info|card)|원두\s*정보)$',
  caseSensitive: false,
);

final RegExp _numericDecoration = RegExp(r'^[\d\s%.,;:/+\-]+$');

final RegExp _brandMarker = RegExp(
  r'(?:\b(?:lab|roasters?|roastery)\b|로스터스|로스터리|랩)\s*$',
  caseSensitive: false,
);

const Set<String> _regionTokens = {'지역', 'region'};
const Set<String> _cupTokens = {
  '컵노트', '컵 노트', '노트', 'notes', 'cup notes', 'cup note', 'tasting notes', '향미',
};
const Set<String> _otherLabelTokens = {
  '원산지','생산지','품종','가공','가공방식','로스팅','로스팅일','고도','제품명','상품명','로스터리','로스터','중량',
  // 어떤 칸에도 매핑하지 않는다 — "값이 아님" 표시 + 값 수집 구간의 종료자 역할.
  // `로스터기`는 특히 중요하다: 이 라벨의 값은 로스팅 기계(예: Stronghold S7X)라
  // 로스터리가 아니고, 라벨로 등록돼 있어야 컵노트 수집이 그 앞에서 멈춘다.
  '블렌딩','블렌딩정보','blending info','로스터기',
  'origin','variety','varietal','process','roast','roast date','roasted','altitude','name','product name','roaster',
};

final RegExp _trailingColon = RegExp(r'[:：]\s*$');

/// 트림·소문자·후행 콜론 제거 정규화.
String _norm(String text) => text.trim().toLowerCase().replaceAll(_trailingColon, '').trim();

/// 값 줄이 라벨로 오인되지 않도록: 정규화 텍스트가 region/cupNotes 토큰과 정확히 일치.
bool _isBareLabel(String text) {
  final t = _norm(text);
  return _regionTokens.contains(t) || _cupTokens.contains(t);
}

/// 알려진 모든 라벨(지역·컵노트 + 그 외 카드 라벨). `_isBareLabel`이 찾는 "공간 매칭 대상
/// 라벨"보다 넓게, "값으로 오채움하면 안 되는 줄"을 가르는 데 쓴다(값 후보 제외 + 아래-폴백 차단).
bool _isLabel(String text) => _isBareLabel(text) || _otherLabelTokens.contains(_norm(text));

/// 세로로 붙어 있는 같은 열의 라벨 줄 묶음 — 한글 라벨 위, 영문 라벨 아래로
/// 2줄 스택을 이루는 카드가 있어서 라벨 하나를 두 줄로 봐야 한다.
List<List<OcrLine>> _labelBlocks(List<OcrLine> lines) {
  final labels = <OcrLine>[
    for (final line in lines)
      if (_isLabel(line.text) && line.height > 0) line,
  ]..sort((a, b) => a.top.compareTo(b.top));

  final blocks = <List<OcrLine>>[];
  for (final label in labels) {
    List<OcrLine>? target;
    for (final block in blocks) {
      final previous = block.last;
      final scale = previous.height > label.height
          ? previous.height
          : label.height;
      if (previous.left <= label.right &&
          label.left <= previous.right &&
          label.top >= previous.bottom &&
          label.top - previous.bottom <= 1.5 * scale) {
        target = block;
        break;
      }
    }
    if (target == null) {
      blocks.add([label]);
    } else {
      target.add(label);
    }
  }
  return blocks;
}

/// 라벨 블록 오른쪽 열의 값 줄들 — 다음 라벨 블록이 시작되기 전까지. 값이 여러
/// 줄로 이어지는 카드를 위해 `_valueFor`(한 줄)와 별도로 둔다.
List<String> _valuesRightOf(
  List<OcrLine> lines,
  List<List<OcrLine>> blocks,
  List<OcrLine> block, {
  required bool Function(String value) acceptsValue,
}) {
  final h = block.first.height <= 0 ? 1.0 : block.first.height;
  final top = block.map((l) => l.top).reduce((a, b) => a < b ? a : b);
  final right = block.map((l) => l.right).reduce((a, b) => a > b ? a : b);
  var upper = double.infinity;
  for (final other in blocks) {
    if (identical(other, block)) continue;
    final otherTop = other.map((l) => l.top).reduce((a, b) => a < b ? a : b);
    if (otherTop > top && otherTop < upper) upper = otherTop;
  }

  final values = <OcrLine>[];
  for (final line in lines) {
    final text = line.text.trim();
    if (text.isEmpty || _isLabel(text) || !acceptsValue(text)) continue;
    if (line.left < right - 0.5 * h) continue;
    if (line.centerY < top - 0.5 * h || line.centerY >= upper) continue;
    values.add(line);
  }
  values.sort((a, b) => a.top.compareTo(b.top));

  // 아래에 다음 라벨 블록이 없으면 upper가 무한대라 위 필터만으로는 상한이 없다.
  // 값 블록은 줄과 줄이 붙어 이어지므로, 간격이 벌어지면 그 뒤는 배치 코드·QR
  // 캡션 등 다른 내용으로 보고 첫 줄부터 이어지는 구간만 남긴다. 임계는
  // `_labelBlocks`의 블록 병합 기준과 맞춘다.
  final contiguous = <OcrLine>[];
  for (final line in values) {
    if (contiguous.isNotEmpty) {
      final previous = contiguous.last;
      final scale = previous.height > line.height ? previous.height : line.height;
      if (line.top - previous.bottom > 1.5 * scale) break;
    }
    contiguous.add(line);
  }
  return [for (final line in contiguous) line.text.trim()];
}

/// 컵노트 라벨을 품은 블록 오른쪽의 값 줄들. 오른쪽에 값이 없는 카드(값이 라벨
/// 아래에 오는 배치)는 빈 리스트를 돌려 `_spatialValue` 폴백으로 넘긴다.
List<String> _cupNoteBlockValues(List<OcrLine> lines) {
  final blocks = _labelBlocks(lines);
  for (final block in blocks) {
    // 여러 줄 수집은 한/영 2줄 라벨 스택을 위해 만든 규칙이다. 라벨이 한 줄이면
    // 이 규칙을 쓰지 않고 `_spatialValue`(한 줄 값)로 넘긴다 — 컵노트가 마지막
    // 라벨 블록이면 상한이 무한대라, 그 아래 정상 자간으로 조판된 푸터 열이
    // 간격 가드에도 안 걸리고 통째로 컵노트로 딸려 들어온다. 컵노트는 폼을
    // 채우는 동시에 취향 대시보드 집계로도 들어가므로 과수집 비용이 크다.
    if (block.length < 2) continue;
    if (!block.any((line) => _cupTokens.contains(_norm(line.text)))) continue;
    final values = _valuesRightOf(
      lines,
      blocks,
      block,
      acceptsValue: _isCupNoteValue,
    );
    if (values.isNotEmpty) return values;
  }
  return const [];
}

final RegExp _hangulText = RegExp(r'[가-힣]');
final RegExp _koreanPredicateEnd = RegExp(r'(니다|요)[.!]?$');

/// 맛 묘사 문장(`단맛이 오래 남습니다.`, `A juicy cup with a long finish.`).
/// 노트 이름은 서술어로 끝나지 않고, 마침표로 끝나는 여러 단어 줄도 아니다.
/// `다` 하나로 끝나는 건 문장으로 보지 않는다 — `레몬소다`·`크림소다`는 노트다.
bool _looksLikeSentence(String text) =>
    _koreanPredicateEnd.hasMatch(text) ||
    (RegExp(r'[.!]$').hasMatch(text) && text.split(RegExp(r'\s+')).length >= 4);

/// 컵노트 라벨 아래로 한 줄에 하나씩 이어지는 목록. 한/영 병기 목록이면 각 항목의
/// 앞 언어판만 남긴다.
List<String> _cupNoteListBelow(List<OcrLine> lines) {
  for (final label in lines) {
    if (!_cupTokens.contains(_norm(label.text)) || label.height <= 0) continue;
    final h = label.height;
    final hasRightValue = lines.any((v) =>
        !identical(v, label) &&
        v.text.trim().isNotEmpty &&
        (v.centerY - label.centerY).abs() <= 0.6 * h &&
        v.left >= label.right - 0.5 * h);
    if (hasRightValue) continue;
    final below = [
      for (final v in lines)
        if (!identical(v, label) &&
            v.height > 0 &&
            v.top >= label.bottom - 0.5 * h &&
            v.left <= label.right &&
            v.right >= label.left)
          v,
    ]..sort((a, b) => a.top.compareTo(b.top));
    // 목록이 끝나는 곳에서 멈춘다. 끝을 놓치면 바로 아래 설명 문장이나 푸터
    // (로스터리 이름)가 노트가 된다 — 목록 항목은 같은 왼쪽 끝에 줄지어 있고
    // 문장이 아니다.
    final run = <OcrLine>[];
    for (final v in below) {
      final text = v.text.trim();
      if (_isLabel(text)) break;
      final previous = run.isEmpty ? label : run.last;
      if (v.top - previous.bottom > 1.5 * previous.height) break;
      if (run.isNotEmpty && (v.left - run.first.left).abs() > v.height) break;
      if (!_isCupNoteValue(text) || _looksLikeSentence(text)) break;
      run.add(v);
    }
    final items = <String>[];
    for (var i = 0; i < run.length; i++) {
      items.add(run[i].text.trim());
      if (i + 1 < run.length) {
        final a = run[i];
        final b = run[i + 1];
        final h2 = a.height > b.height ? a.height : b.height;
        if (b.top - a.bottom <= 0.5 * h2 &&
            _hangulText.hasMatch(a.text) != _hangulText.hasMatch(b.text)) {
          i++;
        }
      }
    }
    if (items.length >= 2) return _splitNotes(items.join(', '));
  }
  return const [];
}

/// 바레 라벨과 `Label: value` 형태를 기존 파서 어휘로 판별한다.
bool isKnownOcrLabel(String text) {
  final trimmed = text.trim();
  if (_isLabel(trimmed) ||
      _noteLabel.hasMatch(trimmed) ||
      _regionLabel.hasMatch(trimmed) ||
      _nameLabel.hasMatch(trimmed) ||
      _roasterLabel.hasMatch(trimmed)) {
    return true;
  }
  final separator = trimmed.indexOf(RegExp(r'[:：]'));
  return separator >= 0 && _isLabel(trimmed.substring(0, separator));
}

/// 토큰의 바레-라벨 줄을 찾아 공간적으로 값을 매칭.
String? _spatialValue(
  List<OcrLine> lines,
  Set<String> tokens, {
  bool Function(String value)? acceptsValue,
}) {
  for (final label in lines) {
    final t = _norm(label.text);
    if (!tokens.contains(t)) continue;
    final v = _valueFor(lines, label, acceptsValue: acceptsValue);
    if (v != null && v.isNotEmpty) return v;
  }
  return null;
}

/// 라벨 줄의 값: ① 같은 행·오른쪽 → 없으면 ② 바로 아래(최근접). 두 탐색 모두 다른 라벨
/// 줄은 값 후보에서 제외하고, ②는 추가로 라벨과 후보 사이에 다른 라벨이 끼어 있으면
/// 차단해 인접 라벨을 값으로 오채움하지 않는다.
String? _valueFor(
  List<OcrLine> lines,
  OcrLine label, {
  bool Function(String value)? acceptsValue,
}) {
  bool isUsable(OcrLine value) {
    final text = value.text.trim();
    return !identical(value, label) &&
        text.isNotEmpty &&
        !_isLabel(text) &&
        (acceptsValue?.call(text) ?? true);
  }

  final h = label.height <= 0 ? 1.0 : label.height;
  OcrLine? best;
  for (final v in lines) {
    if (!isUsable(v)) continue;
    final aligned = (v.centerY - label.centerY).abs() <= 0.6 * h;
    if (aligned && v.left >= label.right - 0.5 * h) {
      if (best == null || v.left < best.left) best = v;
    }
  }
  if (best != null) return best.text.trim();
  for (final v in lines) {
    if (!isUsable(v)) continue;
    final below = v.top >= label.bottom - 0.5 * h;
    final xOverlap = v.left <= label.right && v.right >= label.left;
    final sameCol = (v.left - label.left).abs() <= 1.5 * h;
    final blocked = lines.any((m) =>
        !identical(m, label) && _isLabel(m.text) && m.top > label.top && m.top < v.top);
    if (below && !blocked && (xOverlap || sameCol)) {
      if (best == null || v.top < best.top) best = v;
    }
  }
  return best?.text.trim();
}

/// 제품명=상단 최대폰트 줄, 로스터리=그 위 작은 줄. 균일 텍스트면 (null,null)로 오채움 회피.
(String?, String?) _titleEyebrow(List<OcrLine> lines) {
  // EXIF 회전이 좌표에 남아 있거나 카드에 세로 푸터가 있으면 세로 텍스트의
  // bounding box 높이가 가장 커진다. 제품명 후보는 가로로 읽히는 줄만 사용한다.
  final real = lines.where((line) {
    final text = line.text.trim();
    if (text.isEmpty ||
        line.height <= 0 ||
        _numericDecoration.hasMatch(text)) {
      return false;
    }
    final width = line.right - line.left;
    return width >= 1.2 * line.height;
  }).toList();
  if (real.length < 2) return (null, null);
  final hs = real.map((l) => l.height).toList()..sort();
  final n = hs.length;
  final medianH = n.isOdd ? hs[n ~/ 2] : (hs[n ~/ 2 - 1] + hs[n ~/ 2]) / 2;
  if (medianH <= 0) return (null, null);
  var title = real.first;
  for (final l in real) {
    if (l.height > title.height) title = l;
  }
  if (title.height < 1.3 * medianH) return (null, null);
  final minTop = real.map((l) => l.top).reduce((a, b) => a < b ? a : b);
  final maxBottom = real.map((l) => l.bottom).reduce((a, b) => a > b ? a : b);
  if (title.top > minTop + 0.45 * (maxBottom - minTop)) return (null, null);
  OcrLine? eyebrow;
  for (final l in real) {
    if (identical(l, title)) continue;
    final above = l.bottom <= title.top + 0.3 * title.height;
    final xOverlap = l.left <= title.right && l.right >= title.left;
    // 제목급 크기의 줄은 이브로우가 아니다 — 한/영 병기 제목에서 다른 언어판이
    // 로스터리로 잡히는 걸 막는다. 임계는 제목 판정과 같은 값을 쓴다.
    final titleClass = l.height >= 1.3 * medianH;
    if (above && xOverlap && !titleClass && l.height < title.height) {
      if (eyebrow == null || l.bottom > eyebrow.bottom) eyebrow = l;
    }
  }
  return (title.text.trim(), _stripBeanTypeSuffix(eyebrow?.text.trim()));
}

/// 목록 끝 항목에 붙은 마침표(`오렌지블라썸, 자스민, 살구.`)는 노트가 아니다.
List<String> _splitNotes(String s) => s
    .split(RegExp(r'[,/·、]'))
    .map((e) => e.trim().replaceFirst(RegExp(r'[.。]+$'), '').trim())
    .where((e) => e.isNotEmpty)
    .toList();

bool _isCupNoteValue(String value) {
  final normalized = _norm(value);
  return _dateIn(value) == null &&
      !ratioPattern.hasMatch(value) &&
      !_roastKeywords.containsKey(normalized) &&
      !processKeywords.containsKey(normalized) &&
      !countryKeywords.containsKey(normalized) &&
      !_beanTypeOnly.hasMatch(normalized);
}

List<String> _uniqueDelimitedCupNotes(List<String> texts) {
  final candidates = <List<String>>[];
  for (final text in texts) {
    if (isKnownOcrLabel(text) || !_isCupNoteValue(text)) continue;
    final notes = _splitNotes(text);
    if (notes.length >= 2) candidates.add(notes);
  }
  return candidates.length == 1 ? candidates.single : const [];
}

OcrDraft parseOcr(List<OcrLine> lines) {
  final texts = lines.map((l) => l.text.trim()).where((t) => t.isNotEmpty).toList();
  final joined = texts.join('\n');
  final lower = joined.toLowerCase();

  // 4.1 좌표 라벨→값
  String? region = _spatialValue(lines, _regionTokens);
  // 컵노트만 여러 줄을 모은다 — 원래 여러 항목의 나열이라 줄바꿈이 자연스럽다.
  // 지역·제품명은 한 줄이 관례라 과수집 위험이 커서 단일 줄을 유지한다.
  var cupNotes = _splitNotes(_cupNoteBlockValues(lines).join(', '));
  if (cupNotes.isEmpty) cupNotes = _cupNoteListBelow(lines);
  if (cupNotes.isEmpty) {
    final cupSpatial = _spatialValue(
      lines,
      _cupTokens,
      acceptsValue: _isCupNoteValue,
    );
    cupNotes = cupSpatial == null
        ? const <String>[]
        : _splitNotes(cupSpatial);
  }

  // 4.2 타이포 제목/이브로우
  final te = _titleEyebrow(lines);
  String? name = te.$1;
  String? roaster = te.$2;
  if (roaster != null && _beanTypeOnly.hasMatch(roaster.trim())) {
    roaster = null;
  }

  // 4.3 콜론/키워드 폴백
  name ??= _firstLabel(texts, _nameLabel);
  roaster ??= _firstLabel(texts, _roasterLabel);
  roaster ??= _uniqueBrandMarker(texts, name);
  roaster ??= _nearbyBrandAboveName(lines, name);
  region ??= _firstLabel(texts, _regionLabel);
  if (cupNotes.isEmpty) cupNotes = _matchCupNotes(texts);
  if (cupNotes.isEmpty &&
      lines.any((line) => _cupTokens.contains(_norm(line.text)))) {
    cupNotes = _uniqueDelimitedCupNotes(texts);
  }

  var components = parseOcrComponents(lines);
  if (components.length == 1) {
    final component = components.single;
    final process = firstProcessMatch(lower);
    components = [
      OcrComponentDraft(
        country: component.country,
        region: region ?? component.region,
        process: component.process ?? process,
        ratioPercent: component.ratioPercent,
      ),
    ];
  }
  final type = inferBeanType(lines, components);
  return OcrDraft(
    name: name,
    roaster: roaster,
    roastDate: _matchDate(joined),
    roastLevel: _firstMatch(lower, _roastKeywords),
    components: components,
    cupNotes: cupNotes,
    chips: _dedupe(texts),
    typeDecision: type.decision,
    typeReasons: type.reasons,
  );
}

String? _uniqueBrandMarker(List<String> texts, String? name) {
  final normalizedName = name == null ? null : _norm(name);
  final candidates = <String>[];
  for (final value in texts) {
    final text = value.trim();
    if (text.isEmpty ||
        _norm(text) == normalizedName ||
        !_brandMarker.hasMatch(text) ||
        isKnownOcrLabel(text) ||
        _beanTypeOnly.hasMatch(text) ||
        _genericCardHeader.hasMatch(text) ||
        countryKeywords.containsKey(_norm(text)) ||
        firstProcessMatch(text) != null ||
        ratioPattern.hasMatch(text) ||
        _dateIn(text) != null) {
      continue;
    }
    if (!candidates.any((candidate) => _norm(candidate) == _norm(text))) {
      candidates.add(text);
    }
  }
  return candidates.length == 1 ? candidates.single : null;
}

String? _nearbyBrandAboveName(List<OcrLine> lines, String? name) {
  if (name == null || name.trim().isEmpty) return null;
  final normalizedName = _norm(name);
  final nameLines = lines.where(
    (line) => _norm(line.text) == normalizedName && line.height > 0,
  );
  if (nameLines.isEmpty) return null;
  final title = nameLines.reduce(
    (first, second) => first.height >= second.height ? first : second,
  );

  final candidates = <String>[];
  for (final line in lines) {
    final text = line.text.trim();
    if (text.isEmpty ||
        identical(line, title) ||
        line.height <= 0 ||
        line.height >= title.height ||
        line.bottom > title.top + 0.3 * title.height ||
        title.top - line.bottom > 3 * title.height ||
        isKnownOcrLabel(text) ||
        _beanTypeOnly.hasMatch(text) ||
        _genericCardHeader.hasMatch(text) ||
        countryKeywords.containsKey(_norm(text)) ||
        firstProcessMatch(text) != null ||
        ratioPattern.hasMatch(text) ||
        _dateIn(text) != null) {
      continue;
    }
    candidates.add(text);
  }
  return candidates.length == 1 ? candidates.single : null;
}

/// 문자열 하위호환: 좌표 없는 합성 라인으로 감싸 parseOcr에 위임.
/// 프로덕션 호출부 없음 — 문자열 코퍼스/비회귀 테스트 진입점으로 의도적으로 유지.
OcrDraft parseOcrText(String rawText) {
  final texts = rawText.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  final lines = [for (final t in texts) OcrLine(t)];
  return parseOcr(lines);
}

T? _firstMatch<T>(String lower, Map<String, T> table) {
  for (final e in table.entries) {
    if (lower.contains(e.key)) return e.value;
  }
  return null;
}

final RegExp _roastLabel = RegExp(r'roast|로스팅|볶은', caseSensitive: false);

DateTime? _matchDate(String text) {
  // 1) 로스팅 라벨이 있는 줄에서 먼저 찾는다(유통기한 등 다른 날짜에 밀리지 않게).
  for (final line in text.split('\n')) {
    if (_roastLabel.hasMatch(line)) {
      final d = _dateIn(line);
      if (d != null) return d;
    }
  }
  // 2) 없으면 전체 텍스트에서 첫 유효 날짜.
  return _dateIn(text);
}

DateTime? _dateIn(String s) {
  for (final re in _datePatterns) {
    final m = re.firstMatch(s);
    if (m == null) continue;
    var year = int.parse(m.group(1)!);
    if (year < 100) year += 2000;
    final month = int.parse(m.group(2)!);
    final day = int.parse(m.group(3)!);
    if (month < 1 || month > 12 || day < 1 || day > 31) continue;
    return DateTime(year, month, day);
  }

  final english = _englishMonthDate.firstMatch(s);
  if (english != null) {
    final month = _englishMonths[english.group(2)!.toLowerCase()];
    final day = int.parse(english.group(1)!);
    if (month != null && day >= 1 && day <= 31) {
      return DateTime(int.parse(english.group(3)!), month, day);
    }
  }
  return null;
}

List<String> _matchCupNotes(List<String> lines) {
  for (final line in lines) {
    final m = _noteLabel.firstMatch(line);
    if (m != null) return _splitNotes(m.group(2)!);
  }
  return const [];
}

String? _firstLabel(List<String> lines, RegExp label) {
  for (final line in lines) {
    final m = label.firstMatch(line);
    if (m != null) {
      final v = m.group(2)!.trim();
      if (v.isNotEmpty) return v;
    }
  }
  return null;
}

List<String> _dedupe(List<String> lines) {
  final seen = <String>{};
  final out = <String>[];
  for (final l in lines) {
    if (seen.add(l)) out.add(l);
  }
  return out;
}
