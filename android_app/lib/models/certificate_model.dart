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

  CertificateModel({
    this.slNo = '',
    required this.studentName,
    required this.fatherName,
    required this.motherName,
    required this.regNo,
    required this.rollNo,
    this.session = '2021-22',
    this.instituteName = 'Rabeya Community Paramedic Institute, Savar, Dhaka, Bangladesh',
    this.courseName = 'Community Paramedic Training Course',
    this.heldDate = 'NOVEMBER-2023',
    this.periodText = '03 (Three) Months.',
    this.placement = 'Emergency, Indoor & Outdoor',
    this.fromDate = '03-11-2025',
    this.toDate = '02-02-2026',
    this.totalMonths = '03 (Three)',
    this.date = '',
    this.rating = '',
    this.template = CertificateTemplates.classic,
    this.includeSeal = true,
    this.includeSignature = true,
    this.includeSerial = true,
    this.includeDate = true,
  });

  factory CertificateModel.fromMap(Map<String, dynamic> map) {
    return CertificateModel(
      slNo: map['sl_no']?.toString() ?? '',
      studentName: map['student_name']?.toString() ?? '',
      fatherName: map['father_name']?.toString() ?? '',
      motherName: map['mother_name']?.toString() ?? '',
      regNo: map['reg_no']?.toString() ?? '',
      rollNo: map['roll_no']?.toString() ?? '',
      session: map['session']?.toString() ?? '2021-22',
      instituteName: map['institute_name']?.toString() ?? 'Rabeya Community Paramedic Institute, Savar, Dhaka, Bangladesh',
      courseName: map['course_name']?.toString() ?? 'Community Paramedic Training Course',
      heldDate: map['held_date']?.toString() ?? 'NOVEMBER-2023',
      periodText: map['period_text']?.toString() ?? '03 (Three) Months.',
      placement: map['placement']?.toString() ?? 'Emergency, Indoor & Outdoor',
      fromDate: map['from_date']?.toString() ?? '03-11-2025',
      toDate: map['to_date']?.toString() ?? '02-02-2026',
      totalMonths: map['total_months']?.toString() ?? '03 (Three)',
      date: map['date']?.toString() ?? '',
      rating: map['rating']?.toString() ?? '',
    );
  }
}
