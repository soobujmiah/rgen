import 'dart:io';
import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../models/custom_template.dart';

/// Severity of a [DocumentIssue] reported by the template inspector.
enum DocumentIssueLevel { error, warning, info }

/// One problem found in a custom template by [StudioDocumentTools.inspect].
class DocumentIssue {
  final DocumentIssueLevel level;
  final String title;
  final String detail;

  /// Page / element the issue belongs to, so the editor can jump straight to
  /// it. Either may be empty for document-level findings.
  final String pageId;
  final String elementId;

  /// True when [StudioDocumentTools.autoFix] can repair the finding without
  /// guessing: clamped geometry, unreadable date patterns, empty keys derived
  /// from the label, and duplicate key collisions.
  final bool autoFixable;

  const DocumentIssue({
    required this.level,
    required this.title,
    required this.detail,
    this.pageId = '',
    this.elementId = '',
    this.autoFixable = false,
  });

  String get iconKey => switch (level) {
        DocumentIssueLevel.error => 'error',
        DocumentIssueLevel.warning => 'warning',
        DocumentIssueLevel.info => 'info',
      };
}

/// A search hit produced by [StudioDocumentTools.find].
class DocumentHit {
  final String pageId;
  final String elementId;
  final String pageLabel;
  final String elementLabel;

  /// Which part of the element matched: `label`, `key`, `default` or `pattern`.
  final String field;

  const DocumentHit({
    required this.pageId,
    required this.elementId,
    required this.pageLabel,
    required this.elementLabel,
    required this.field,
  });
}

/// Document-level operations that make the custom template editor behave like
/// a real document processor: inspect (health check), find & replace across a
/// whole multi-page template, and multi-element alignment / distribution.
///
/// Everything here is pure data manipulation on [CustomTemplate]; the editor
/// takes the undo checkpoint and repaints.
class StudioDocumentTools {
  const StudioDocumentTools._();

  /// Text fields of an element that find & replace can touch.
  static const List<String> searchableFields = <String>[
    'label',
    'key',
    'default',
    'pattern',
  ];

  static String _fieldValue(StudioElement e, String field) => switch (field) {
        'label' => e.label,
        'key' => e.keyName,
        'default' => e.defaultValue,
        'pattern' => e.pattern,
        _ => '',
      };

  static void _setFieldValue(StudioElement e, String field, String value) {
    switch (field) {
      case 'label':
        e.label = value;
      case 'key':
        e.keyName = value;
      case 'default':
        e.defaultValue = value;
      case 'pattern':
        e.pattern = value;
    }
  }

  // ------------------------------------------------------------------ search

  /// Every element (on any page) whose [searchableFields] contain [query].
  static List<DocumentHit> find(
    CustomTemplate template,
    String query, {
    bool matchCase = false,
    bool includeKeys = true,
  }) {
    final needle = matchCase ? query : query.toLowerCase();
    if (needle.isEmpty) return const [];
    final hits = <DocumentHit>[];
    for (var p = 0; p < template.pages.length; p++) {
      final page = template.pages[p];
      for (final element in page.elements) {
        for (final field in searchableFields) {
          if (field == 'key' && !includeKeys) continue;
          final haystack = _fieldValue(element, field);
          if (haystack.isEmpty) continue;
          final hay = matchCase ? haystack : haystack.toLowerCase();
          if (hay.contains(needle)) {
            hits.add(DocumentHit(
              pageId: page.id,
              elementId: element.id,
              pageLabel: 'P${p + 1}',
              elementLabel: element.label.isEmpty
                  ? (element.keyName.isEmpty
                      ? element.type.label
                      : element.keyName)
                  : element.label,
              field: field,
            ));
            break; // one hit per element keeps the result list readable
          }
        }
      }
    }
    return hits;
  }

  /// Replaces [query] with [replacement] across the whole template.
  ///
  /// Returns the number of individual field edits. Renaming a `key` also
  /// renames it in every element that shares it, so a field stays one CSV
  /// column instead of silently splitting into two.
  static int replaceAll(
    CustomTemplate template,
    String query,
    String replacement, {
    bool matchCase = false,
    bool includeKeys = true,
  }) {
    if (query.isEmpty) return 0;
    final needle = matchCase ? query : query.toLowerCase();
    var edits = 0;

    // Collect first so keys stay consistent when the same key appears twice.
    final keyRenames = <String, String>{};
    for (final element in template.allElements) {
      if (!includeKeys) break;
      if (element.keyName.isEmpty) continue;
      final hay = matchCase ? element.keyName : element.keyName.toLowerCase();
      if (!hay.contains(needle)) continue;
      final renamed = matchCase
          ? element.keyName.replaceAll(query, replacement)
          : _replaceIgnoreCase(element.keyName, query, replacement);
      if (renamed != element.keyName) keyRenames[element.keyName] = renamed;
    }

    for (final element in template.allElements) {
      for (final field in searchableFields) {
        if (field == 'key') {
          final renamed = keyRenames[element.keyName];
          if (renamed != null) {
            element.keyName = renamed;
            edits++;
          }
          continue;
        }
        final value = _fieldValue(element, field);
        if (value.isEmpty) continue;
        final hay = matchCase ? value : value.toLowerCase();
        if (!hay.contains(needle)) continue;
        final updated = matchCase
            ? value.replaceAll(query, replacement)
            : _replaceIgnoreCase(value, query, replacement);
        if (updated != value) {
          _setFieldValue(element, field, updated);
          edits++;
        }
      }
    }
    return edits;
  }

  static String _replaceIgnoreCase(
    String source,
    String query,
    String replacement,
  ) {
    final pattern = RegExp(RegExp.escape(query), caseSensitive: false);
    return source.replaceAll(pattern, replacement);
  }

  // ------------------------------------------------------------ arrangement

  /// Aligns [elements] to the outermost edge of the current selection.
  ///
  /// Supported [mode]s: `left`, `center`, `right`, `top`, `middle`, `bottom`.
  /// Unlike page alignment, this keeps relative spacing visually consistent
  /// when several boxes are tidied at once.
  static void alignSelection(List<StudioElement> elements, String mode) {
    final movable = elements.where((e) => !e.locked).toList();
    if (movable.length < 2) return;
    final left = movable.map((e) => e.x).reduce(math.min);
    final right = movable.map((e) => e.x + e.width).reduce(math.max);
    final top = movable.map((e) => e.y).reduce(math.min);
    final bottom = movable.map((e) => e.y + e.height).reduce(math.max);
    final centreX = (left + right) / 2;
    final centreY = (top + bottom) / 2;
    for (final e in movable) {
      switch (mode) {
        case 'left':
          e.x = left;
        case 'center':
          e.x = centreX - e.width / 2;
        case 'right':
          e.x = right - e.width;
        case 'top':
          e.y = top;
        case 'middle':
          e.y = centreY - e.height / 2;
        case 'bottom':
          e.y = bottom - e.height;
      }
      e.clampGeometry();
    }
  }

  /// Spreads three or more elements evenly between the first and last one.
  static void distributeSelection(List<StudioElement> elements, {bool horizontal = true}) {
    final movable = elements.where((e) => !e.locked).toList();
    if (movable.length < 3) return;
    movable.sort((a, b) => horizontal ? a.x.compareTo(b.x) : a.y.compareTo(b.y));

    final first = movable.first;
    final last = movable.last;
    final start = horizontal ? first.x + first.width : first.y + first.height;
    final end = horizontal ? last.x : last.y;
    final middle = movable.sublist(1, movable.length - 1);
    final totalSize = middle.fold<double>(
      0,
      (sum, e) => sum + (horizontal ? e.width : e.height),
    );
    final available = end - start;
    if (available <= 0) return;
    final gap = (available - totalSize) / (middle.length + 1);
    var cursor = start + gap;
    for (final e in middle) {
      if (horizontal) {
        e.x = cursor;
      } else {
        e.y = cursor;
      }
      cursor += (horizontal ? e.width : e.height) + gap;
      e.clampGeometry();
    }
  }

  // --------------------------------------------------------------- inspect

  /// Runs the document health check.
  ///
  /// [assetExists] lets tests pass a stub instead of touching the file system;
  /// by default the real paths are checked.
  static List<DocumentIssue> inspect(
    CustomTemplate template, {
    bool Function(String path)? assetExists,
  }) {
    final exists = assetExists ?? (String path) => File(path).existsSync();
    final issues = <DocumentIssue>[];

    if (template.pages.isEmpty) {
      issues.add(const DocumentIssue(
        level: DocumentIssueLevel.error,
        title: 'Template has no pages',
        detail: 'Add a page before generating documents.',
      ));
      return issues;
    }

    final keyOwners = <String, List<String>>{};
    var textCount = 0;
    var dataFieldCount = 0;

    for (var p = 0; p < template.pages.length; p++) {
      final page = template.pages[p];
      final label = 'Page ${p + 1}';

      if (page.elements.isEmpty &&
          page.backgroundType == StudioBackgroundType.blank) {
        issues.add(DocumentIssue(
          level: DocumentIssueLevel.warning,
          title: '$label is empty',
          detail: 'A blank page with no elements prints a white sheet.',
          pageId: page.id,
        ));
      }

      for (final e in page.elements) {
        final name = e.label.isEmpty
            ? (e.keyName.isEmpty ? e.type.label : e.keyName)
            : e.label;

        // Geometry outside the printable page.
        final outside = e.x < -0.001 ||
            e.y < -0.001 ||
            e.x + e.width > 1.001 ||
            e.y + e.height > 1.001;
        if (outside) {
          issues.add(DocumentIssue(
            level: DocumentIssueLevel.error,
            title: '$name is partly off the page',
            detail: '$label — the element is clipped when printed.',
            pageId: page.id,
            elementId: e.id,
            autoFixable: true,
          ));
        }

        if (e.width < 0.005 || e.height < 0.004) {
          issues.add(DocumentIssue(
            level: DocumentIssueLevel.error,
            title: '$name is too small to print',
            detail: '$label — increase its size in the properties sheet.',
            pageId: page.id,
            elementId: e.id,
          ));
        }

        if (e.type.isTextLike) textCount++;

        final usesDocumentTokens =
            StudioElement.hasDocumentTokens(e.defaultValue) ||
                StudioElement.hasDocumentTokens(e.pattern);

        // A text box that only prints `{page}` / `{today}` is static content,
        // not a CSV column, so it must not be reported as a missing key.
        if (e.type.acceptsData && e.keyName.isEmpty && !usesDocumentTokens) {
          issues.add(DocumentIssue(
            level: DocumentIssueLevel.error,
            title: '$name has no data key',
            detail: 'CSV / XLSX import cannot fill this element.',
            pageId: page.id,
            elementId: e.id,
            autoFixable: e.label.isNotEmpty,
          ));
        }

        if (e.type.acceptsData && e.keyName.isNotEmpty) {
          dataFieldCount++;
          keyOwners.putIfAbsent(e.keyName, () => []).add(name);
        }

        if (e.type == StudioElementType.date) {
          final format = e.dateFormat.isEmpty ? 'dd/MM/yyyy' : e.dateFormat;
          try {
            DateFormat(format);
          } catch (_) {
            issues.add(DocumentIssue(
              level: DocumentIssueLevel.error,
              title: '$name has an invalid date pattern',
              detail: '“$format” is not a valid pattern; reset it to dd/MM/yyyy.',
              pageId: page.id,
              elementId: e.id,
              autoFixable: true,
            ));
          }
        }

        if ((e.type == StudioElementType.qrCode ||
                e.type == StudioElementType.barcode) &&
            e.defaultValue.isEmpty &&
            e.pattern.isEmpty) {
          issues.add(DocumentIssue(
            level: DocumentIssueLevel.warning,
            title: '$name has no value to encode',
            detail: 'Set a default value or a formula such as ID:{serial}.',
            pageId: page.id,
            elementId: e.id,
          ));
        }

        if (e.type.isImageLike && e.assetPath.isNotEmpty) {
          final path = template.resolvePath(e.assetPath);
          if (!exists(path)) {
            issues.add(DocumentIssue(
              level: DocumentIssueLevel.error,
              title: '$name image is missing',
              detail: path,
              pageId: page.id,
              elementId: e.id,
            ));
          }
        }
      }
    }

    keyOwners.forEach((key, owners) {
      if (owners.length > 1) {
        issues.add(DocumentIssue(
          level: DocumentIssueLevel.info,
          title: '“$key” is used ${owners.length} times',
          detail: 'Shared database column: ${owners.join(', ')}.',
        ));
      }
    });

    if (dataFieldCount == 0) {
      issues.add(const DocumentIssue(
        level: DocumentIssueLevel.warning,
        title: 'No data fields',
        detail:
            'Every element is static. Add text with a CSV key so batch '
            'generation can fill the document.',
      ));
    }

    if (textCount == 0 && dataFieldCount == 0) {
      issues.add(const DocumentIssue(
        level: DocumentIssueLevel.info,
        title: 'Page contains no text',
        detail: 'Only shapes, images or codes were found.',
      ));
    }

    // Order by severity so errors are read first.
    issues.sort((a, b) => a.level.index.compareTo(b.level.index));
    return issues;
  }

  /// Repairs every [DocumentIssue.autoFixable] finding.
  ///
  /// Returns the number of elements changed. Safe to run repeatedly.
  static int autoFix(CustomTemplate template) {
    var fixed = 0;
    final usedKeys = <String>{};
    for (final page in template.pages) {
      for (final e in page.elements) {
        final before = '${e.x},${e.y},${e.width},${e.height},${e.keyName},${e.dateFormat}';
        e.clampGeometry();

        final usesDocumentTokens =
            StudioElement.hasDocumentTokens(e.defaultValue) ||
                StudioElement.hasDocumentTokens(e.pattern);
        if (e.type.acceptsData &&
            e.keyName.isEmpty &&
            e.label.isNotEmpty &&
            !usesDocumentTokens) {
          var key = _slug(e.label);
          if (key.isEmpty) key = 'field';
          var candidate = key;
          var n = 2;
          while (usedKeys.contains(candidate)) {
            candidate = '${key}_$n';
            n++;
          }
          e.keyName = candidate;
        }
        if (e.keyName.isNotEmpty) usedKeys.add(e.keyName);

        if (e.type == StudioElementType.date) {
          final format = e.dateFormat.isEmpty ? 'dd/MM/yyyy' : e.dateFormat;
          try {
            DateFormat(format);
          } catch (_) {
            e.dateFormat = 'dd/MM/yyyy';
          }
        }

        final after = '${e.x},${e.y},${e.width},${e.height},${e.keyName},${e.dateFormat}';
        if (before != after) fixed++;
      }
    }
    return fixed;
  }

  static String _slug(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
}
