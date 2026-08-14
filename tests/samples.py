"""
Shared sample records for the test suite.

One canonical dataset per document type keeps every test exercising
the same realistic input (mirrors the shipped example CSVs).
"""

CERTIFICATE = {
    "sl_no": "2024/001",
    "student_name": "Md. Chaleh Ahammad",
    "father_name": "Rejaul Karim",
    "mother_name": "Chaleha Begum",
    "reg_no": "9292",
    "roll_no": "23900416",
    "session": "2021-22",
    "institute_name": "Rabeya Community Paramedic Institute, Savar, Dhaka, Bangladesh",
    "course_name": "Community Paramedic Training Course",
    "held_date": "NOVEMBER-2023",
    "period_text": "03 (Three) Months.",
    "placement": "Emergency, Indoor & Outdoor",
    "from_date": "03-11-2025",
    "to_date": "02-02-2026",
    "total_months": "03 (Three)",
    "date": "12-08-2026",
    "rating": "Excellent",
}

TESTIMONIAL = {
    "sl_no": "SL-0001",
    "name": "Aeysha Akter",
    "sd_of": "A Salam Mollah",
    "vill": "Horinkhana",
    "po": "Bagerhat Sadar-9300",
    "ps": "Bagerhat Sadar",
    "dist": "Bagerhat",
    "held_on": "OCTOBER-2025",
    "issue_date": "02/04/2026",
    "registration_no": "13192",
    "roll": "25901765",
    "session": "2023-2024",
    "ref_no": "RCPI/BNC/PROSA-77/2014/663",
    "course_duration": "Two (02) years",
}

# The exact short values that historically stretched a half-empty
# line across the full column ("Soo      blank      space").
TESTIMONIAL_SHORT = {
    "name": "Ufjfkgk",
    "sd_of": "Jfjvkbi",
    "vill": "Bcjv",
    "po": "Jvjvvj",
    "ps": "Jfhc",
    "dist": "Jv M",
    "held_on": "OCTOBER-2025",
    "issue_date": "14/08/2026",
    "registration_no": "Jvjv",
    "roll": "Nvnvj",
    "session": "2023-2024",
}
