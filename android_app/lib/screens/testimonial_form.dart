import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/testimonial_model.dart';
import '../services/testimonial_pdf.dart';
import 'preview_screen.dart';

/// ===================================================================
/// RGEN - Testimonial entry form
/// ===================================================================
/// Every one of the 13 document fields is editable here, grouped into
/// four logical sections so the form stays scannable on a phone:
///
///   1. Student      - name, guardian
///   2. Address      - vill, P.O, P.S, dist
///   3. Examination  - held on, session, registration no, roll
///   4. Document     - issue date, ref no, course duration
/// ===================================================================
class TestimonialFormScreen extends StatefulWidget {
  const TestimonialFormScreen({super.key});

  @override
  State<TestimonialFormScreen> createState() => _TestimonialFormScreenState();
}

class _TestimonialFormScreenState extends State<TestimonialFormScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _sdOfController = TextEditingController();
  final _villController = TextEditingController();
  final _poController = TextEditingController();
  final _psController = TextEditingController();
  final _distController = TextEditingController();
  final _heldOnController =
      TextEditingController(text: TestimonialModel.defaultHeldOn);
  final _issueDateController = TextEditingController(
      text: DateFormat('dd/MM/yyyy').format(DateTime.now()));
  final _registrationNoController = TextEditingController();
  final _rollController = TextEditingController();
  final _sessionController =
      TextEditingController(text: TestimonialModel.defaultSession);
  final _refNoController =
      TextEditingController(text: TestimonialModel.defaultRefNo);
  final _courseDurationController =
      TextEditingController(text: TestimonialModel.defaultCourseDuration);
  final _slNoController = TextEditingController();

  bool _isLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _sdOfController.dispose();
    _villController.dispose();
    _poController.dispose();
    _psController.dispose();
    _distController.dispose();
    _heldOnController.dispose();
    _issueDateController.dispose();
    _registrationNoController.dispose();
    _rollController.dispose();
    _sessionController.dispose();
    _refNoController.dispose();
    _courseDurationController.dispose();
    _slNoController.dispose();
    super.dispose();
  }

  Future<void> _pickIssueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2015),
      lastDate: DateTime(2040),
    );
    if (picked != null) {
      setState(() {
        _issueDateController.text = DateFormat('dd/MM/yyyy').format(picked);
      });
    }
  }

  Future<void> _generate() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final model = TestimonialModel(
      name: _nameController.text.trim(),
      sdOf: _sdOfController.text.trim(),
      vill: _villController.text.trim(),
      po: _poController.text.trim(),
      ps: _psController.text.trim(),
      dist: _distController.text.trim(),
      heldOn: _heldOnController.text.trim(),
      issueDate: _issueDateController.text.trim(),
      registrationNo: _registrationNoController.text.trim(),
      roll: _rollController.text.trim(),
      session: _sessionController.text.trim(),
      refNo: _refNoController.text.trim(),
      courseDuration: _courseDurationController.text.trim(),
      slNo: _slNoController.text.trim(),
    );

    try {
      final bytes = await TestimonialPdfService.generatePdf(model);
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => PreviewScreen(
            pdfBytes: bytes,
            title: 'Testimonial - ${model.name}',
            filename: model.suggestedFilename,
            subfolder: 'testimonials',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error generating testimonial: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Generate Testimonial')),
      body: _isLoading
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Rendering Testimonial PDF...'),
                ],
              ),
            )
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _sectionHeader('Student Information', Icons.person_outline,
                      Colors.deepPurple),
                  _field(_nameController, 'Student Full Name',
                      hint: 'e.g. Aeysha Akter', required: true),
                  _field(_sdOfController, 'S/D of (Guardian Name)',
                      hint: 'e.g. A Salam Mollah', required: true),

                  const SizedBox(height: 8),
                  _sectionHeader(
                      'Address', Icons.location_on_outlined, Colors.teal),
                  _field(_villController, 'Village (Vill)',
                      hint: 'e.g. Horinkhana', required: true),
                  _field(_poController, 'Post Office (P.O)',
                      hint: 'e.g. Bagerhat Sadar-9300', required: true),
                  _field(_psController, 'Police Station (P.S)',
                      hint: 'e.g. Bagerhat Sadar', required: true),
                  _field(_distController, 'District (Dist)',
                      hint: 'e.g. Bagerhat', required: true),

                  const SizedBox(height: 8),
                  _sectionHeader('Examination & Registration',
                      Icons.assignment_outlined, Colors.indigo),
                  _field(_heldOnController, 'Final Exam Held On',
                      hint: 'e.g. OCTOBER-2025', required: true),
                  _field(_registrationNoController, 'Registration No',
                      hint: 'e.g. 13192',
                      required: true,
                      keyboardType: TextInputType.text),
                  _field(_rollController, 'Roll',
                      hint: 'e.g. 25901765',
                      required: true,
                      keyboardType: TextInputType.text),
                  _field(_sessionController, 'Session',
                      hint: 'e.g. 2023-2024', required: true),

                  const SizedBox(height: 8),
                  _sectionHeader('Document Details',
                      Icons.description_outlined, Colors.orange),
                  _field(
                    _issueDateController,
                    'Issue Date',
                    hint: 'DD/MM/YYYY',
                    required: true,
                    readOnly: true,
                    onTap: _pickIssueDate,
                    suffix: IconButton(
                      icon: const Icon(Icons.calendar_today, size: 20),
                      onPressed: _pickIssueDate,
                    ),
                  ),
                  _field(_refNoController, 'Reference No (Ref#)',
                      hint: 'e.g. RCPI/BNC/PROSA-77/2014/663', required: true),
                  _field(_courseDurationController, 'Course Duration',
                      hint: 'e.g. Two (02) years', required: true),
                  _field(_slNoController, 'Serial No (SL)',
                      hint: 'e.g. 14 (prints as SL- 0014) - leave blank to hide'),

                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _generate,
                    icon: const Icon(Icons.picture_as_pdf),
                    label: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('Generate Testimonial PDF',
                          style: TextStyle(fontSize: 16)),
                    ),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
    );
  }

  Widget _sectionHeader(String title, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.bold, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(child: Divider(color: color.withOpacity(0.3))),
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? hint,
    bool required = false,
    bool readOnly = false,
    VoidCallback? onTap,
    Widget? suffix,
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        readOnly: readOnly,
        onTap: onTap,
        keyboardType: keyboardType,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
          hintText: hint,
          border: const OutlineInputBorder(),
          isDense: true,
          suffixIcon: suffix,
        ),
        validator: required
            ? (value) => (value == null || value.trim().isEmpty)
                ? 'This field is required'
                : null
            : null,
      ),
    );
  }
}
