import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/certificate_model.dart';
import '../services/certificate_pdf.dart';
import '../services/storage_service.dart';
import '../widgets/certificate_template_picker.dart';
import 'preview_screen.dart';

class CertificateFormScreen extends StatefulWidget {
  const CertificateFormScreen({super.key});

  @override
  State<CertificateFormScreen> createState() => _CertificateFormScreenState();
}

class _CertificateFormScreenState extends State<CertificateFormScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _formKey = GlobalKey<FormState>();

  final _slNoController = TextEditingController();
  final _nameController = TextEditingController();
  final _fatherController = TextEditingController();
  final _motherController = TextEditingController();
  final _regNoController = TextEditingController();
  final _rollNoController = TextEditingController();
  final _sessionController = TextEditingController(text: '2021-22');
  final _instituteController = TextEditingController(
      text: 'Rabeya Community Paramedic Institute, Savar, Dhaka, Bangladesh');
  final _courseController =
      TextEditingController(text: 'Community Paramedic Training Course');
  final _heldDateController = TextEditingController(text: 'NOVEMBER-2023');
  final _periodController = TextEditingController(text: '03 (Three) Months.');
  final _placementController =
      TextEditingController(text: 'Emergency, Indoor & Outdoor');
  final _fromDateController = TextEditingController(text: '03-11-2025');
  final _toDateController = TextEditingController(text: '02-02-2026');
  final _totalMonthsController = TextEditingController(text: '03 (Three)');
  final _dateController = TextEditingController(
      text: DateFormat('dd-MM-yyyy').format(DateTime.now()));

  String _rating = 'None';
  String _template = CertificateTemplates.classic;
  bool _includeSeal = true;
  bool _includeSignature = true;
  bool _includeSerial = true;
  bool _includeDate = true;
  bool _isLoading = false;

  // Bulk state - now INSIDE certificate (user request)
  String? _csvPath;
  List<CertificateModel> _bulkStudents = [];
  List<bool> _selected = [];
  bool _bulkProcessing = false;
  int _bulkProgress = 0;
  bool _mergeSinglePdf = false; // single merged PDF option
  String _bulkStatus = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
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

  /// Stamps the chosen template and seal/signature switches on [cert].
  void _applyLayout(CertificateModel cert) {
    cert.template = _template;
    cert.includeSeal = _includeSeal;
    cert.includeSignature = _includeSignature;
    cert.includeSerial = _includeSerial;
    cert.includeDate = _includeDate;
  }

  Widget _templatePicker() => CertificateTemplatePicker(
        template: _template,
        includeSeal: _includeSeal,
        includeSignature: _includeSignature,
        includeSerial: _includeSerial,
        includeDate: _includeDate,
        enabled: !_bulkProcessing && !_isLoading,
        onTemplateChanged: _setTemplate,
        onSealChanged: (v) => setState(() => _includeSeal = v),
        onSignatureChanged: (v) => setState(() => _includeSignature = v),
        onSerialChanged: (v) => setState(() => _includeSerial = v),
        onDateChanged: (v) => setState(() => _includeDate = v),
      );

  void _setTemplate(String id) => setState(() {
        _template = id;
        // Rating wording differs per template; drop a choice that no longer exists.
        if (!CertificateTemplates.ratings(id).contains(_rating)) _rating = 'None';
      });

  Future<void> _generateSingle() async {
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
        template: _template,
        includeSeal: _includeSeal,
        includeSignature: _includeSignature,
        includeSerial: _includeSerial,
        includeDate: _includeDate,
      );
      final bytes = await CertificatePdfService.generatePdf(cert);
      final cleanName =
          cert.studentName.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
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
    final rows = const CsvToListConverter().convert(content);
    if (rows.isEmpty) return;
    final headers = rows.first.map((e) => e.toString().trim()).toList();
    final List<CertificateModel> parsed = [];
    for (int i = 1; i < rows.length; i++) {
      final row = rows[i];
      if (row.isEmpty) continue;
      final map = <String, dynamic>{};
      for (int j = 0; j < headers.length && j < row.length; j++) {
        map[headers[j]] = row[j];
      }
      if (map['student_name'] != null &&
          map['student_name'].toString().trim().isNotEmpty) {
        parsed.add(CertificateModel.fromMap(map));
      }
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
          const SnackBar(content: Text('Select at least one student')));
      return;
    }

    setState(() {
      _bulkProcessing = true;
      _bulkProgress = 0;
      _bulkStatus = 'Starting...';
    });

    try {
      if (_mergeSinglePdf) {
        // Merge into single PDF - preserve original ratio/orientation (fix portrait issue)
        final mergedDoc = PdfDocument();
        mergedDoc.pageSettings.margins.all = 0;
        int success = 0;
        for (int idx = 0; idx < selectedIndices.length; idx++) {
          final i = selectedIndices[idx];
          final student = _bulkStudents[i];
          setState(() {
            _bulkProgress = idx + 1;
            _bulkStatus = 'Adding [${idx + 1}/${selectedIndices.length}]: ${student.studentName}';
          });
          try {
            _applyLayout(student);
            final bytes = await CertificatePdfService.generatePdf(student);
            final tempDoc = PdfDocument(inputBytes: bytes);
            for (int p = 0; p < tempDoc.pages.count; p++) {
              final srcPage = tempDoc.pages[p];
              mergedDoc.pageSettings.size = srcPage.size;
              final page = mergedDoc.pages.add();
              final template = srcPage.createTemplate();
              page.graphics.drawPdfTemplate(template, Offset.zero, srcPage.size);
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
            'Certificates_Merged_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.pdf';
        await StorageService.savePdf(
            bytes: mergedBytes, filename: filename, subfolder: 'certificates');
        setState(() {
          _bulkStatus =
              'Completed! $success/${selectedIndices.length} merged into single PDF: $filename saved to /Documents/rgen/certificates/';
        });
        if (mounted) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PreviewScreen(
                pdfBytes: mergedBytes,
                title: 'Merged Certificates ($success)',
                filename: filename,
                subfolder: 'certificates',
              ),
            ),
          );
        }
      } else {
        // Separate PDFs
        int success = 0;
        for (int idx = 0; idx < selectedIndices.length; idx++) {
          final i = selectedIndices[idx];
          final student = _bulkStudents[i];
          setState(() {
            _bulkProgress = idx + 1;
            _bulkStatus = 'Generating [${idx + 1}/${selectedIndices.length}]: ${student.studentName}';
          });
          try {
            _applyLayout(student);
            final bytes = await CertificatePdfService.generatePdf(student);
            final cleanName = student.studentName
                .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
            final roll =
                student.rollNo.isNotEmpty ? '_${student.rollNo}' : '';
            final filename =
                '${(idx + 1).toString().padLeft(3, '0')}_${cleanName}${roll}_Certificate.pdf';
            await StorageService.savePdf(
                bytes: bytes, filename: filename, subfolder: 'certificates');
            success++;
          } catch (e) {
            debugPrint('Error $i: $e');
          }
        }
        setState(() {
          _bulkStatus =
              'Completed! $success/${selectedIndices.length} separate PDFs saved to /Documents/rgen/certificates/';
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
        title: const Text('Certificate — Single & Bulk Inside'),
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
          // SINGLE TAB
          _isLoading
              ? const Center(child: CircularProgressIndicator())
              : Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _templatePicker(),
                      const SizedBox(height: 8),
                      _sectionHeader('1. Student Information'),
                      _buildTextField(_nameController, 'Student Full Name', required: true),
                      _buildTextField(_fatherController, 'Father\'s Name', required: true),
                      _buildTextField(_motherController, 'Mother\'s Name', required: true),
                      Row(children: [Expanded(child: _buildTextField(_regNoController, 'Reg No', required: true)), const SizedBox(width: 12), Expanded(child: _buildTextField(_rollNoController, 'Roll No', required: true))]),
                      Row(children: [Expanded(child: _buildTextField(_sessionController, 'Session', required: true)), const SizedBox(width: 12), Expanded(child: _buildTextField(_slNoController, 'Serial No', required: false))]),
                      _buildTextField(_instituteController, 'Institute Name & Address', required: true, maxLines: 2),
                      const SizedBox(height: 16),
                      _sectionHeader('2. Course & Training Details'),
                      _buildTextField(_courseController, 'Course Name', required: true),
                      Row(children: [Expanded(child: _buildTextField(_heldDateController, 'Held Month-Year', required: true)), const SizedBox(width: 12), Expanded(child: _buildTextField(_periodController, 'Duration Text', required: true))]),
                      _buildTextField(_placementController, 'Placement Ward', required: true),
                      Row(children: [Expanded(child: _buildTextField(_fromDateController, 'From Date', required: true)), const SizedBox(width: 12), Expanded(child: _buildTextField(_toDateController, 'To Date', required: true))]),
                      Row(children: [Expanded(child: _buildTextField(_totalMonthsController, 'Total Months', required: true)), const SizedBox(width: 12), Expanded(child: _buildTextField(_dateController, 'Issue Date', required: false))]),
                      const SizedBox(height: 16),
                      _sectionHeader('3. Rating'),
                      DropdownButtonFormField<String>(
                        value: _rating,
                        decoration: const InputDecoration(border: OutlineInputBorder(), labelText: 'Select Rating', prefixIcon: Icon(Icons.star_outline)),
                        items: [const DropdownMenuItem(value: 'None', child: Text('None')), for (final r in CertificateTemplates.ratings(_template)) DropdownMenuItem(value: r, child: Text(r))],
                        onChanged: (val) => setState(() => _rating = val ?? 'None'),
                      ),
                      const SizedBox(height: 24),
                      FilledButton.icon(onPressed: _generateSingle, icon: const Icon(Icons.picture_as_pdf), label: const Text('Generate & Preview Certificate', style: TextStyle(fontSize: 16)), style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16))),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
          // BULK TAB — now INSIDE certificate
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
                        Text('Bulk Generation Inside Certificate', style: TextStyle(fontWeight: FontWeight.bold)),
                        SizedBox(height: 4),
                        Text('CSV bulk now inside certificate form as requested. Select which to generate, choose single merged PDF or separate PDFs.', style: TextStyle(fontSize: 11)),
                      ],
                    ),
                  ),
                ),
                _templatePicker(),
                const SizedBox(height: 8),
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
                    TextButton.icon(
                      onPressed: _bulkStudents.isEmpty ? null : () => setState(() => _selected = List.filled(_bulkStudents.length, true)),
                      icon: const Icon(Icons.select_all, size: 16),
                      label: const Text('Select All', style: TextStyle(fontSize: 11)),
                    ),
                    TextButton.icon(
                      onPressed: _bulkStudents.isEmpty ? null : () => setState(() => _selected = List.filled(_bulkStudents.length, false)),
                      icon: const Icon(Icons.deselect, size: 16),
                      label: const Text('Clear', style: TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
                if (_bulkStatus.isNotEmpty) ...[
                  Text(_bulkStatus, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                ],
                if (_bulkProcessing) ...[
                  LinearProgressIndicator(value: _bulkStudents.isEmpty ? null : _bulkProgress / _bulkStudents.where((e) => _selected[_bulkStudents.indexOf(e)]).length),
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
                            title: Text(s.studentName, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                            subtitle: Text('Roll: ${s.rollNo} | Reg: ${s.regNo}', style: const TextStyle(fontSize: 11)),
                            secondary: CircleAvatar(radius: 14, child: Text('${idx + 1}', style: const TextStyle(fontSize: 11))),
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
                          Text('No CSV loaded. Pick CSV to see selectable list.', style: TextStyle(color: Colors.grey, fontSize: 12)),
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

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary)),
    );
  }

  Widget _buildTextField(TextEditingController controller, String label, {bool required = false, int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        maxLines: maxLines,
        decoration: InputDecoration(labelText: label + (required ? ' *' : ''), border: const OutlineInputBorder(), isDense: true),
        validator: required ? (val) => (val == null || val.trim().isEmpty) ? 'Required' : null : null,
      ),
    );
  }
}
