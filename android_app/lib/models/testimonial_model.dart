import '../services/date_fields.dart';

/// ===================================================================
/// RGEN - Testimonial data model
/// ===================================================================
/// Holds the 14 fully editable fields of the RCPI Testimonial.
/// Field keys deliberately match the Python engine and the CSV columns
/// used by `batch_testimonial.py`, so a spreadsheet authored on Termux
/// imports into the Android app unchanged, and vice-versa.
/// ===================================================================
class TestimonialModel {
  /// Student full name (rendered upper-case, centred, bold).
  String name;

  /// Guardian name printed after the "S/D of" label.
  String sdOf;

  /// Village.
  String vill;

  /// Post office.
  String po;

  /// Police station.
  String ps;

  /// District.
  String dist;

  /// Month-year the final examination was held, e.g. `OCTOBER-2025`.
  String heldOn;

  /// Issue date shown in the right-hand meta column, e.g. `02/04/2026`.
  String issueDate;

  /// BNMC registration number.
  String registrationNo;

  /// Board roll number.
  String roll;

  /// Academic session, e.g. `2023-2024`.
  String session;

  /// Institutional reference number printed as `Ref# ...`.
  String refNo;

  /// Course length phrase woven into the body paragraph.
  String courseDuration;

  /// Serial number printed top-left above the Ref# line.
  ///
  /// The stored value may be just the number (for example `14`) or may
  /// already contain the label (`SL-14` / `SL- 0014`). [formattedSlNo]
  /// normalises numeric values to four digits (`SL- 0014`) before rendering.
  /// Blank hides the line entirely; bulk mode auto-fills it.
  String slNo;

  static const String defaultHeldOn = 'OCTOBER-2025';
  static const String defaultSession = '2023-2024';
  static const String defaultRefNo = 'RCPI/BNC/PROSA-77/2014/663';
  static const String defaultCourseDuration = 'Two (02) years';

  TestimonialModel({
    required this.name,
    required this.sdOf,
    required this.vill,
    required this.po,
    required this.ps,
    required this.dist,
    this.heldOn = defaultHeldOn,
    this.issueDate = '',
    required this.registrationNo,
    required this.roll,
    this.session = defaultSession,
    this.refNo = defaultRefNo,
    this.courseDuration = defaultCourseDuration,
    this.slNo = '',
  });

  /// Build from a CSV row / map. Missing keys fall back to defaults so a
  /// sparse spreadsheet still yields a valid document.
  factory TestimonialModel.fromMap(Map<String, dynamic> map) {
    String pick(String key, [String fallback = '']) {
      final value = map[key];
      if (value == null) return fallback;
      final text = value.toString().trim();
      return text.isEmpty ? fallback : text;
    }

    return TestimonialModel(
      name: pick('name'),
      sdOf: pick('sd_of'),
      vill: pick('vill'),
      po: pick('po'),
      ps: pick('ps'),
      dist: pick('dist'),
      heldOn: pick('held_on', defaultHeldOn),
      issueDate: DateFields.slashDate(pick('issue_date')),
      registrationNo: pick('registration_no'),
      roll: pick('roll'),
      session: pick('session', defaultSession),
      refNo: pick('ref_no', defaultRefNo),
      courseDuration: pick('course_duration', defaultCourseDuration),
      slNo: pick('sl_no'),
    );
  }

  /// Serial number exactly as it must appear on the generated PDF.
  ///
  /// Users commonly type only the number into a form or CSV. Keeping the
  /// label here, at the rendering boundary, prevents a raw value such as
  /// `14` from reaching the document. Existing labelled forms are accepted
  /// and normalised, so the prefix is never duplicated. Numeric values are
  /// left-padded to four digits: `1` becomes `SL- 0001`, while `14` becomes
  /// `SL- 0014`.
  String get formattedSlNo {
    final raw = slNo.trim();
    if (raw.isEmpty) return '';

    String serial = raw
        .replaceFirst(RegExp(r'^SL\s*-\s*', caseSensitive: false), '')
        .trim();
    if (serial.isEmpty) return '';
    if (RegExp(r'^\d+$').hasMatch(serial)) {
      serial = serial.padLeft(4, '0');
    }
    return 'SL- $serial';
  }

  Map<String, String> toMap() => {
        'name': name,
        'sd_of': sdOf,
        'vill': vill,
        'po': po,
        'ps': ps,
        'dist': dist,
        'held_on': heldOn,
        'issue_date': issueDate,
        'registration_no': registrationNo,
        'roll': roll,
        'session': session,
        'ref_no': refNo,
        'course_duration': courseDuration,
        'sl_no': slNo,
      };

  /// CSV header order shared with the Python CLI tool.
  static const List<String> csvColumns = [
    'name',
    'sd_of',
    'vill',
    'po',
    'ps',
    'dist',
    'held_on',
    'issue_date',
    'registration_no',
    'roll',
    'session',
    'ref_no',
    'course_duration',
    'sl_no',
  ];

  static const Map<String, String> csvColumnHints = {
    'name': 'Student full name (Required)',
    'sd_of': 'Guardian / Father name after "S/D of" (Required)',
    'vill': 'Village name (Required)',
    'po': 'Post Office & postcode (e.g. Bagerhat Sadar-9300)',
    'ps': 'Police Station / Upazila (Required)',
    'dist': 'District name (Required)',
    'held_on': 'Exam month-year (e.g. OCTOBER-2025)',
    'issue_date': 'Issue date (DD/MM/YYYY)',
    'registration_no': 'BNMC Registration number (Required)',
    'roll': 'Board roll number (Required)',
    'session': 'Academic session (e.g. 2023-2024)',
    'ref_no': 'Reference number (Ref#)',
    'course_duration': 'Duration phrase (e.g. Two (02) years)',
    'sl_no': 'Serial number (e.g. 14 -> SL- 0014; blank = auto in bulk)',
  };

  static const List<List<String>> sampleCsvRows = [
    [
      'Aeysha Akter',
      'A Salam Mollah',
      'Horinkhana',
      'Bagerhat Sadar-9300',
      'Bagerhat Sadar',
      'Bagerhat',
      defaultHeldOn,
      '02/04/2026',
      '13192',
      '25901765',
      defaultSession,
      defaultRefNo,
      defaultCourseDuration,
      '1',
    ],
    [
      'Saiod Owaliullah',
      'Mostafa',
      'Hafiz Mida Kanfi',
      'Balarhat',
      'Bhedarganj',
      'Shariatpur',
      defaultHeldOn,
      '02/04/2026',
      '13198',
      '25901772',
      defaultSession,
      defaultRefNo,
      defaultCourseDuration,
      '2',
    ],
  ];

  /// Filesystem-safe output filename, e.g. `Aeysha_Akter_Testimonial.pdf`.
  String get suggestedFilename {
    final cleaned = name
        .replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    final base = cleaned.isEmpty ? 'Testimonial' : cleaned;
    return '${base}_Testimonial.pdf';
  }
}
