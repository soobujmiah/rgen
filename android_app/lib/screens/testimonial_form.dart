import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/testimonial_model.dart';
import '../services/testimonial_pdf.dart';
import '../services/storage_service.dart';
import 'preview_screen.dart';

class TestimonialFormScreen extends StatefulWidget {
  const TestimonialFormScreen({super.key});

  @override
  State<TestimonialFormScreen> createState() => _TestimonialFormScreenState();
}

class _TestimonialFormScreenState extends State<TestimonialFormScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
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

  // Bulk inside testimonial
  String? _csvPath;
  List<TestimonialModel> _bulkStudents = [];
  List<bool> _selected = [];
  bool _bulkProcessing = false;
  int _bulkProgress = 0;
  bool _mergeSinglePdf = false;
  String _bulkStatus = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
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

  Future<void> _generateSingle() async {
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
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickCsv() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
    );
    if (result == null || result.files.single.path == null) return;
    final path = result.files.single.path!;
    final content = await File(path).readAsString(encoding: utf8);
    final rows = const CsvToListConverter(shouldParseNumbers: false)
        .convert(content, eol: '\n');
    if (rows.isEmpty) return;
    final headers = rows.first
        .map((e) => e.toString().trim().replaceAll('\uFEFF', '').toLowerCase())
        .toList();
    final List<TestimonialModel> parsed = [];
    for (int i = 1; i < rows.length; i++) {
      final row = rows[i];
      if (row.isEmpty) continue;
      final map = <String, dynamic>{};
      for (int j = 0; j < headers.length && j < row.length; j++) {
        map[headers[j]] = row[j];
      }
      final name = map['name']?.toString().trim() ?? '';
      if (name.isEmpty) continue;
      parsed.add(TestimonialModel.fromMap(map));
    }
    setState(() {
      _csvPath = path;
      _bulkStudents = parsed;
      _selected = List.filled(parsed.length, true);
      _bulkStatus = 'Found ${parsed.length} records. Select which to generate.';
    });
  }

  Future<void> _generateBulk() async {
    final selectedIndices = <int>[];
    for (int i = 0; i < _selected.length; i++) {
      if (_selected[i]) selectedIndices.add(i);
    }
    if (selectedIndices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Select at least one')));
      return;
    }
    setState(() {
      _bulkProcessing = true;
      _bulkProgress = 0;
      _bulkStatus = 'Starting...';
    });
    try {
      if (_mergeSinglePdf) {
        // Testimonial is landscape 842x595 - MUST preserve landscape, not portrait
        final mergedDoc = PdfDocument();
        mergedDoc.pageSettings.margins.all = 0;
        mergedDoc.pageSettings.size = const Size(842, 595);
        mergedDoc.pageSettings.orientation = PdfPageOrientation.landscape;
        int success = 0;
        for (int idx = 0; idx < selectedIndices.length; idx++) {
          final i = selectedIndices[idx];
          final student = _bulkStudents[i];
          if (student.slNo.trim().isEmpty) {
            student.slNo = (i + 1).toString().padLeft(4, '0');
          }
          setState(() {
            _bulkProgress = idx + 1;
            _bulkStatus =
                'Adding [${idx + 1}/${selectedIndices.length}]: ${student.name}';
          });
          try {
            final bytes = await TestimonialPdfService.generatePdf(student);
            final tempDoc = PdfDocument(inputBytes: bytes);
            for (int p = 0; p < tempDoc.pages.count; p++) {
              final srcPage = tempDoc.pages[p];
              // Force landscape size for testimonial
              mergedDoc.pageSettings.size = const Size(842, 595);
              mergedDoc.pageSettings.orientation = PdfPageOrientation.landscape;
              final page = mergedDoc.pages.add();
              final template = srcPage.createTemplate();
              page.graphics.drawPdfTemplate(template, Offset.zero, const Size(842, 595));
            }
            tempDoc.dispose();
            success++;
          } catch (e) {
            debugPrint('Failed $i: $e');
          }
        }
        final mergedBytes = Uint8List.fromList(mergedDoc.saveSync());
        mergedDoc.dispose();
        final filename =
            'Testimonials_Merged_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.pdf';
        await StorageService.savePdf(
            bytes: mergedBytes, filename: filename, subfolder: 'testimonials');
        setState(() {
          _bulkStatus =
              'Completed! $success/${selectedIndices.length} merged into single PDF: $filename';
        });
        if (mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PreviewScreen(
                pdfBytes: mergedBytes,
                title: 'Merged Testimonials ($success)',
                filename: filename,
                subfolder: 'testimonials',
              ),
            ),
          );
        }
      } else {
        int success = 0;
        for (int idx = 0; idx < selectedIndices.length; idx++) {
          final i = selectedIndices[idx];
          final student = _bulkStudents[i];
          if (student.slNo.trim().isEmpty) {
            student.slNo = (i + 1).toString().padLeft(4, '0');
          }
          setState(() {
            _bulkProgress = idx + 1;
            _bulkStatus =
                'Generating [${idx + 1}/${selectedIndices.length}]: ${student.name}';
          });
          try {
            final bytes = await TestimonialPdfService.generatePdf(student);
            final base = student.suggestedFilename
                .replaceAll('.pdf', '')
                .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
            final roll = student.roll.trim().isNotEmpty
                ? '_${student.roll.trim()}'
                : '';
            final filename =
                '${(idx + 1).toString().padLeft(3, '0')}_$base$roll.pdf';
            await StorageService.savePdf(
                bytes: bytes, filename: filename, subfolder: 'testimonials');
            success++;
          } catch (e) {
            debugPrint('Failed $i: $e');
          }
        }
        setState(() {
          _bulkStatus =
              'Completed! $success/${selectedIndices.length} separate PDFs saved to /Documents/rgen/testimonials/';
        });
      }
    } finally {
      if (mounted) setState(() => _bulkProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Testimonial — Single & Bulk Inside'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.person), text: 'Single'),
            Tab(icon: Icon(Icons.table_chart), text: 'Bulk CSV Inside'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // SINGLE
          _isLoading
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('Rendering...'),
                    ],
                  ),
                )
              : Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _sectionHeader('Student Information', Icons.person_outline, Colors.deepPurple),
                      _field(_nameController, 'Student Full Name', hint: 'e.g. Aeysha Akter', required: true),
                      _field(_sdOfController, 'S/D of (Guardian Name)', hint: 'e.g. A Salam Mollah', required: true),
                      const SizedBox(height: 8),
                      _sectionHeader('Address', Icons.location_on_outlined, Colors.teal),
                      _field(_villController, 'Village (Vill)', hint: 'e.g. Horinkhana', required: true),
                      _field(_poController, 'Post Office (P.O)', hint: 'e.g. Bagerhat Sadar-9300', required: true),
                      _field(_psController, 'Police Station (P.S)', hint: 'e.g. Bagerhat Sadar', required: true),
                      _field(_distController, 'District (Dist)', hint: 'e.g. Bagerhat', required: true),
                      const SizedBox(height: 8),
                      _sectionHeader('Examination & Registration', Icons.assignment_outlined, Colors.indigo),
                      _field(_heldOnController, 'Final Exam Held On', hint: 'e.g. OCTOBER-2025', required: true),
                      _field(_registrationNoController, 'Registration No', hint: 'e.g. 13192', required: true),
                      _field(_rollController, 'Roll', hint: 'e.g. 25901765', required: true),
                      _field(_sessionController, 'Session', hint: 'e.g. 2023-2024', required: true),
                      const SizedBox(height: 8),
                      _sectionHeader('Document Details', Icons.description_outlined, Colors.orange),
                      _field(_issueDateController, 'Issue Date', hint: 'DD/MM/YYYY', required: true, readOnly: true, onTap: _pickIssueDate, suffix: IconButton(icon: const Icon(Icons.calendar_today, size: 20), onPressed: _pickIssueDate)),
                      _field(_refNoController, 'Reference No (Ref#)', hint: 'e.g. RCPI/BNC/PROSA-77/2014/663', required: true),
                      _field(_courseDurationController, 'Course Duration', hint: 'e.g. Two (02) years', required: true),
                      _field(_slNoController, 'Serial No (SL)', hint: 'e.g. 14 (prints as SL- 0014) - leave blank to hide'),
                      const SizedBox(height: 24),
                      FilledButton.icon(onPressed: _generateSingle, icon: const Icon(Icons.picture_as_pdf), label: const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Generate Testimonial PDF', style: TextStyle(fontSize: 16)))),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
          // BULK INSIDE TESTIMONIAL
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Bulk Testimonials Inside — as requested', style: TextStyle(fontWeight: FontWeight.bold)),
                        SizedBox(height: 4),
                        Text('Now inside testimonial form. Select which to generate, single merged PDF or separate PDFs.', style: TextStyle(fontSize: 11)),
                      ],
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _bulkProcessing ? null : _pickCsv,
                  icon: const Icon(Icons.upload_file),
                  label: Text(_csvPath == null ? 'Select CSV File' : 'File: ${_csvPath!.split('/').last}'),
                  style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Single merged PDF?', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        subtitle: Text(_mergeSinglePdf ? 'One PDF with all' : 'Separate PDFs', style: const TextStyle(fontSize: 10)),
                        value: _mergeSinglePdf,
                        onChanged: _bulkProcessing ? null : (v) => setState(() => _mergeSinglePdf = v),
                      ),
                    ),
                    TextButton.icon(onPressed: _bulkStudents.isEmpty ? null : () => setState(() => _selected = List.filled(_bulkStudents.length, true)), icon: const Icon(Icons.select_all, size: 16), label: const Text('Select All', style: TextStyle(fontSize: 11))),
                    TextButton.icon(onPressed: _bulkStudents.isEmpty ? null : () => setState(() => _selected = List.filled(_bulkStudents.length, false)), icon: const Icon(Icons.deselect, size: 16), label: const Text('Clear', style: TextStyle(fontSize: 11))),
                  ],
                ),
                if (_bulkStatus.isNotEmpty) ...[
                  Text(_bulkStatus, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                ],
                if (_bulkProcessing) ...[
                  LinearProgressIndicator(value: _bulkStudents.isEmpty ? null : _bulkProgress / (_selected.where((e) => e).length == 0 ? 1 : _selected.where((e) => e).length)),
                  const SizedBox(height: 8),
                ],
                if (_bulkStudents.isNotEmpty)
                  Expanded(
                    child: ListView.builder(
                      itemCount: _bulkStudents.length,
                      itemBuilder: (ctx, idx) {
                        final s = _bulkStudents[idx];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 4),
                          child: CheckboxListTile(
                            dense: true,
                            value: _selected[idx],
                            onChanged: _bulkProcessing ? null : (v) => setState(() => _selected[idx] = v ?? false),
                            title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                            subtitle: Text('Roll: ${s.roll} | Reg: ${s.registrationNo}\nVill: ${s.vill}, Dist: ${s.dist}', style: const TextStyle(fontSize: 11), maxLines: 2),
                            secondary: CircleAvatar(radius: 14, child: Text('${idx + 1}', style: const TextStyle(fontSize: 11))),
                            isThreeLine: true,
                          ),
                        );
                      },
                    ),
                  )
                else
                  const Expanded(
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.table_chart_outlined, size: 48, color: Colors.grey),
                          SizedBox(height: 8),
                          Text('No CSV loaded.', style: TextStyle(color: Colors.grey, fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _bulkProcessing || _bulkStudents.isEmpty ? null : _generateBulk,
                  icon: const Icon(Icons.bolt),
                  label: Text(_mergeSinglePdf ? 'Generate Merged PDF (${_selected.where((e) => e).length} selected)' : 'Generate Separate PDFs (${_selected.where((e) => e).length} selected)'),
                  style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Row(children: [Icon(icon, size: 20, color: color), const SizedBox(width: 8), Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: color)), const SizedBox(width: 12), Expanded(child: Divider(color: color.withOpacity(0.3)))]),
    );
  }

  Widget _field(TextEditingController controller, String label, {String? hint, bool required = false, bool readOnly = false, VoidCallback? onTap, Widget? suffix, TextInputType? keyboardType}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        readOnly: readOnly,
        onTap: onTap,
        keyboardType: keyboardType,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(labelText: required ? '$label *' : label, hintText: hint, border: const OutlineInputBorder(), isDense: true, suffixIcon: suffix),
        validator: required ? (value) => (value == null || value.trim().isEmpty) ? 'Required' : null : null,
      ),
    );
  }
}
