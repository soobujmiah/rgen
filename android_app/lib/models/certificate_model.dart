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
