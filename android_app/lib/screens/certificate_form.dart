import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/certificate_model.dart';
import '../services/certificate_pdf.dart';
import 'preview_screen.dart';

class CertificateFormScreen extends StatefulWidget {
  const CertificateFormScreen({super.key});

  @override
  State<CertificateFormScreen> createState() => _CertificateFormScreenState();
}

class _CertificateFormScreenState extends State<CertificateFormScreen> {
  final _formKey = GlobalKey<FormState>();

  final _slNoController = TextEditingController();
  final _nameController = TextEditingController();
  final _fatherController = TextEditingController();
  final _motherController = TextEditingController();
  final _regNoController = TextEditingController();
  final _rollNoController = TextEditingController();
  final _sessionController = TextEditingController(text: '2021-22');
  final _instituteController = TextEditingController(text: 'Rabeya Community Paramedic Institute, Savar, Dhaka, Bangladesh');
  final _courseController = TextEditingController(text: 'Community Paramedic Training Course');
  final _heldDateController = TextEditingController(text: 'NOVEMBER-2023');
  final _periodController = TextEditingController(text: '03 (Three) Months.');
  final _placementController = TextEditingController(text: 'Emergency, Indoor & Outdoor');
  final _fromDateController = TextEditingController(text: '03-11-2025');
  final _toDateController = TextEditingController(text: '02-02-2026');
  final _totalMonthsController = TextEditingController(text: '03 (Three)');
  final _dateController = TextEditingController(text: DateFormat('dd-MM-yyyy').format(DateTime.now()));

  String _rating = 'None';
  bool _isLoading = false;

  @override
  void dispose() {
    _slNoController.dispose();
    _nameController.dispose();
    _fatherController.dispose();
    _motherController.dispose();
    _regNoController.dispose();
    _rollNoController.dispose();
    _sessionController.dispose();
    _instituteController.dispose();
    _courseController.dispose();
    _heldDateController.dispose();
    _periodController.dispose();
    _placementController.dispose();
    _fromDateController.dispose();
    _toDateController.dispose();
    _totalMonthsController.dispose();
    _dateController.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final cert = CertificateModel(
        slNo: _slNoController.text.trim(),
        studentName: _nameController.text.trim(),
        fatherName: _fatherController.text.trim(),
        motherName: _motherController.text.trim(),
        regNo: _regNoController.text.trim(),
        rollNo: _rollNoController.text.trim(),
        session: _sessionController.text.trim(),
        instituteName: _instituteController.text.trim(),
        courseName: _courseController.text.trim(),
        heldDate: _heldDateController.text.trim(),
        periodText: _periodController.text.trim(),
        placement: _placementController.text.trim(),
        fromDate: _fromDateController.text.trim(),
        toDate: _toDateController.text.trim(),
        totalMonths: _totalMonthsController.text.trim(),
        date: _dateController.text.trim(),
        rating: _rating == 'None' ? '' : _rating,
      );

      final bytes = await CertificatePdfService.generatePdf(cert);

      final cleanName = cert.studentName.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
      final filename = '${cleanName}_Certificate.pdf';

      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => PreviewScreen(
            pdfBytes: bytes,
            title: '${cert.studentName} Certificate',
            filename: filename,
            subfolder: 'certificates',
          ),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error generating certificate: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('New Certificate'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _sectionHeader('1. Student Information'),
                  _buildTextField(_nameController, 'Student Full Name', required: true),
                  _buildTextField(_fatherController, 'Father\'s Name', required: true),
                  _buildTextField(_motherController, 'Mother\'s Name', required: true),
                  Row(
                    children: [
                      Expanded(child: _buildTextField(_regNoController, 'Reg No', required: true)),
                      const SizedBox(width: 12),
                      Expanded(child: _buildTextField(_rollNoController, 'Roll No', required: true)),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(child: _buildTextField(_sessionController, 'Session', required: true)),
                      const SizedBox(width: 12),
                      Expanded(child: _buildTextField(_slNoController, 'Serial No (SL NO)', required: false)),
                    ],
                  ),
                  _buildTextField(_instituteController, 'Institute Name & Address', required: true, maxLines: 2),

                  const SizedBox(height: 16),
                  _sectionHeader('2. Course & Training Details'),
                  _buildTextField(_courseController, 'Course Name', required: true),
                  Row(
                    children: [
                      Expanded(child: _buildTextField(_heldDateController, 'Held Month-Year', required: true)),
                      const SizedBox(width: 12),
                      Expanded(child: _buildTextField(_periodController, 'Duration Text', required: true)),
                    ],
                  ),
                  _buildTextField(_placementController, 'Placement Ward', required: true),
                  Row(
                    children: [
                      Expanded(child: _buildTextField(_fromDateController, 'From Date', required: true)),
                      const SizedBox(width: 12),
                      Expanded(child: _buildTextField(_toDateController, 'To Date', required: true)),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(child: _buildTextField(_totalMonthsController, 'Total Months', required: true)),
                      const SizedBox(width: 12),
                      Expanded(child: _buildTextField(_dateController, 'Issue Date', required: false)),
                    ],
                  ),

                  const SizedBox(height: 16),
                  _sectionHeader('3. Training Evaluation / Rating'),
                  DropdownButtonFormField<String>(
                    value: _rating,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: 'Select Rating',
                      prefixIcon: Icon(Icons.star_outline),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'None', child: Text('None (No checkmark)')),
                      DropdownMenuItem(value: 'Good', child: Text('Good')),
                      DropdownMenuItem(value: 'Very Good', child: Text('Very Good')),
                      DropdownMenuItem(value: 'Excellent', child: Text('Excellent')),
                    ],
                    onChanged: (val) => setState(() => _rating = val ?? 'None'),
                  ),

                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _generate,
                    icon: const Icon(Icons.picture_as_pdf),
                    label: const Text('Generate & Preview Certificate', style: TextStyle(fontSize: 16)),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary),
      ),
    );
  }

  Widget _buildTextField(TextEditingController controller, String label, {bool required = false, int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label + (required ? ' *' : ''),
          border: const OutlineInputBorder(),
        ),
        validator: required
            ? (val) => (val == null || val.trim().isEmpty) ? 'This field is required' : null
            : null,
      ),
    );
  }
}
