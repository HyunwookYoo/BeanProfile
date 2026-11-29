import '../../../data/enums.dart';
import '../../../services/ocr_service.dart';
import 'ocr_draft.dart';

const countryKeywords = <String, String>{
  'costa rica': 'Costa Rica',
  '코스타리카': 'Costa Rica',
  'el salvador': 'El Salvador',
  '엘살바도르': 'El Salvador',
  'ethiopia': 'Ethiopia',
  '에티오피아': 'Ethiopia',
  'colombia': 'Colombia',
  '콜롬비아': 'Colombia',
  'kenya': 'Kenya',
  '케냐': 'Kenya',
  'brazil': 'Brazil',
  '브라질': 'Brazil',
  'guatemala': 'Guatemala',
  '과테말라': 'Guatemala',
  'panama': 'Panama',
  '파나마': 'Panama',
  'honduras': 'Honduras',
  '온두라스': 'Honduras',
  'indonesia': 'Indonesia',
  '인도네시아': 'Indonesia',
  'rwanda': 'Rwanda',
  '르완다': 'Rwanda',
  'burundi': 'Burundi',
  '부룬디': 'Burundi',
  'peru': 'Peru',
  '페루': 'Peru',
  'nicaragua': 'Nicaragua',
  '니카라과': 'Nicaragua',
  'yemen': 'Yemen',
  '예멘': 'Yemen',
  'tanzania': 'Tanzania',
  '탄자니아': 'Tanzania',
  'mexico': 'Mexico',
  '멕시코': 'Mexico',
  'uganda': 'Uganda',
  '우간다': 'Uganda',
  'bolivia': 'Bolivia',
  '볼리비아': 'Bolivia',
  'ecuador': 'Ecuador',
  '에콰도르': 'Ecuador',
  'thailand': 'Thailand',
  '태국': 'Thailand',
  'vietnam': 'Vietnam',
  '베트남': 'Vietnam',
  'india': 'India',
  '인도': 'India',
  'laos': 'Laos',
  '라오스': 'Laos',
  'myanmar': 'Myanmar',
  '미얀마': 'Myanmar',
  'papua new guinea': 'Papua New Guinea',
  '파푸아뉴기니': 'Papua New Guinea',
  'east timor': 'East Timor',
  '동티모르': 'East Timor',
  'jamaica': 'Jamaica',
  '자메이카': 'Jamaica',
  'hawaii': 'Hawaii',
  '하와이': 'Hawaii',
  // China는 넣지 않는다 — `_matchesIn`이 단어 경계 없는 부분 문자열 매칭이라
  // 니카라과 산지 `Chinandega`를 China로 오인한다. 같은 이유로 East Timor의
  // 영문 키도 축약형 `timor`가 아니라 전체 국가명을 쓴다 — `timor`만 쓰면
  // 커피 품종명 `Catimor`(카투라×티모르 교배종, 베트남·인도 등 실사용) 안의
  // `timor`를 오매칭한다.
  //
  // 나머지 신규 키의 부분 문자열 충돌도 훑었고, 남은 건 커피 카드에 실제로는
  // 안 적히는 문자열뿐이라 그대로 둔다 — `Indiana Farm 50%`가 `india`에,
  // `Laoshan Estate 50%`가 `laos`에 걸린다(둘 다 사전 확장 전에는 성분 0개).
  // 한글 `인도`는 `인도네시아`에 삼켜지지 않는다 — `_matchesIn`이 키를 길이
  // 내림차순으로 훑어 `인도네시아`를 먼저 잡고, 겹침 가드가 그 구간에 걸친
  // `인도`를 버린다.
};

const processKeywords = <String, Process>{
  '워시드': Process.washed,
  'washed': Process.washed,
  '수세식': Process.washed,
  '내추럴': Process.natural,
  'natural': Process.natural,
  '건식': Process.natural,
  '허니': Process.honey,
  'honey': Process.honey,
  '무산소': Process.anaerobic,
  'anaerobic': Process.anaerobic,
  '애너로빅': Process.anaerobic,
};

final ratioPattern = RegExp(r'\b(100|[1-9]?\d)\s*%');
final _bareLocalComponentLabel = RegExp(
  r'^(?:origin|원산지|생산지|component|구성)(?:\s*\d+)?'
  r'(?:\s*[·.\-–—]\s*'
  r'(?:origin|원산지|생산지|component|구성)(?:\s*\d+)?)?'
  r'\s*[:：]?$',
  caseSensitive: false,
);
final _numberedComponentSectionLabel = RegExp(
  r'^(?:origin|원산지|생산지|component|구성)\s*\d+'
  r'(?:\s*[·.\-–—]\s*'
  r'(?:origin|원산지|생산지|component|구성)\s*\d+)?'
  r'\s*[:：]?$',
  caseSensitive: false,
);
final _inlineLocalComponentGroupLabel = RegExp(
  r'^(?:origin|원산지|생산지|component|구성|blend|블렌드)'
  r'(?:\s*\d+)?\s*[:：]\s*',
  caseSensitive: false,
);
final _originLabel = RegExp(
  r'^(origin|원산지|생산지)\s*[:：]?$',
  caseSensitive: false,
);
final _regionLabelPrefix = RegExp(
  r'^(?:region|지역)(?:\s*[:：]\s*|\s+|$)',
  caseSensitive: false,
);
final _processLabelPrefix = RegExp(
  r'^(?:process|가공방식|가공)(?:\s*[:：]\s*|\s+|$)',
  caseSensitive: false,
);
final _inlineProcessLabel = RegExp(
  r'^(?:process|가공방식|가공)\s*(?:[:：]\s*|\s+)(.+)$',
  caseSensitive: false,
);
final _bareProcessLabel = RegExp(
  r'^(?:process|가공방식|가공)\s*[:：]?$',
  caseSensitive: false,
);
final _ratioLabelPrefix = RegExp(
  r'^(?:ratio|비율)(?:\s*[:：]\s*|\s+|$)',
  caseSensitive: false,
);
final _nonRegionLabel = RegExp(
  r'^(origin|원산지|생산지|process|가공|가공방식|ratio|비율|'
  r'roast|roasted|로스팅|로스팅일|notes?|cup\s*notes?|컵\s*노트|컵노트|'
  r'variety|varietal|품종|altitude|고도|name|product\s*name|제품명|상품명|'
  r'roaster|로스터리|로스터|weight|중량)(?:\s*[:：]\s*|\s+|$)',
  caseSensitive: false,
);

class _CountryMention {
  final int lineIndex;
  final int textOffset;
  final int matchLength;
  final String country;
  final int? ratio;

  /// 비율을 국가 **앞** 구간에서 읽었는가. `_collapseTitleDuplicates`가 두
  /// 출처를 구별해야 해서 남긴다 — 근거는 그쪽 주석에 있다.
  final bool ratioBeforeCountry;
  final OcrLine line;

  /// 한/영 병기로 붙어 적힌 같은 성분의 다른 언어판 줄.
  /// `_mergeBilingualPairs`가 둘을 한 성분으로 접을 때 채운다.
  final OcrLine? partnerLine;

  const _CountryMention({
    required this.lineIndex,
    required this.textOffset,
    required this.matchLength,
    required this.country,
    required this.ratio,
    required this.ratioBeforeCountry,
    required this.line,
    this.partnerLine,
  });
}

class _CountryMatch {
  final int offset;
  final int length;
  final String country;

  const _CountryMatch(this.offset, this.length, this.country);
}

Process? firstProcessMatch(String text) {
  final lower = text.toLowerCase();
  MapEntry<String, Process>? best;
  var bestIndex = lower.length;
  for (final entry in processKeywords.entries) {
    final index = lower.indexOf(entry.key);
    if (index >= 0 &&
        (index < bestIndex ||
            (index == bestIndex &&
                entry.key.length > (best?.key.length ?? 0)))) {
      best = entry;
      bestIndex = index;
    }
  }
  return best?.value;
}

List<OcrComponentDraft> parseOcrComponents(List<OcrLine> lines) {
  var mentions = _countryMentions(lines);
  if (mentions.isEmpty) return const [];

  mentions = _collapseTitleDuplicates(mentions, lines);
  mentions = _mergeBilingualPairs(mentions, lines);
  final evidence = [
    for (final mention in mentions)
      _hasComponentEvidence(mention, mentions, lines),
  ];
  final hasStructuredEvidence = evidence.any((value) => value);
  final admitted = hasStructuredEvidence
      ? [
          for (var i = 0; i < mentions.length; i++)
            if (evidence[i]) mentions[i],
        ]
      : [mentions.first];

  final components = [
    for (var i = 0; i < admitted.length; i++) _componentFor(lines, admitted, i),
  ];
  return _fillSingleUnmatchedFields(lines, components);
}

List<OcrComponentDraft> _fillSingleUnmatchedFields(
  List<OcrLine> lines,
  List<OcrComponentDraft> components,
) {
  if (components.length < 2) return components;

  final missingRatio = [
    for (var i = 0; i < components.length; i++)
      if (components[i].ratioPercent == null) i,
  ];
  int? ratioIndex;
  int? ratio;
  if (missingRatio.length == 1) {
    final remaining = [
      for (final line in lines)
        for (final match in ratioPattern.allMatches(line.text))
          int.parse(match.group(1)!),
    ];
    for (final component in components) {
      final assigned = component.ratioPercent;
      if (assigned != null) remaining.remove(assigned);
    }
    final assignedTotal = components.fold(
      0,
      (total, component) => total + (component.ratioPercent ?? 0),
    );
    if (remaining.length == 1 && assignedTotal + remaining.single == 100) {
      ratioIndex = missingRatio.single;
      ratio = remaining.single;
    }
  }

  final unresolvedProcess = [
    for (var i = 0; i < components.length; i++)
      if (components[i].process == null ||
          components[i].process == Process.other)
        i,
  ];
  int? processIndex;
  Process? process;
  if (unresolvedProcess.length == 1) {
    final remaining = [
      for (final line in lines)
        if (_standaloneProcess(line.text) case final value?) value,
    ];
    for (final component in components) {
      final assigned = component.process;
      if (assigned != null && assigned != Process.other) {
        remaining.remove(assigned);
      }
    }
    if (remaining.length == 1) {
      processIndex = unresolvedProcess.single;
      process = remaining.single;
    }
  }

  if (ratioIndex == null && processIndex == null) return components;
  return [
    for (var i = 0; i < components.length; i++)
      OcrComponentDraft(
        country: components[i].country,
        region: components[i].region,
        process: i == processIndex ? process : components[i].process,
        ratioPercent:
            components[i].ratioPercent ?? (i == ratioIndex ? ratio : null),
      ),
  ];
}

Process? _standaloneProcess(String text) {
  final process = firstProcessMatch(text);
  if (process == null) return null;

  var remainder = text.trim().replaceFirst(_processLabelPrefix, '');
  for (final keyword in processKeywords.keys) {
    remainder = remainder.replaceAll(
      RegExp(RegExp.escape(keyword), caseSensitive: false),
      ' ',
    );
  }
  remainder = remainder.replaceAll(RegExp(r'[\s:/|·,;：\-–—]+'), '');
  return remainder.isEmpty ? process : null;
}

bool _hasComponentEvidence(
  _CountryMention mention,
  List<_CountryMention> mentions,
  List<OcrLine> lines,
) =>
    mention.ratio != null ||
    _nearbyStandaloneRatio(mention, mentions, lines) != null ||
    _isStructuredInlineGroup(mention, mentions) ||
    _hasRepeatedTopology(mention, mentions, lines) ||
    _hasLocalComponentLabel(mention, lines) ||
    _hasLocalLabeledRatio(mention, mentions, lines);

int? _nearbyStandaloneRatio(
  _CountryMention mention,
  List<_CountryMention> mentions,
  List<OcrLine> lines,
) {
  if (!_hasGeometry(mention.line)) return null;
  final ownerIndex = mentions.indexOf(mention);
  for (final line in lines) {
    final ratio = _standaloneRatioValue(line.text);
    if (ratio == null ||
        !_hasGeometry(line) ||
        _ownerForLine(line, mentions) != ownerIndex ||
        !_isNearCountryAnchor(mention.line, line)) {
      continue;
    }
    return ratio;
  }
  return null;
}

int? _standaloneRatioValue(String text) {
  final match = ratioPattern.firstMatch(text);
  if (match == null) return null;
  final remainder = text
      .replaceRange(match.start, match.end, ' ')
      .replaceAll(RegExp(r'[\s:/|·,;：\-–—]+'), '');
  return remainder.isEmpty ? int.parse(match.group(1)!) : null;
}

bool _isNearCountryAnchor(OcrLine country, OcrLine value) {
  final height = country.height > value.height ? country.height : value.height;
  final scale = height > 20 ? height : 20.0;
  final horizontalOverlap =
      (country.right < value.right ? country.right : value.right) -
      (country.left > value.left ? country.left : value.left);
  final below =
      value.centerY >= country.centerY &&
      value.centerY - country.centerY <= 2.5 * scale;
  final right =
      _sameVisualRow(country, value) &&
      value.left >= country.right &&
      value.left - country.right <= 4 * scale;
  return (horizontalOverlap > 0 && below) || right;
}

bool _isStructuredInlineGroup(
  _CountryMention mention,
  List<_CountryMention> mentions,
) {
  final sameLine = mentions
      .where((other) => other.lineIndex == mention.lineIndex)
      .toList();
  if (sameLine.length < 2) return false;
  var remainder = mention.line.text;
  final matches = _matchesIn(remainder)
    ..sort((a, b) => b.offset.compareTo(a.offset));
  for (final match in matches) {
    remainder = remainder.replaceRange(
      match.offset,
      match.offset + match.length,
      ' ',
    );
  }
  remainder = remainder.replaceAll(ratioPattern, ' ');
  remainder = remainder.replaceFirst(_inlineLocalComponentGroupLabel, ' ');
  return RegExp(r'^[\s\d/|·,;:+\-–—()\[\]#]*$').hasMatch(remainder);
}

/// 앞 구간 비율과 국가 사이에 남아도 되는 것들 — 공백과 구분자뿐이다.
final _onlySeparators = RegExp(r'^[\s\-–—|/·,:：()\[\]#]*$');

List<_CountryMention> _countryMentions(List<OcrLine> lines) {
  final mentions = <_CountryMention>[];
  for (var lineIndex = 0; lineIndex < lines.length; lineIndex++) {
    final line = lines[lineIndex];
    final matches = _matchesIn(line.text);
    for (var i = 0; i < matches.length; i++) {
      final match = matches[i];
      final end = i + 1 < matches.length
          ? matches[i + 1].offset
          : line.text.length;
      var ratioMatch = ratioPattern.firstMatch(
        line.text.substring(match.offset + match.length, end),
      );
      // 비율을 국가 앞에 적는 카드(`45% ecuador …`)를 위해 앞 구간도 본다.
      // 줄의 첫 번째 국가에만 적용한다 — 두 번째부터는 "앞 구간"이 직전 국가의
      // "뒤 구간"과 같은 span이라, 허용하면 앞 성분의 비율을 그대로 훔친다.
      var ratioBeforeCountry = false;
      if (ratioMatch == null && i == 0) {
        // 앞 구간에서는 **마지막** 매치를 쓴다 — 국가에 가장 가까운 비율이 그
        // 성분의 것이다. 뒤 구간은 국가 바로 뒤에서 시작하므로 첫 매치가 곧
        // 가장 가까운 것이지만, 앞 구간은 방향이 반대다.
        final before = line.text.substring(0, match.offset);
        for (final candidate in ratioPattern.allMatches(before)) {
          // 가장 가까워도 국가와 붙어 있지 않으면 이 성분의 비율이 아니다 —
          // 비율과 국가 사이에 글자가 끼면(`Sale 30% off Ethiopia`) 그 `%`는
          // 판촉·품질 표기다. 비율은 `_hasComponentEvidence`를 혼자 성립시키고
          // 취향 대시보드의 원산지 가중치까지 흔들어서, 틀린 값의 대가가 크다.
          if (_onlySeparators.hasMatch(before.substring(candidate.end))) {
            ratioMatch = candidate;
            ratioBeforeCountry = true;
          }
        }
      }
      final mention = _CountryMention(
        lineIndex: lineIndex,
        textOffset: match.offset,
        matchLength: match.length,
        country: match.country,
        ratio: ratioMatch == null ? null : int.parse(ratioMatch.group(1)!),
        ratioBeforeCountry: ratioBeforeCountry,
        line: line,
      );
      final duplicate = mentions.any(
        (existing) =>
            existing.country == mention.country &&
            existing.textOffset == mention.textOffset &&
            existing.line.text == mention.line.text &&
            existing.line.left == mention.line.left &&
            existing.line.top == mention.line.top &&
            existing.line.right == mention.line.right &&
            existing.line.bottom == mention.line.bottom,
      );
      if (!duplicate) mentions.add(mention);
    }
  }
  mentions.sort((a, b) {
    final lineOrder = a.lineIndex.compareTo(b.lineIndex);
    return lineOrder != 0 ? lineOrder : a.textOffset.compareTo(b.textOffset);
  });
  return mentions;
}

List<_CountryMatch> _matchesIn(String text) {
  final lower = text.toLowerCase();
  final entries = countryKeywords.entries.toList()
    ..sort((a, b) => b.key.length.compareTo(a.key.length));
  final matches = <_CountryMatch>[];
  for (final entry in entries) {
    var start = 0;
    while (start < lower.length) {
      final offset = lower.indexOf(entry.key, start);
      if (offset < 0) break;
      final end = offset + entry.key.length;
      final overlaps = matches.any(
        (match) => offset < match.offset + match.length && end > match.offset,
      );
      if (!overlaps) {
        matches.add(_CountryMatch(offset, entry.key.length, entry.value));
      }
      start = offset + entry.key.length;
    }
  }
  matches.sort((a, b) => a.offset.compareTo(b.offset));
  return matches;
}

List<_CountryMention> _collapseTitleDuplicates(
  List<_CountryMention> mentions,
  List<OcrLine> lines,
) {
  final removed = <_CountryMention>{};
  for (var i = 0; i < mentions.length; i++) {
    final title = mentions[i];
    for (var j = i + 1; j < mentions.length; j++) {
      final structured = mentions[j];
      // 비율을 가진 언급은 진짜 성분 행이지 제목 중복이 아니다 — 그게 이
      // 조건의 뜻이다. 단 **국가 앞**에서 읽은 비율은 제목 쪽에서 그 뜻을
      // 가지지 못한다. 포장에 가장 흔한 제목 문구 `100% <국가>`가 그 모양을
      // 그대로 만들어내기 때문이다. 그래서 제목 쪽에서만 앞 구간 출처를
      // 무시한다. 접기는 **제목**을 지우므로 구조화된 쪽의 앞 구간 비율은
      // 살아남고, 그쪽까지 무시할 이유가 없다.
      if (title.country == structured.country &&
          (title.ratio == null || title.ratioBeforeCountry) &&
          structured.ratio == null &&
          title.lineIndex != structured.lineIndex &&
          !_hasRepeatedTopologyPair(title, structured, lines) &&
          _isTitleBefore(title, structured, lines) &&
          _isStructuredCountry(structured, lines)) {
        removed.add(title);
        break;
      }
    }
  }
  return mentions.where((mention) => !removed.contains(mention)).toList();
}

final _hangul = RegExp(r'[가-힣]');

/// 한/영 병기 성분 행 — 한글 줄 바로 아래 영문 줄(또는 그 반대)이 같은 국가로
/// 시작하면 두 줄은 성분 하나다(`에티오피아 리무 게라 가토 내추럴` /
/// `Ethiopia Limu Gera Gato Natural`). 접지 않으면 국가마다 성분이 둘씩 생긴다.
///
/// 같은 국가가 **같은 언어로** 붙어 있으면 접지 않는다 — 한 원산지의 두 가공
/// 성분(`Ethiopia Natural 60%` / `Ethiopia Washed 40%`)이 그 모양이다. 언어가
/// 달라도 두 줄의 비율이나 가공이 서로 다르면 별개 성분이다. 앞 줄을 남기고
/// 뒤 줄은 `partnerLine`으로 붙이며, 비율은 어느 쪽에서 왔든 합친다.
/// 쌍은 순서대로 한 번씩만 만든다 — 그래서 한 성분의 영문 줄이 다음 성분의
/// 한글 줄과 다시 묶이지 않는다.
List<_CountryMention> _mergeBilingualPairs(
  List<_CountryMention> mentions,
  List<OcrLine> lines,
) {
  final merged = <_CountryMention>[];
  for (var i = 0; i < mentions.length; i++) {
    final upper = mentions[i];
    final lower = i + 1 < mentions.length ? mentions[i + 1] : null;
    if (lower == null || !_isBilingualPair(upper, lower, lines)) {
      merged.add(upper);
      continue;
    }
    final ratioFromLower = upper.ratio == null;
    merged.add(
      _CountryMention(
        lineIndex: upper.lineIndex,
        textOffset: upper.textOffset,
        matchLength: upper.matchLength,
        country: upper.country,
        ratio: upper.ratio ?? lower.ratio,
        ratioBeforeCountry: ratioFromLower
            ? lower.ratioBeforeCountry
            : upper.ratioBeforeCountry,
        line: upper.line,
        partnerLine: lower.line,
      ),
    );
    i++;
  }
  return merged;
}

bool _isBilingualPair(
  _CountryMention upper,
  _CountryMention lower,
  List<OcrLine> lines,
) {
  if (upper.country != lower.country) return false;
  bool isHangul(_CountryMention mention) => _hangul.hasMatch(
    mention.line.text.substring(
      mention.textOffset,
      mention.textOffset + mention.matchLength,
    ),
  );
  if (isHangul(upper) == isHangul(lower)) return false;
  final upperBlock = _textBlock(upper.line, lines);
  final lowerBlock = _textBlock(lower.line, lines);
  // 두 언어판이 서로 다른 값을 적고 있으면 병기가 아니라 별개 성분이다.
  final upperProcess = _boundedProcessMatch(upperBlock.text);
  final lowerProcess = _boundedProcessMatch(lowerBlock.text);
  final ratioConflict =
      upper.ratio != null && lower.ratio != null && upper.ratio != lower.ratio;
  final processConflict =
      upperProcess != null &&
      lowerProcess != null &&
      upperProcess != lowerProcess;
  if (ratioConflict || processConflict) return false;
  final a = upper.line;
  final b = lower.line;
  final height = a.height > b.height ? a.height : b.height;
  // 앞 언어판 블록(줄바꿈된 이어지는 줄 포함)과 뒤 언어판 줄 사이의 세로 간격.
  // 겹치면 음수다.
  final gap = b.top >= a.top
      ? b.top - upperBlock.bottom
      : a.top - lowerBlock.bottom;
  return height > 0 && gap <= height;
}

/// 줄과, 그 바로 아래에 붙어 이어지는 국가 없는 줄들 — 한 항목이 두 줄로
/// 줄바꿈된 경우(`에티오피아 시다마 벤사 하마쇼` / `코코세 74158 내추럴`).
({String text, double bottom}) _textBlock(OcrLine line, List<OcrLine> lines) {
  var text = line.text;
  var bottom = line.bottom;
  var last = line;
  while (true) {
    OcrLine? next;
    for (final other in lines) {
      if (identical(other, last) ||
          !_hasGeometry(other) ||
          // 탐색은 아래로만 내려가야 끝난다 — `<`면 같은 높이에 겹친 상자 둘
          // 사이를 영원히 오간다.
          other.top <= last.top ||
          other.top - last.bottom > 0.5 * last.height ||
          other.left > last.right ||
          other.right < last.left ||
          _matchesIn(other.text).isNotEmpty) {
        continue;
      }
      if (next == null || other.top < next.top) next = other;
    }
    if (next == null) break;
    text = '$text\n${next.text}';
    bottom = next.bottom;
    last = next;
  }
  return (text: text, bottom: bottom);
}

bool _isTitleBefore(
  _CountryMention first,
  _CountryMention later,
  List<OcrLine> lines,
) {
  if (first.lineIndex >= later.lineIndex) {
    return false;
  }
  if (_hasGeometry(first.line) &&
      _hasGeometry(later.line) &&
      first.line.top >= later.line.top) {
    return false;
  }
  final remainder = first.line.text.replaceRange(
    first.textOffset,
    first.textOffset + first.matchLength,
    '',
  );
  final hasDescription = remainder
      .replaceAll(RegExp(r'[\s\-–—|/·:：]+'), '')
      .isNotEmpty;
  final isLargerTitle =
      _hasGeometry(first.line) &&
      _hasGeometry(later.line) &&
      first.line.height >= 1.5 * later.line.height;
  return hasDescription ||
      isLargerTitle ||
      _hasLocalComponentLabel(later, lines);
}

bool _hasGeometry(OcrLine line) => line.height > 0 && line.right > line.left;

bool _isStructuredCountry(_CountryMention mention, List<OcrLine> lines) {
  final remainder = mention.line.text.replaceRange(
    mention.textOffset,
    mention.textOffset + mention.matchLength,
    '',
  );
  if (remainder.replaceAll(RegExp(r'[\s\-–—|/·:：]+'), '').isEmpty) {
    return true;
  }
  final prefix = mention.line.text.substring(0, mention.textOffset).trim();
  if (_originLabel.hasMatch(prefix)) return true;
  return lines.any((label) {
    if (!_originLabel.hasMatch(label.text.trim()) ||
        label.height <= 0 ||
        mention.line.height <= 0) {
      return false;
    }
    final height = label.height > mention.line.height
        ? label.height
        : mention.line.height;
    return (label.centerY - mention.line.centerY).abs() <= 0.6 * height &&
        label.right <= mention.line.left;
  });
}

bool _hasLocalComponentLabel(_CountryMention mention, List<OcrLine> lines) {
  final prefix = mention.line.text.substring(0, mention.textOffset).trim();
  if (_bareLocalComponentLabel.hasMatch(prefix)) return true;
  for (var i = mention.lineIndex - 1; i >= 0; i--) {
    final label = lines[i];
    if (label.text.trim().isEmpty) continue;
    if (!_bareLocalComponentLabel.hasMatch(label.text.trim())) return false;
    if (!_hasGeometry(label) || !_hasGeometry(mention.line)) return true;
    final height = label.height > mention.line.height
        ? label.height
        : mention.line.height;
    final directlyAbove =
        mention.line.top >= label.bottom &&
        mention.line.top - label.bottom <= 2 * (height > 20 ? height : 20);
    final sameRow =
        (label.centerY - mention.line.centerY).abs() <= 0.6 * height &&
        label.right <= mention.line.left;
    return directlyAbove || sameRow;
  }
  return false;
}

bool _hasLocalLabeledRatio(
  _CountryMention mention,
  List<_CountryMention> mentions,
  List<OcrLine> lines,
) {
  final nextIndexes = mentions
      .where((other) => other.lineIndex > mention.lineIndex)
      .map((other) => other.lineIndex);
  final end = nextIndexes.isEmpty
      ? lines.length
      : nextIndexes.reduce((a, b) => a < b ? a : b);
  var sawBareLabel = false;
  for (var i = mention.lineIndex; i < end; i++) {
    final text = i == mention.lineIndex
        ? lines[i].text.substring(mention.textOffset + mention.matchLength)
        : lines[i].text;
    final trimmed = text.trim();
    if (trimmed.isEmpty) continue;
    if (_ratioLabelPrefix.hasMatch(trimmed)) {
      final value = trimmed.replaceFirst(_ratioLabelPrefix, '');
      if (ratioPattern.hasMatch(value)) return true;
      sawBareLabel = value.isEmpty;
      continue;
    }
    if (sawBareLabel) return ratioPattern.hasMatch(trimmed);
  }
  return false;
}

bool _anchorsRepeat(_CountryMention a, _CountryMention b) {
  if (!_hasGeometry(a.line) ||
      !_hasGeometry(b.line) ||
      !_isCountryAnchorText(a) ||
      !_isCountryAnchorText(b)) {
    return false;
  }
  final height = a.line.height > b.line.height ? a.line.height : b.line.height;
  final widthA = a.line.right - a.line.left;
  final widthB = b.line.right - b.line.left;
  final width = widthA > widthB ? widthA : widthB;
  final scale = height > 20 ? height : 20.0;
  final sameColumn =
      (a.line.left - b.line.left).abs() <= 2 * scale &&
      (a.line.centerY - b.line.centerY).abs() <= 6 * scale;
  final sameRow =
      _sameRepeatedRow(a, b) &&
      (((a.line.left + a.line.right) / 2) - ((b.line.left + b.line.right) / 2))
              .abs() <=
          6 * (width > scale ? width : scale);
  return sameColumn || sameRow;
}

bool _sameRepeatedRow(_CountryMention a, _CountryMention b) {
  final height = a.line.height > b.line.height ? a.line.height : b.line.height;
  return (a.line.centerY - b.line.centerY).abs() <= 0.6 * height;
}

bool _hasRepeatedTopology(
  _CountryMention mention,
  List<_CountryMention> mentions,
  List<OcrLine> lines,
) => mentions.any(
  (other) =>
      !identical(other, mention) &&
      other.lineIndex != mention.lineIndex &&
      _hasRepeatedTopologyPair(mention, other, lines),
);

/// 앵커 줄 자체가 성분 데이터를 품고 있는가 — 국가 이름을 뺀 나머지에 비율이나
/// 가공이 있으면 그 줄 하나가 성분 행이다. 값을 별도 줄로 빼지 않고 한 줄에
/// 다 적는 카드(`45% ecuador meridiano, typica mejorado, washed`)를 위한 것.
bool _hasInlineComponentData(_CountryMention mention) {
  final rest = mention.line.text.replaceRange(
    mention.textOffset,
    mention.textOffset + mention.matchLength,
    ' ',
  );
  return ratioPattern.hasMatch(rest) || _boundedProcessMatch(rest) != null;
}

/// 단어 경계가 선 가공 키워드 중 가장 앞의 것. 부분 문자열(`naturally`·
/// `honeyed`)은 산문이지 가공 표기가 아니다 — `firstProcessMatch`는 `indexOf`라
/// 이 둘을 못 가린다. `_hasInlineComponentData`는 줄머리 국가만 같은 열에 있으면
/// 성립하므로, 여기서 막지 않으면 맛 묘사 두 줄이 블렌드가 된다.
Process? _boundedProcessMatch(String text) {
  final lower = text.toLowerCase();
  final letter = RegExp(r'[a-z]');
  Process? best;
  var bestIndex = lower.length;
  for (final entry in processKeywords.entries) {
    final i = lower.indexOf(entry.key);
    if (i < 0 || i >= bestIndex) continue;
    final before = i == 0 ? '' : lower[i - 1];
    final end = i + entry.key.length;
    final after = end >= lower.length ? '' : lower[end];
    if (!letter.hasMatch(before) && !letter.hasMatch(after)) {
      best = entry.value;
      bestIndex = i;
    }
  }
  return best;
}

bool _hasRepeatedTopologyPair(
  _CountryMention a,
  _CountryMention b,
  List<OcrLine> lines,
) {
  if (!_anchorsRepeat(a, b)) return false;
  if (_sameRepeatedRow(a, b)) return true;
  final bothLocallyLabeled =
      _hasLocalComponentLabel(a, lines) && _hasLocalComponentLabel(b, lines);
  // `_hasParallelComponentValues`는 값이 **별도 줄**로 평행하게 놓일 때만
  // 성립한다. 값이 앵커 줄 안에 인라인으로 들어가는 카드를 위해 갈래를 하나 더
  // 둔다. `_anchorsRepeat`가 같은 열과 국가 앵커 텍스트를 이미 요구하므로
  // 무관한 두 줄이 여기로 붙지는 않는다.
  return bothLocallyLabeled ||
      _hasParallelComponentValues(a, b, lines) ||
      (_hasInlineComponentData(a) && _hasInlineComponentData(b));
}

bool _hasParallelComponentValues(
  _CountryMention a,
  _CountryMention b,
  List<OcrLine> lines,
) {
  final height = a.line.height > b.line.height ? a.line.height : b.line.height;
  final scale = height > 20 ? height : 20.0;
  final offsets = <List<double>>[<double>[], <double>[]];
  for (final line in lines) {
    if (!_isTopologyValue(line, lines, a, b)) continue;
    final owner = _ownerForLine(line, [a, b], lines);
    if (owner == null) continue;
    final anchor = owner == 0 ? a : b;
    final offset = line.centerY - anchor.line.centerY;
    if (offset < -scale || offset > 6 * scale) continue;
    offsets[owner].add(offset);
  }
  return offsets[0].any(
    (first) =>
        offsets[1].any((second) => (first - second).abs() <= 1.5 * scale),
  );
}

bool _isTopologyValue(
  OcrLine line,
  List<OcrLine> lines,
  _CountryMention a,
  _CountryMention b,
) {
  if (!_hasGeometry(line) ||
      identical(line, a.line) ||
      identical(line, b.line)) {
    return false;
  }
  final text = line.text.trim();
  if (text.isEmpty ||
      _matchesIn(text).isNotEmpty ||
      _isAnyFieldLabel(text) ||
      _nonRegionLabel.hasMatch(text) ||
      _nonComponentTableText.hasMatch(text) ||
      text.contains(':') ||
      _isClaimedByGlobalLabel(line, lines)) {
    return false;
  }
  return firstProcessMatch(text) != null ||
      ratioPattern.hasMatch(text) ||
      _unlabeledRegion(text) != null;
}

/// `_isCountryAnchorText` ① 갈래 전용 접두 잡음. 기존 문자군에 `%`와 `.`을 더해
/// `45% `·`info. ` 같은 선행 표기를 지운다. ② 갈래는 `ratioPattern`으로 이미
/// 비율을 지우므로 기존 문자군을 그대로 쓴다 — 넓히면 오탐만 는다.
final _anchorPrefixNoise = RegExp(r'[\s\-–—|/·,:：()\[\]#\d%.]+');

/// 성분 줄 앞에 붙는 섹션 라벨 — `info. 45% ethiopia …`의 `info.`.
/// `_bareLocalComponentLabel`은 줄 전체가 라벨인 경우를 보고, 이건 접두만 본다.
final _leadingComponentLabel = RegExp(
  r'^(?:info|origin|원산지|생산지|component|구성|blend|블렌드)\s*[.:：·\-]?\s*',
  caseSensitive: false,
);

bool _isCountryAnchorText(_CountryMention mention) {
  // ① 국가가 줄 머리에 오면 앵커 — `Ethiopia Sidama Bensa Keramo Ako`처럼 국가
  //    뒤에 농장·지역·등급이 붙는 성분 줄을 살린다. 앵커가 됐다고 성분이 되는
  //    건 아니다. `_hasComponentEvidence`가 여전히 비율이나 반복 토폴로지를
  //    요구하고, 반복 토폴로지는 같은 열의 앵커가 둘 이상이어야 성립한다.
  //    접두의 섹션 라벨(`info.`)과 선행 비율(`45% `)도 걷어낸다 — 비율을 국가
  //    앞에 적는 카드가 있다. 라벨을 지운 뒤에도 글자가 남으면 앵커가 아니다.
  final prefix = mention.line.text
      .substring(0, mention.textOffset)
      .replaceFirst(_leadingComponentLabel, '');
  if (prefix.replaceAll(_anchorPrefixNoise, '').isEmpty) {
    return true;
  }
  // ② 기존: 국가·비율·라벨을 빼고 남은 글자가 없으면 앵커.
  var remainder = mention.line.text.replaceRange(
    mention.textOffset,
    mention.textOffset + mention.matchLength,
    ' ',
  );
  remainder = remainder
      .replaceAll(ratioPattern, ' ')
      .replaceFirst(_bareLocalComponentLabel, ' ')
      .replaceAll(RegExp(r'[\s\-–—|/·,:：()\[\]#\d]+'), '');
  return remainder.isEmpty;
}

OcrComponentDraft _componentFor(
  List<OcrLine> lines,
  List<_CountryMention> mentions,
  int index,
) {
  final mention = mentions[index];
  final segment = _segmentTexts(lines, mentions, index);
  final labeledProcess = _labeledProcess(segment);
  final hasLocalSection = _hasLocalComponentLabel(mention, lines);
  final sequentialRegion = _firstRegion(
    segment,
    labeledProcess?.valueIndexes ?? const {},
  );
  final sequentialProcess =
      labeledProcess?.process ?? firstProcessMatch(segment.join('\n'));
  final spatialRegion = _spatialFieldValue(
    lines,
    mentions,
    index,
    _ComponentField.region,
  );
  final spatialProcess = _spatialFieldValue(
    lines,
    mentions,
    index,
    _ComponentField.process,
  );
  final spatialRatio = _spatialFieldValue(
    lines,
    mentions,
    index,
    _ComponentField.ratio,
  );
  final nearbyRatio = _nearbyStandaloneRatio(mention, mentions, lines);
  final unlabeled = _unlabeledSpatialFields(lines, mentions, index);
  final useSequentialFields = hasLocalSection || !unlabeled.hasLayout;
  // 반복 배치에서는 순차 필드를 버리지만, 앵커 줄(과 그 병기 줄) 안에 국가와
  // 함께 적힌 가공(`45% ecuador meridiano, washed`)은 그 성분의 것이 확실하다.
  // 표 후보는 국가가 든 줄을 제외하므로 여기서 따로 읽지 않으면 사라진다.
  final partner = mention.partnerLine;
  final anchorProcess =
      _boundedProcessMatch(segment.first) ??
      (partner == null ? null : _boundedProcessMatch(partner.text));
  final useSequentialRegion =
      hasLocalSection || (!unlabeled.hasLayout && mentions.length > 1);
  final sequentialRatio = hasLocalSection
      ? _leadingRatio(segment) ?? _labeledRatio(segment)
      : _labeledRatio(segment);
  return OcrComponentDraft(
    country: mention.country,
    // 라벨 없는 표 배치(`_repeatedLayout`)에서는 지역을 채우지 않는다. 국가 옆
    // 줄이 지역인지 농장·품종·생산자·맛 묘사인지 좌표로는 가릴 수 없어서, 실카드
    // 코퍼스에서 이 경로가 채운 지역은 하나도 맞지 않았다(농장 `Vista al Valle`,
    // 컵노트 조각, `bio control 70940%`). 그 줄은 칩으로 남아 사용자가 배정한다.
    region: spatialRegion != null
        ? _cleanRegion(spatialRegion)
        : (useSequentialRegion ? sequentialRegion : null),
    process: spatialProcess != null
        ? _labeledProcessValue(spatialProcess)
        : useSequentialFields
        ? unlabeled.process ?? sequentialProcess
        : anchorProcess ?? unlabeled.process,
    ratioPercent:
        mention.ratio ??
        nearbyRatio ??
        (spatialRatio == null
            ? unlabeled.ratioPercent ??
                  (useSequentialFields ? sequentialRatio : null)
            : _ratioFrom(spatialRatio)),
  );
}

enum _ComponentField { region, process, ratio }

class _RepeatedLayout {
  final bool horizontal;
  final double minTop;
  final double maxBottom;
  final double maxHeight;
  final double maxWidth;

  const _RepeatedLayout({
    required this.horizontal,
    required this.minTop,
    required this.maxBottom,
    required this.maxHeight,
    required this.maxWidth,
  });
}

({bool hasLayout, Process? process, int? ratioPercent}) _unlabeledSpatialFields(
  List<OcrLine> lines,
  List<_CountryMention> mentions,
  int ownerIndex,
) {
  final layout = _repeatedLayout(mentions);
  if (layout == null) {
    return (hasLayout: false, process: null, ratioPercent: null);
  }
  final candidates = <OcrLine>[
    for (final line in lines)
      if (_isUnlabeledTableCandidate(line, lines, mentions, layout) &&
          _ownerForLine(line, mentions, lines) == ownerIndex)
        line,
  ];

  Process? process;
  for (final candidate in candidates) {
    process ??= firstProcessMatch(candidate.text);
  }
  int? ratio;
  for (final candidate in candidates) {
    ratio ??= _ratioFrom(candidate.text);
  }
  return (hasLayout: true, process: process, ratioPercent: ratio);
}

_RepeatedLayout? _repeatedLayout(List<_CountryMention> mentions) {
  final geometric = mentions.where((mention) => _hasGeometry(mention.line));
  if (geometric.length < 2) return null;
  final xs = geometric.map(
    (mention) => (mention.line.left + mention.line.right) / 2,
  );
  final ys = geometric.map((mention) => mention.line.centerY);
  final minX = xs.reduce((a, b) => a < b ? a : b);
  final maxX = xs.reduce((a, b) => a > b ? a : b);
  final minY = ys.reduce((a, b) => a < b ? a : b);
  final maxY = ys.reduce((a, b) => a > b ? a : b);
  return _RepeatedLayout(
    horizontal: maxX - minX > maxY - minY,
    minTop: geometric
        .map((mention) => mention.line.top)
        .reduce((a, b) => a < b ? a : b),
    maxBottom: geometric
        .map((mention) => mention.line.bottom)
        .reduce((a, b) => a > b ? a : b),
    maxHeight: geometric
        .map((mention) => mention.line.height)
        .reduce((a, b) => a > b ? a : b),
    maxWidth: geometric
        .map((mention) => mention.line.right - mention.line.left)
        .reduce((a, b) => a > b ? a : b),
  );
}

final _nonComponentTableText = RegExp(
  r'\b(?:blend(?:ing)?|roast(?:ed|er|ing)?|notes?|coffee|variety|altitude|'
  r'product|name)\b',
  caseSensitive: false,
);

bool _isUnlabeledTableCandidate(
  OcrLine line,
  List<OcrLine> lines,
  List<_CountryMention> mentions,
  _RepeatedLayout layout,
) {
  final text = line.text.trim();
  if (!_hasGeometry(line) ||
      text.isEmpty ||
      _matchesIn(text).isNotEmpty ||
      _isAnyFieldLabel(text) ||
      _nonRegionLabel.hasMatch(text) ||
      _nonComponentTableText.hasMatch(text) ||
      text.contains(':') ||
      _isClaimedByFieldLabel(line, lines)) {
    return false;
  }
  if (mentions.any((mention) => identical(mention.line, line))) return false;

  if (layout.horizontal) {
    if (line.top < layout.minTop - layout.maxHeight ||
        line.bottom > layout.maxBottom + 8 * layout.maxHeight) {
      return false;
    }
    final centerX = (line.left + line.right) / 2;
    final nearest = mentions
        .where((mention) => _hasGeometry(mention.line))
        .map(
          (mention) =>
              (centerX - (mention.line.left + mention.line.right) / 2).abs(),
        )
        .reduce((a, b) => a < b ? a : b);
    final tolerance = layout.maxWidth * 1.5 > 3 * layout.maxHeight
        ? layout.maxWidth * 1.5
        : 3 * layout.maxHeight;
    return nearest <= tolerance;
  }
  return line.top >= layout.minTop - layout.maxHeight &&
      line.bottom <= layout.maxBottom + 4 * layout.maxHeight;
}

bool _isClaimedByFieldLabel(OcrLine candidate, List<OcrLine> lines) {
  for (final label in lines) {
    final text = label.text.trim();
    if (identical(label, candidate) ||
        !_hasGeometry(label) ||
        _bareLocalComponentLabel.hasMatch(text) ||
        (!_isAnyFieldLabel(text) && !_nonRegionLabel.hasMatch(text))) {
      continue;
    }
    if (_sameVisualRow(label, candidate) && candidate.left >= label.right) {
      return true;
    }
    if (_sameVisualColumn(label, candidate) &&
        candidate.top >= label.bottom &&
        candidate.top - label.bottom <= 4 * label.height) {
      return true;
    }
  }
  return false;
}

bool _isClaimedByGlobalLabel(OcrLine candidate, List<OcrLine> lines) {
  for (final label in lines) {
    final text = label.text.trim();
    if (identical(label, candidate) ||
        !_hasGeometry(label) ||
        !_nonRegionLabel.hasMatch(text) ||
        _isAnyFieldLabel(text) ||
        _bareLocalComponentLabel.hasMatch(text)) {
      continue;
    }
    if (_sameVisualRow(label, candidate) && candidate.left >= label.right) {
      return true;
    }
    if (_sameVisualColumn(label, candidate) &&
        candidate.top >= label.bottom &&
        candidate.top - label.bottom <= 4 * label.height) {
      return true;
    }
  }
  return false;
}

String? _unlabeledRegion(String text) {
  var value = text.trim();
  for (final process in processKeywords.keys) {
    value = value.replaceAll(
      RegExp(RegExp.escape(process), caseSensitive: false),
      ' ',
    );
  }
  value = value
      .replaceAll(ratioPattern, ' ')
      .replaceAll(RegExp(r'[/|·,;:：()\[\]]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (value.isEmpty || value.split(' ').length > 4) return null;
  return value;
}

RegExp _fieldLabel(_ComponentField field) => switch (field) {
  _ComponentField.region => _regionLabelPrefix,
  _ComponentField.process => _processLabelPrefix,
  _ComponentField.ratio => _ratioLabelPrefix,
};

String? _spatialFieldValue(
  List<OcrLine> lines,
  List<_CountryMention> mentions,
  int ownerIndex,
  _ComponentField field,
) {
  final ordered = _orderedRepeatedFieldValue(
    lines,
    mentions,
    ownerIndex,
    field,
  );
  if (ordered != null) return ordered;

  final labelPattern = _fieldLabel(field);
  for (final label in lines) {
    if (labelPattern.firstMatch(label.text.trim()) == null) continue;
    for (final value in _fieldValuesForLabel(lines, label, field)) {
      if (_ownerForLine(value.ownerLine, mentions, lines) == ownerIndex) {
        return value.text;
      }
    }
  }
  return null;
}

String? _orderedRepeatedFieldValue(
  List<OcrLine> lines,
  List<_CountryMention> mentions,
  int ownerIndex,
  _ComponentField field,
) {
  final layout = _repeatedLayout(mentions);
  if (layout == null ||
      mentions.any((mention) => !_hasGeometry(mention.line))) {
    return null;
  }

  final entries = <({OcrLine label, OcrLine ownerLine, String text})>[];
  final valueLines = <OcrLine>{};
  final labelPattern = _fieldLabel(field);
  for (final label in lines) {
    if (labelPattern.firstMatch(label.text.trim()) == null) continue;
    final values = _fieldValuesForLabel(lines, label, field);
    if (values.length != 1) return null;
    final value = values.single;
    if (!valueLines.add(value.ownerLine)) return null;
    entries.add((label: label, ownerLine: value.ownerLine, text: value.text));
  }
  if (entries.length != mentions.length) return null;

  double axis(OcrLine line) =>
      layout.horizontal ? (line.left + line.right) / 2 : line.centerY;
  final orderedOwners = [
    for (var i = 0; i < mentions.length; i++)
      (index: i, line: mentions[i].line),
  ]..sort((a, b) => axis(a.line).compareTo(axis(b.line)));
  entries.sort((a, b) => axis(a.label).compareTo(axis(b.label)));

  final position = orderedOwners.indexWhere(
    (entry) => entry.index == ownerIndex,
  );
  return position < 0 ? null : entries[position].text;
}

List<({OcrLine ownerLine, String text})> _fieldValuesForLabel(
  List<OcrLine> lines,
  OcrLine label,
  _ComponentField field,
) {
  if (!_hasGeometry(label)) return const [];
  final match = _fieldLabel(field).firstMatch(label.text.trim());
  if (match == null) return const [];
  final inlineValue = label.text.trim().substring(match.end).trim();
  if (inlineValue.isNotEmpty && _isFieldValue(inlineValue, field)) {
    return [(ownerLine: label, text: inlineValue)];
  }

  final rowLabels = lines.where(
    (other) =>
        !identical(other, label) &&
        _hasGeometry(other) &&
        _sameVisualRow(label, other) &&
        _isAnyFieldLabel(other.text),
  );
  var rightBoundary = double.infinity;
  for (final other in rowLabels) {
    if (other.left >= label.right && other.left < rightBoundary) {
      rightBoundary = other.left;
    }
  }
  final rowValues = [
    for (final candidate in lines)
      if (!identical(candidate, label) &&
          _hasGeometry(candidate) &&
          _sameVisualRow(label, candidate) &&
          candidate.left >= label.right &&
          candidate.left < rightBoundary &&
          _isFieldValue(candidate.text, field))
        (ownerLine: candidate, text: candidate.text.trim()),
  ];
  if (rowValues.isNotEmpty) return rowValues;

  var bottomBoundary = double.infinity;
  for (final other in lines) {
    if (identical(other, label) ||
        !_hasGeometry(other) ||
        !_isAnyFieldLabel(other.text) ||
        other.top < label.bottom ||
        !_sameVisualColumn(label, other)) {
      continue;
    }
    if (other.top < bottomBoundary) bottomBoundary = other.top;
  }
  return [
    for (final candidate in lines)
      if (!identical(candidate, label) &&
          _hasGeometry(candidate) &&
          candidate.top >= label.bottom &&
          candidate.top < bottomBoundary &&
          _sameVisualColumn(label, candidate) &&
          _isFieldValue(candidate.text, field))
        (ownerLine: candidate, text: candidate.text.trim()),
  ];
}

bool _sameVisualRow(OcrLine a, OcrLine b) {
  final height = a.height > b.height ? a.height : b.height;
  return height > 0 && (a.centerY - b.centerY).abs() <= 0.6 * height;
}

bool _sameVisualColumn(OcrLine a, OcrLine b) {
  final widthA = a.right - a.left;
  final widthB = b.right - b.left;
  final tolerance = (widthA > widthB ? widthA : widthB).clamp(20, 120);
  return (((a.left + a.right) / 2) - ((b.left + b.right) / 2)).abs() <=
      tolerance;
}

int? _ownerForLine(
  OcrLine value,
  List<_CountryMention> mentions, [
  List<OcrLine>? lines,
]) {
  final explicit = lines == null
      ? null
      : _numberedSectionAnchors(lines, mentions);
  final geometric =
      explicit ??
      <(int, OcrLine)>[
        for (var i = 0; i < mentions.length; i++)
          if (_hasGeometry(mentions[i].line)) (i, mentions[i].line),
      ];
  if (_hasGeometry(value) && geometric.isNotEmpty) {
    final xs = geometric.map((entry) => (entry.$2.left + entry.$2.right) / 2);
    final ys = geometric.map((entry) => entry.$2.centerY);
    final xSpread = xs.reduce((a, b) => a < b ? a : b);
    final xMax = xs.reduce((a, b) => a > b ? a : b);
    final ySpread = ys.reduce((a, b) => a < b ? a : b);
    final yMax = ys.reduce((a, b) => a > b ? a : b);
    final horizontal = xMax - xSpread > yMax - ySpread;
    final valueAxis = horizontal
        ? (value.left + value.right) / 2
        : value.centerY;
    int? best;
    var bestDistance = double.infinity;
    var secondDistance = double.infinity;
    for (final entry in geometric) {
      final anchorAxis = horizontal
          ? (entry.$2.left + entry.$2.right) / 2
          : entry.$2.centerY;
      final distance = (valueAxis - anchorAxis).abs();
      if (distance < bestDistance) {
        secondDistance = bestDistance;
        best = entry.$1;
        bestDistance = distance;
      } else if (distance < secondDistance) {
        secondDistance = distance;
      }
    }
    // ML Kit coordinates are fractional; sub-pixel distance differences do
    // not establish ownership and must not depend on OCR serialization order.
    if ((secondDistance - bestDistance).abs() <= 0.5) return null;
    return best;
  }
  return null;
}

List<(int, OcrLine)>? _numberedSectionAnchors(
  List<OcrLine> lines,
  List<_CountryMention> mentions,
) {
  final headers = <OcrLine>[
    for (final line in lines)
      if (_hasGeometry(line) &&
          _numberedComponentSectionLabel.hasMatch(line.text.trim()))
        line,
  ];
  final countries = <(int, OcrLine)>[
    for (var i = 0; i < mentions.length; i++)
      if (_hasGeometry(mentions[i].line)) (i, mentions[i].line),
  ];
  if (headers.length < 2 || countries.length < 2) return null;

  final xs = headers.map((line) => (line.left + line.right) / 2);
  final ys = headers.map((line) => line.centerY);
  final horizontal = _axisRange(xs) > _axisRange(ys);
  double axis(OcrLine line) =>
      horizontal ? (line.left + line.right) / 2 : line.centerY;
  headers.sort((a, b) => axis(a).compareTo(axis(b)));
  countries.sort((a, b) => axis(a.$2).compareTo(axis(b.$2)));

  final count = headers.length < countries.length
      ? headers.length
      : countries.length;
  return [for (var i = 0; i < count; i++) (countries[i].$1, headers[i])];
}

double _axisRange(Iterable<double> values) {
  final iterator = values.iterator;
  if (!iterator.moveNext()) return 0;
  var min = iterator.current;
  var max = iterator.current;
  while (iterator.moveNext()) {
    final value = iterator.current;
    if (value < min) min = value;
    if (value > max) max = value;
  }
  return max - min;
}

bool _isAnyFieldLabel(String text) => _ComponentField.values.any(
  (field) => _fieldLabel(field).hasMatch(text.trim()),
);

bool _isFieldValue(String text, _ComponentField field) {
  final trimmed = text.trim();
  if (trimmed.isEmpty ||
      _isAnyFieldLabel(trimmed) ||
      _matchesIn(trimmed).isNotEmpty) {
    return false;
  }
  return switch (field) {
    _ComponentField.region =>
      !_nonRegionLabel.hasMatch(trimmed) &&
          firstProcessMatch(trimmed) == null &&
          !ratioPattern.hasMatch(trimmed),
    _ComponentField.process => !_nonRegionLabel.hasMatch(trimmed),
    _ComponentField.ratio => ratioPattern.hasMatch(trimmed),
  };
}

int? _ratioFrom(String text) {
  final match = ratioPattern.firstMatch(text);
  return match == null ? null : int.parse(match.group(1)!);
}

int? _leadingRatio(List<String> segment) {
  for (final text in segment) {
    final value = text.trim();
    if (value.isEmpty) continue;
    return _ratioFrom(value);
  }
  return null;
}

int? _labeledRatio(List<String> segment) {
  for (var i = 0; i < segment.length; i++) {
    final text = segment[i].trim();
    if (!_ratioLabelPrefix.hasMatch(text)) continue;
    final inline = text.replaceFirst(_ratioLabelPrefix, '');
    final inlineRatio = _ratioFrom(inline);
    if (inlineRatio != null) return inlineRatio;
    if (inline.isNotEmpty) continue;
    for (var valueIndex = i + 1; valueIndex < segment.length; valueIndex++) {
      final value = segment[valueIndex].trim();
      if (value.isEmpty) continue;
      return _ratioFrom(value);
    }
  }
  return null;
}

String? _cleanRegion(String text) {
  var cleaned = text.trim().replaceFirst(_regionLabelPrefix, '').trim();
  return cleaned.isEmpty ? null : cleaned;
}

List<String> _segmentTexts(
  List<OcrLine> lines,
  List<_CountryMention> mentions,
  int index,
) {
  final current = mentions[index];
  final next = index + 1 < mentions.length ? mentions[index + 1] : null;
  final endOnAnchorLine = next != null && next.lineIndex == current.lineIndex
      ? next.textOffset
      : current.line.text.length;
  final texts = <String>[
    current.line.text.substring(
      current.textOffset + current.matchLength,
      endOnAnchorLine,
    ),
  ];
  if (next?.lineIndex == current.lineIndex) return texts;

  final endLine = next?.lineIndex ?? lines.length;
  for (
    var lineIndex = current.lineIndex + 1;
    lineIndex < endLine;
    lineIndex++
  ) {
    texts.add(lines[lineIndex].text);
  }
  return texts;
}

({Process process, Set<int> valueIndexes})? _labeledProcess(
  List<String> segment,
) {
  for (var i = 0; i < segment.length; i++) {
    final text = segment[i].trim();
    final inline = _inlineProcessLabel.firstMatch(text);
    if (inline != null) {
      return (
        process: _labeledProcessValue(inline.group(1)!),
        valueIndexes: {i},
      );
    }
    if (!_bareProcessLabel.hasMatch(text)) continue;
    for (var valueIndex = i + 1; valueIndex < segment.length; valueIndex++) {
      final value = segment[valueIndex].trim();
      if (value.isEmpty) continue;
      if (_nonRegionLabel.hasMatch(value) ||
          _regionLabelPrefix.hasMatch(value)) {
        break;
      }
      return (process: _labeledProcessValue(value), valueIndexes: {valueIndex});
    }
  }
  return null;
}

Process _labeledProcessValue(String value) {
  final normalized = value.toLowerCase().trim();
  for (final entry in processKeywords.entries) {
    if (normalized == entry.key) return entry.value;
  }
  // 한/영 병기 값(`내추럴 Natural`)처럼 가공 키워드만으로 이뤄진 값도 그 가공이다.
  return _standaloneProcess(value) ?? Process.other;
}

String? _firstRegion(List<String> segment, Set<int> excludedIndexes) {
  for (var i = 0; i < segment.length; i++) {
    if (excludedIndexes.contains(i)) continue;
    var text = segment[i];
    text = text.trim();
    if (text.isEmpty || _nonRegionLabel.hasMatch(text)) continue;
    text = text.replaceFirst(_regionLabelPrefix, '');
    for (final country in countryKeywords.keys) {
      text = text.replaceAll(
        RegExp(RegExp.escape(country), caseSensitive: false),
        ' ',
      );
    }
    for (final process in processKeywords.keys) {
      text = text.replaceAll(
        RegExp(RegExp.escape(process), caseSensitive: false),
        ' ',
      );
    }
    text = text
        .replaceAll(ratioPattern, ' ')
        .replaceAll(RegExp(r'[/|·,;:：()\[\]]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (text.isNotEmpty && !_nonRegionLabel.hasMatch(text)) return text;
  }
  return null;
}
