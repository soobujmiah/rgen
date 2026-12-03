import 'package:flutter_test/flutter_test.dart';

import 'package:rgen_app/models/custom_template.dart';
import 'package:rgen_app/services/studio_document_tools.dart';

/// ====================================================================
///  Document-processor tools (inspector, find/replace, arrange, tokens)
/// ====================================================================

CustomTemplate _template({List<StudioElement>? elements, int pages = 1}) {
  return CustomTemplate(
    id: 't1',
    name: 'Test template',
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
    pages: [
      for (var i = 0; i < pages; i++)
        StudioPage(
          id: 'page_$i',
          backgroundType: StudioBackgroundType.blank,
          elements: i == 0
              ? (elements ?? [])
              : [
                  StudioElement(
                    id: 'p${i}_name',
                    type: StudioElementType.text,
                    keyName: 'student_name',
                    label: 'Student Name',
                    x: 0.1,
                    y: 0.1,
                    width: 0.5,
                    height: 0.08,
                  ),
                ],
        ),
    ],
  );
}

StudioElement _text(
  String id, {
  String key = '',
  String label = 'Text',
  String value = '',
  String pattern = '',
  double x = 0.1,
  double y = 0.1,
  double w = 0.4,
  double h = 0.08,
  StudioElementType type = StudioElementType.text,
  String dateFormat = 'dd/MM/yyyy',
  String assetPath = '',
}) =>
    StudioElement(
      id: id,
      type: type,
      keyName: key,
      label: label,
      defaultValue: value,
      pattern: pattern,
      x: x,
      y: y,
      width: w,
      height: h,
      dateFormat: dateFormat,
      assetPath: assetPath,
    );

void main() {
  group('document tokens', () {
    test('{page} and {pages} resolve with the page context', () {
      final e = _text('n', value: 'Page {page} of {pages}');
      expect(
        e.resolveValue(const {}, pageNumber: 2, pageCount: 5),
        'Page 2 of 5',
      );
      expect(e.resolveValue(const {}), 'Page 1 of 1');
    });

    test('{today} and {today:pattern} resolve, unknown braces stay', () {
      final e = _text('d', value: '{today:dd MMM yyyy} / {not_a_token}');
      final out = e.resolveValue(const {}, now: DateTime(2026, 5, 2));
      expect(out, '02 May 2026 / {not_a_token}');
    });

    test('tokens also resolve inside a formula pattern', () {
      final e = _text(
        'p',
        key: 'roll',
        pattern: 'Roll {roll} — page {page}/{pages}',
      );
      expect(
        e.resolveValue({'roll': '42'}, pageNumber: 1, pageCount: 3),
        'Roll 42 — page 1/3',
      );
    });

    test('tokens are detected for the properties sheet', () {
      expect(StudioElement.hasDocumentTokens('Page {page}'), isTrue);
      expect(StudioElement.hasDocumentTokens('{today:dd/MM/yyyy}'), isTrue);
      expect(StudioElement.hasDocumentTokens('no tokens here'), isFalse);
    });
  });

  group('find & replace', () {
    test('finds matching labels, keys, values and patterns', () {
      final template = _template(elements: [
        _text('a', key: 'student_name', label: 'Student Name'),
        _text('b', key: 'roll', label: 'Roll', pattern: 'Roll {roll}'),
        _text('c', key: 'note', label: 'Note', value: 'Roll number'),
      ]);
      final hits = StudioDocumentTools.find(template, 'roll');
      expect(hits.map((h) => h.elementId).toSet(), {'b', 'c'});
    });

    test('replaceAll rewrites values and keeps keys consistent', () {
      final template = _template(elements: [
        _text('a', key: 'student_name', label: 'Student Name'),
        _text('b', key: 'student_name', label: 'Name again'),
      ]);
      final edits = StudioDocumentTools.replaceAll(template, 'student', 'learner');
      expect(edits, 2);
      expect(
        template.allElements.map((e) => e.keyName).toSet(),
        {'learner_name'},
      );
    });

    test('replaceAll can skip keys entirely', () {
      final template = _template(elements: [
        _text('a', key: 'student_name', label: 'Student Name'),
      ]);
      StudioDocumentTools.replaceAll(
        template,
        'Student',
        'Learner',
        includeKeys: false,
      );
      expect(template.allElements.first.keyName, 'student_name');
      expect(template.allElements.first.label, 'Learner Name');
    });

    test('match case is respected', () {
      final template = _template(elements: [
        _text('a', key: 'roll', label: 'Roll'),
      ]);
      expect(
        StudioDocumentTools.find(template, 'ROLL', matchCase: true),
        isEmpty,
      );
      expect(
        StudioDocumentTools.find(template, 'ROLL'),
        hasLength(1),
      );
    });
  });

  group('arrange', () {
    test('alignSelection lines up the left edges', () {
      final elements = [
        _text('b', x: 0.30),
        _text('a', x: 0.10),
        _text('c', x: 0.55),
      ];
      StudioDocumentTools.alignSelection(elements, 'left');
      expect(elements.map((e) => e.x).toSet(), {0.10});
    });

    test('alignSelection does not touch locked elements', () {
      final locked = _text('lock', x: 0.7)..locked = true;
      final free = _text('free', x: 0.1);
      StudioDocumentTools.alignSelection([locked, free], 'left');
      expect(locked.x, 0.7);
    });

    test('distributeSelection keeps equal gaps between the outer boxes', () {
      final elements = [
        _text('a', x: 0.05, w: 0.1, h: 0.05),
        _text('b', x: 0.30, w: 0.1, h: 0.05),
        _text('c', x: 0.50, w: 0.1, h: 0.05),
        _text('d', x: 0.80, w: 0.1, h: 0.05),
      ];
      StudioDocumentTools.distributeSelection(elements, horizontal: true);
      final sorted = elements.map((e) => e.x).toList()..sort();
      final gaps = <double>[];
      for (var i = 0; i < sorted.length - 1; i++) {
        gaps.add(sorted[i + 1] - sorted[i]);
      }
      for (final gap in gaps) {
        expect(gap, closeTo(gaps.first, 1e-9));
      }
    });
  });

  group('inspector', () {
    test('reports missing keys, clipped boxes and broken images', () {
      final template = _template(elements: [
        _text('nokey', key: '', label: 'Student Name'),
        _text('off', key: 'roll', x: 0.95, w: 0.4),
        _text(
          'img',
          key: 'photo',
          label: 'Photo',
          type: StudioElementType.photo,
          assetPath: 'missing.png',
        ),
      ]);
      final issues = StudioDocumentTools.inspect(
        template,
        assetExists: (_) => false,
      );
      final titles = issues.map((i) => i.title).join(' | ');
      expect(titles, contains('has no data key'));
      expect(titles, contains('partly off the page'));
      expect(titles, contains('image is missing'));
      expect(
        issues.where((i) => i.autoFixable).map((i) => i.elementId),
        containsAll(['nokey', 'off']),
      );
    });

    test('token-only text boxes are not reported as missing keys', () {
      final template = _template(elements: [
        _text('p', value: 'Page {page} of {pages}'),
      ]);
      final issues = StudioDocumentTools.inspect(
        template,
        assetExists: (_) => true,
      );
      expect(
        issues.where((i) => i.title.contains('has no data key')),
        isEmpty,
      );
    });

    test('invalid date patterns are flagged and repaired', () {
      final template = _template(elements: [
        _text(
          'd',
          key: 'issue_date',
          type: StudioElementType.date,
          dateFormat: 'dd/mm/yyyy-fake-$$$',
        ),
      ]);
      final issues = StudioDocumentTools.inspect(
        template,
        assetExists: (_) => true,
      );
      expect(issues.any((i) => i.title.contains('invalid date pattern')), isTrue);

      final fixed = StudioDocumentTools.autoFix(template);
      expect(fixed, greaterThan(0));
      expect(template.allElements.first.dateFormat, 'dd/MM/yyyy');
    });

    test('autoFix clamps an element back onto the page', () {
      final template = _template(elements: [
        _text('off', key: 'roll', x: 0.95, w: 0.4),
      ]);
      final fixed = StudioDocumentTools.autoFix(template);
      final e = template.allElements.first;
      expect(fixed, 1);
      expect(e.x + e.width, lessThanOrEqualTo(1.0001));
    });

    test('autoFix derives a CSV key from the label', () {
      final template = _template(elements: [
        _text('nokey', key: '', label: 'Guardian Mobile No.'),
      ]);
      StudioDocumentTools.autoFix(template);
      expect(template.allElements.first.keyName, 'guardian_mobile_no');
    });

    test('a healthy template reports no errors', () {
      final template = _template(elements: [
        _text('n', key: 'student_name', label: 'Student Name'),
        _text('r', key: 'roll', label: 'Roll'),
      ]);
      final issues = StudioDocumentTools.inspect(
        template,
        assetExists: (_) => true,
      );
      expect(
        issues.where((i) => i.level == DocumentIssueLevel.error),
        isEmpty,
      );
    });
  });
}
