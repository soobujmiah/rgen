import 'dart:convert';

import 'package:intl/intl.dart';
import '../services/date_fields.dart';

/// Column definition for the Class Routine schedule table.
class RoutineColumn {
  String id;
  String header;
  bool isBreak;
  double weight;

  RoutineColumn({
    required this.id,
    required this.header,
    this.isBreak = false,
    this.weight = 1.0,
  });

  RoutineColumn copy() => RoutineColumn(
        id: id,
        header: header,
        isBreak: isBreak,
        weight: weight,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'header': header,
        'isBreak': isBreak,
        'weight': weight,
      };

  factory RoutineColumn.fromJson(Map<String, dynamic> json) => RoutineColumn(
        id: json['id']?.toString() ?? 'col',
        header: json['header']?.toString() ?? 'Time',
        isBreak: json['isBreak'] as bool? ?? false,
        weight: (json['weight'] as num?)?.toDouble() ?? 1.0,
      );
}

/// One time/break slot cell for a specific class day.
class RoutineCell {
  String timeText;
  List<String> bodyLines;
  String statusText;
  int statusColorArgb;
  int highlightBgArgb;

  RoutineCell({
    this.timeText = '',
    List<String>? bodyLines,
    this.statusText = '',
    this.statusColorArgb = 0xFFFF0000,
    this.highlightBgArgb = 0x00FFFFFF,
  }) : bodyLines = bodyLines ?? [];

  bool get isEmpty =>
      timeText.trim().isEmpty &&
      bodyLines.every((l) => l.trim().isEmpty) &&
      statusText.trim().isEmpty;

  RoutineCell copy() => RoutineCell(
        timeText: timeText,
        bodyLines: List<String>.from(bodyLines),
        statusText: statusText,
        statusColorArgb: statusColorArgb,
        highlightBgArgb: highlightBgArgb,
      );

  String get summary {
    final parts = <String>[
      if (timeText.trim().isNotEmpty) timeText.trim(),
      ...bodyLines.where((l) => l.trim().isNotEmpty),
      if (statusText.trim().isNotEmpty) statusText.trim(),
    ];
    return parts.join('\n');
  }

  Map<String, dynamic> toJson() => {
        'timeText': timeText,
        'bodyLines': bodyLines,
        'statusText': statusText,
        'statusColorArgb': statusColorArgb,
        'highlightBgArgb': highlightBgArgb,
      };

  factory RoutineCell.fromJson(Map<String, dynamic> json) => RoutineCell(
        timeText: json['timeText']?.toString() ?? '',
        bodyLines: ((json['bodyLines'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
        statusText: json['statusText']?.toString() ?? '',
        statusColorArgb: (json['statusColorArgb'] as num?)?.toInt() ?? 0xFFFF0000,
        highlightBgArgb: (json['highlightBgArgb'] as num?)?.toInt() ?? 0x00FFFFFF,
      );
}

/// One row (Day + optional Class Date + slot cells) in the Class Routine.
class RoutineRow {
  String id;
  String dayName;
  String classDate;
  List<RoutineCell> cells;

  RoutineRow({
    required this.id,
    required this.dayName,
    this.classDate = '',
    required this.cells,
  });

  RoutineRow copy() => RoutineRow(
        id: id,
        dayName: dayName,
        classDate: classDate,
        cells: cells.map((c) => c.copy()).toList(),
      );

  void syncToColumnCount(int targetCount) {
    while (cells.length < targetCount) {
      cells.add(RoutineCell());
    }
    if (cells.length > targetCount) {
      cells = cells.sublist(0, targetCount);
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'dayName': dayName,
        'classDate': classDate,
        'cells': cells.map((c) => c.toJson()).toList(),
      };

  factory RoutineRow.fromJson(Map<String, dynamic> json) => RoutineRow(
        id: json['id']?.toString() ??
            DateTime.now().microsecondsSinceEpoch.toString(),
        dayName: json['dayName']?.toString() ?? '',
        classDate: json['classDate']?.toString() ?? '',
        cells: ((json['cells'] as List?) ?? const [])
            .map((c) => RoutineCell.fromJson(Map<String, dynamic>.from(c as Map)))
            .toList(),
      );
}

/// Complete editable Class Routine document model.
class RoutineModel {
  String id;
  String presetName;
  String instituteName;
  String instituteLocation;
  String routineTitle;
  String courseTitle;
  String publishingDateLabel;
  String publishingDate;
  String noticeText;
  int noticeColorArgb;
  String leftSignerTitle;
  String rightSignerTitle;
  bool includeSignatures;
  String leftSignaturePath;
  String rightSignaturePath;
  List<RoutineColumn> columns;
  List<RoutineRow> rows;

  static const String defaultInstituteName = 'Rabeya Education Family';
  static const String defaultLocation = 'Savar, Dhaka';
  static const String defaultRoutineTitle = 'Class Routine';
  static const String defaultCourseTitle =
      'Course: Community Paramedic (C.P) & Caregiver (Old & Child)';
  static const String defaultNoticeText =
      'বিঃ দ্রঃ ক্লাস রুটিন কর্তৃপক্ষ পরিবর্তন/সংযোজন/বিয়োজন করিতে পারিবে।';
  static const String defaultLeftSignerTitle = 'অফিস এডমিন কোঅর্ডিনেটর';
  static const String defaultRightSignerTitle = 'কোঅর্ডিনেটর';

  RoutineModel({
    required this.id,
    this.presetName = 'Official Routine',
    this.instituteName = defaultInstituteName,
    this.instituteLocation = defaultLocation,
    this.routineTitle = defaultRoutineTitle,
    this.courseTitle = defaultCourseTitle,
    this.publishingDateLabel = 'Publishing Date:',
    required this.publishingDate,
    this.noticeText = defaultNoticeText,
    this.noticeColorArgb = 0xFFFF0000,
    this.leftSignerTitle = defaultLeftSignerTitle,
    this.rightSignerTitle = defaultRightSignerTitle,
    this.includeSignatures = true,
    this.leftSignaturePath = '',
    this.rightSignaturePath = '',
    required this.columns,
    required this.rows,
  });

  /// Official default matching `assets/routine_template.pdf` 1:1.
  factory RoutineModel.defaultTemplate({String? publishingDate}) {
    final date = (publishingDate != null && publishingDate.trim().isNotEmpty)
        ? publishingDate.trim()
        : DateFormat('dd/MM/yyyy').format(DateTime.now());

    // Proportions calibrated directly to assets/routine_template.pdf:
    // Day 110.23, Time 151.88, Time 175.05, Break 87.95, Time 152.38, Break 52.49, Time 46.30
    final cols = [
      RoutineColumn(id: 'time_1', header: 'Time', weight: 1.52),
      RoutineColumn(id: 'time_2', header: 'Time', weight: 1.75),
      RoutineColumn(id: 'break_1', header: 'Break', isBreak: true, weight: 0.88),
      RoutineColumn(id: 'time_3', header: 'Time', weight: 1.52),
      RoutineColumn(id: 'break_2', header: 'Break', isBreak: true, weight: 0.53),
      RoutineColumn(id: 'time_4', header: 'Time', weight: 0.56),
    ];

    final friday = RoutineRow(
      id: 'row_friday',
      dayName: 'Friday',
      classDate: '',
      cells: [
        RoutineCell(
          timeText: '10.00 am - 11.00 am',
          bodyLines: ['Session 2024/2025', 'Session 2025-2026'],
          statusText: 'Class',
        ),
        RoutineCell(
          timeText: '11.00 am - 12.00 pm',
          bodyLines: ['Session 2024/2025', 'Session 2025-2026'],
          statusText: 'Class',
        ),
        RoutineCell(),
        RoutineCell(
          timeText: '12.30 pm - 01.30 pm',
          bodyLines: ['Caregiver'],
          statusText: 'Class',
        ),
        RoutineCell(),
        RoutineCell(),
      ],
    );

    final saturday = RoutineRow(
      id: 'row_saturday',
      dayName: 'Saturday',
      classDate: '',
      cells: [
        RoutineCell(
          timeText: '10.00 am - 11.00 am',
          bodyLines: ['Session 2024/2025', 'Session 2025-2026'],
          statusText: 'Class',
        ),
        RoutineCell(
          timeText: '11.00 am - 12.00 pm',
          bodyLines: ['Session 2024/2025', 'Session 2025-2026'],
          statusText: 'Class',
        ),
        RoutineCell(),
        RoutineCell(),
        RoutineCell(),
        RoutineCell(),
      ],
    );

    return RoutineModel(
      id: 'default_routine',
      presetName: 'Official Default',
      publishingDate: DateFields.slashDate(date),
      columns: cols,
      rows: [friday, saturday],
    );
  }

  RoutineModel copy() => RoutineModel.fromJson(toJson());

  bool get matchesOfficialHeaderAndFooter =>
      instituteName.trim() == defaultInstituteName &&
      instituteLocation.trim() == defaultLocation &&
      routineTitle.trim() == defaultRoutineTitle &&
      courseTitle.trim() == defaultCourseTitle &&
      publishingDateLabel.trim() == 'Publishing Date:' &&
      noticeText.trim() == defaultNoticeText &&
      noticeColorArgb == 0xFFFF0000 &&
      includeSignatures == true &&
      leftSignaturePath.trim().isEmpty &&
      rightSignaturePath.trim().isEmpty &&
      leftSignerTitle.trim() == defaultLeftSignerTitle &&
      rightSignerTitle.trim() == defaultRightSignerTitle;

  bool get matchesOfficialTable {
    final def = RoutineModel.defaultTemplate(publishingDate: publishingDate);
    if (columns.length != def.columns.length || rows.length != def.rows.length) {
      return false;
    }
    for (var i = 0; i < columns.length; i++) {
      if (columns[i].header != def.columns[i].header ||
          columns[i].isBreak != def.columns[i].isBreak) {
        return false;
      }
    }
    for (var r = 0; r < rows.length; r++) {
      final a = rows[r];
      final b = def.rows[r];
      if (a.dayName.trim() != b.dayName.trim() ||
          a.cells.length != b.cells.length) {
        return false;
      }
      for (var c = 0; c < a.cells.length; c++) {
        final ca = a.cells[c];
        final cb = b.cells[c];
        if (ca.timeText.trim() != cb.timeText.trim() ||
            ca.statusText.trim() != cb.statusText.trim() ||
            ca.statusColorArgb != cb.statusColorArgb ||
            ca.highlightBgArgb != cb.highlightBgArgb ||
            ca.bodyLines.join('\n') != cb.bodyLines.join('\n')) {
          return false;
        }
      }
    }
    return true;
  }

  void syncRowCells() {
    for (final row in rows) {
      row.syncToColumnCount(columns.length);
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'presetName': presetName,
        'instituteName': instituteName,
        'instituteLocation': instituteLocation,
        'routineTitle': routineTitle,
        'courseTitle': courseTitle,
        'publishingDateLabel': publishingDateLabel,
        'publishingDate': publishingDate,
        'noticeText': noticeText,
        'noticeColorArgb': noticeColorArgb,
        'leftSignerTitle': leftSignerTitle,
        'rightSignerTitle': rightSignerTitle,
        'includeSignatures': includeSignatures,
        'leftSignaturePath': leftSignaturePath,
        'rightSignaturePath': rightSignaturePath,
        'columns': columns.map((c) => c.toJson()).toList(),
        'rows': rows.map((r) => r.toJson()).toList(),
      };

  factory RoutineModel.fromJson(Map<String, dynamic> json) {
    final model = RoutineModel(
      id: json['id']?.toString() ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      presetName: json['presetName']?.toString() ?? 'Routine Preset',
      instituteName:
          json['instituteName']?.toString() ?? defaultInstituteName,
      instituteLocation:
          json['instituteLocation']?.toString() ?? defaultLocation,
      routineTitle: json['routineTitle']?.toString() ?? defaultRoutineTitle,
      courseTitle: json['courseTitle']?.toString() ?? defaultCourseTitle,
      publishingDateLabel:
          json['publishingDateLabel']?.toString() ?? 'Publishing Date:',
      publishingDate: json['publishingDate']?.toString() ??
          DateFormat('dd/MM/yyyy').format(DateTime.now()),
      noticeText: json['noticeText']?.toString() ?? defaultNoticeText,
      noticeColorArgb:
          (json['noticeColorArgb'] as num?)?.toInt() ?? 0xFFFF0000,
      leftSignerTitle:
          json['leftSignerTitle']?.toString() ?? defaultLeftSignerTitle,
      rightSignerTitle:
          json['rightSignerTitle']?.toString() ?? defaultRightSignerTitle,
      includeSignatures: json['includeSignatures'] as bool? ?? true,
      leftSignaturePath: json['leftSignaturePath']?.toString() ?? '',
      rightSignaturePath: json['rightSignaturePath']?.toString() ?? '',
      columns: ((json['columns'] as List?) ?? const [])
          .map((c) => RoutineColumn.fromJson(Map<String, dynamic>.from(c as Map)))
          .toList(),
      rows: ((json['rows'] as List?) ?? const [])
          .map((r) => RoutineRow.fromJson(Map<String, dynamic>.from(r as Map)))
          .toList(),
    );
    if (model.columns.isEmpty) {
      model.columns = RoutineModel.defaultTemplate().columns;
    }
    model.syncRowCells();
    return model;
  }

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJson());

  /// Generates clean CSV headers & rows representing this routine's schedule.
  ///
  /// Columns: `day_name`, `class_date`, plus `slot_1_time`, `slot_1_details`,
  /// `slot_1_status`, ... for every column so users can edit bulk schedules in
  /// Excel / Google Sheets and re-import them back into RGEN.
  List<String> get csvHeaders {
    final headers = <String>['day_name', 'class_date'];
    for (var i = 0; i < columns.length; i++) {
      final prefix = columns[i].isBreak ? 'break_${i + 1}' : 'slot_${i + 1}';
      headers.add('${prefix}_time');
      headers.add('${prefix}_details');
      headers.add('${prefix}_status');
    }
    return headers;
  }

  List<List<String>> toCsvRows() {
    syncRowCells();
    return rows.map((row) {
      final out = <String>[row.dayName, row.classDate];
      for (var i = 0; i < columns.length; i++) {
        final cell = row.cells[i];
        out.add(cell.timeText);
        out.add(cell.bodyLines.join(' | '));
        out.add(cell.statusText);
      }
      return out;
    }).toList();
  }

  /// Imports schedule rows from normalized CSV / XLSX maps generated by
  /// [csvHeaders], replacing current rows (or preserving column count).
  void applyImportedRows(List<Map<String, String>> importedRows) {
    if (importedRows.isEmpty) return;

    // Detect maximum slot/break column index present in imported maps.
    var maxCol = columns.length;
    final keyPattern = RegExp(r'^(?:slot|break)_(\d+)_(?:time|details|status)$');
    for (final row in importedRows) {
      for (final k in row.keys) {
        final m = keyPattern.firstMatch(k);
        if (m != null) {
          final idx = int.tryParse(m.group(1) ?? '') ?? 0;
          if (idx > maxCol) maxCol = idx;
        }
      }
    }
    while (columns.length < maxCol) {
      final numIdx = columns.length + 1;
      final isBreak = importedRows.any((r) => r.containsKey('break_${numIdx}_time'));
      columns.add(RoutineColumn(
        id: '${isBreak ? 'break' : 'time'}_$numIdx',
        header: isBreak ? 'Break' : 'Time',
        isBreak: isBreak,
        weight: isBreak ? 0.7 : 1.5,
      ));
    }

    final parsedRows = <RoutineRow>[];
    for (var r = 0; r < importedRows.length; r++) {
      final map = importedRows[r];
      final dayName = (map['day_name'] ?? map['day'] ?? '').trim();
      final classDate = DateFields.normalizeEmbedded(
          (map['class_date'] ?? map['date'] ?? '').trim());
      if (dayName.isEmpty && classDate.isEmpty) continue;

      final cells = <RoutineCell>[];
      for (var c = 0; c < columns.length; c++) {
        final n = c + 1;
        final time = (map['slot_${n}_time'] ?? map['break_${n}_time'] ?? '').trim();
        final rawDetails =
            (map['slot_${n}_details'] ?? map['break_${n}_details'] ?? '').trim();
        final status =
            (map['slot_${n}_status'] ?? map['break_${n}_status'] ?? '').trim();
        final lines = rawDetails.isEmpty
            ? <String>[]
            : rawDetails
                .split(RegExp(r'\s*\|\s*|\n'))
                .map((s) => s.trim())
                .where((s) => s.isNotEmpty)
                .toList();
        cells.add(RoutineCell(
          timeText: time,
          bodyLines: lines,
          statusText: status,
        ));
      }
      parsedRows.add(RoutineRow(
        id: 'imported_${r}_${DateTime.now().microsecondsSinceEpoch}',
        dayName: dayName,
        classDate: classDate,
        cells: cells,
      ));
    }

    if (parsedRows.isNotEmpty) {
      rows = parsedRows;
      syncRowCells();
    }
  }
}
