import '../services/date_fields.dart';

/// Layouts the internship certificate can be generated on.
class CertificateTemplates {
  /// Original vector template (seal and signature are part of the PDF).
  static const String classic = 'classic';

  /// Scanned UHFPO certificate; seal and signature are optional layers.
  static const String scanUhfpo = 'scan_uhfpo';

  static String label(String id) =>
      id == scanUhfpo ? 'UHFPO scan' : 'Classic';

  /// Rating choices the layout can mark (the printed wording differs).
  static List<String> ratings(String id) => id == scanUhfpo
      ? const ['Good', 'Satisfactory', 'Excellent']
      : const ['Good', 'Very Good', 'Excellent'];
}

class CertificateModel {
  String slNo;
  String studentName;
  String fatherName;
  String motherName;
  String regNo;
  String rollNo;
  String session;
  String instituteName;
  String courseName;
  String heldDate;
  String periodText;
  String placement;
  String fromDate;
  String toDate;
  String totalMonths;
  String date;
  String rating;

  /// One of [CertificateTemplates]. The seal/signature flags only apply to
  /// [CertificateTemplates.scanUhfpo]; the classic template always has both.
  String template;
  bool includeSeal;
  bool includeSignature;

  /// Scan template only: print the typed serial number after "SL. No:".
  bool includeSerial;
  bool includeDate;

  static const String defaultInstituteName =
      'Rabeya Community Paramedic Institute, Savar, Dhaka, Bangladesh';
  static const String defaultCourseName =
      'Community Paramedic Training Course';
  static const String defaultSession = '2021-22';
  static const String defaultHeldDate = 'NOVEMBER-2023';
  static const String defaultPeriodText = '03 (Three) Months.';
  static const String defaultPlacement = 'Emergency, Indoor & Outdoor';
  static const String defaultFromDate = '03-11-2025';
  static const String defaultToDate = '02-02-2026';
  static const String defaultTotalMonths = '03 (Three)';

  /// Exact CSV / XLSX column order matching [fromMap] and [toMap].
  static const List<String> csvColumns = [
    'sl_no',
    'student_name',
    'father_name',
    'mother_name',
    'reg_no',
    'roll_no',
    'session',
    'institute_name',
    'course_name',
    'held_date',
    'period_text',
    'placement',
    'from_date',
    'to_date',
    'total_months',
    'date',
    'rating',
  ];

  static const Map<String, String> csvColumnHints = {
    'sl_no': 'Serial number (e.g. 01/26 or 14) — optional',
    'student_name': 'Full student name (Required)',
    'father_name': 'Father\'s full name (Required)',
    'mother_name': 'Mother\'s full name (Required)',
    'reg_no': 'Registration number (Required)',
    'roll_no': 'Roll number (Required)',
    'session': 'Academic session (e.g. 2021-22)',
    'institute_name': 'Institute name and address',
    'course_name': 'Course title',
    'held_date': 'Exam held month-year (e.g. NOVEMBER-2023)',
    'period_text': 'Training duration text (e.g. 03 (Three) Months.)',
    'placement': 'Hospital ward/department placement',
    'from_date': 'Internship start date (DD-MM-YYYY)',
    'to_date': 'Internship end date (DD-MM-YYYY)',
    'total_months': 'Total duration phrase (e.g. 03 (Three))',
    'date': 'Certificate issue date (DD-MM-YYYY)',
    'rating': 'Classic: Good / Very Good / Excellent • Scan: Good / Satisfactory / Excellent',
  };

  static const List<List<String>> sampleCsvRows = [
    [
      '01/26',
      'Mst. Farjana Akter',
      'Md. Rafiqul Islam',
      'Mst. Rokeya Begum',
      '12401',
      '25901101',
      defaultSession,
      defaultInstituteName,
      defaultCourseName,
      defaultHeldDate,
      defaultPeriodText,
      defaultPlacement,
      defaultFromDate,
      defaultToDate,
      defaultTotalMonths,
      '15-02-2026',
      'Excellent',
    ],
    [
      '02/26',
      'Md. Tanvir Hasan',
      'Md. Abdul Karim',
      'Mrs. Salma Khatun',
      '12402',
      '25901102',
      defaultSession,
      defaultInstituteName,
      defaultCourseName,
      defaultHeldDate,
      defaultPeriodText,
      defaultPlacement,
      defaultFromDate,
      defaultToDate,
      defaultTotalMonths,
      '15-02-2026',
      'Good',
    ],
  ];

  CertificateModel({
    this.slNo = '',
    required this.studentName,
    required this.fatherName,
    required this.motherName,
    required this.regNo,
    required this.rollNo,
    this.session = defaultSession,
    this.instituteName = defaultInstituteName,
    this.courseName = defaultCourseName,
    this.heldDate = defaultHeldDate,
    this.periodText = defaultPeriodText,
    this.placement = defaultPlacement,
    this.fromDate = defaultFromDate,
    this.toDate = defaultToDate,
    this.totalMonths = defaultTotalMonths,
    this.date = '',
    this.rating = '',
    this.template = CertificateTemplates.classic,
    this.includeSeal = true,
    this.includeSignature = true,
    this.includeSerial = true,
    this.includeDate = true,
  });

  factory CertificateModel.fromMap(Map<String, dynamic> map) {
    String pick(String key, [String fallback = '']) {
      final value = map[key];
      if (value == null) return fallback;
      final text = value.toString().trim();
      return text.isEmpty ? fallback : text;
    }

    return CertificateModel(
      slNo: pick('sl_no'),
      studentName: pick('student_name'),
      fatherName: pick('father_name'),
      motherName: pick('mother_name'),
      regNo: pick('reg_no'),
      rollNo: pick('roll_no'),
      session: pick('session', defaultSession),
      instituteName: pick('institute_name', defaultInstituteName),
      courseName: pick('course_name', defaultCourseName),
      heldDate: pick('held_date', defaultHeldDate),
      periodText: pick('period_text', defaultPeriodText),
      placement: pick('placement', defaultPlacement),
      fromDate: DateFields.certificateDate(pick('from_date', defaultFromDate)),
      toDate: DateFields.certificateDate(pick('to_date', defaultToDate)),
      totalMonths: pick('total_months', defaultTotalMonths),
      date: DateFields.certificateDate(pick('date')),
      rating: pick('rating'),
    );
  }

  Map<String, String> toMap() => {
        'sl_no': slNo,
        'student_name': studentName,
        'father_name': fatherName,
        'mother_name': motherName,
        'reg_no': regNo,
        'roll_no': rollNo,
        'session': session,
        'institute_name': instituteName,
        'course_name': courseName,
        'held_date': heldDate,
        'period_text': periodText,
        'placement': placement,
        'from_date': fromDate,
        'to_date': toDate,
        'total_months': totalMonths,
        'date': date,
        'rating': rating,
      };
}
