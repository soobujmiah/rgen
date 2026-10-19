import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:csv/csv.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../models/certificate_model.dart';
import '../services/certificate_pdf.dart';
import '../services/storage_service.dart';
import '../services/image_export_service.dart';
import '../widgets/certificate_template_picker.dart';
import 'preview_screen.dart';

class BulkCsvScreen extends StatefulWidget {
  const BulkCsvScreen({super.key});
  @override
  State<BulkCsvScreen> createState() => _BulkCsvScreenState();
}

class _BulkCsvScreenState extends State<BulkCsvScreen> {
  String? _filePath;
  List<CertificateModel> _students = [];
  List<bool> _selected = [];
  bool _isProcessing = false;
  bool _alsoExportImages = false;
  ImageFormat _imageFormat = ImageFormat.png;
  int _progress = 0;
  String _statusMessage = '';
  bool _mergeSinglePdf = false;
  String _template = CertificateTemplates.classic;
  bool _includeSeal = true;
  bool _includeSignature = true;
  bool _includeSerial = true;
  bool _includeDate = true;

  /// Stamps the chosen template and seal/signature switches on [cert].
  void _applyLayout(CertificateModel cert) {
    cert.template = _template;
    cert.includeSeal = _includeSeal;
    cert.includeSignature = _includeSignature;
    cert.includeSerial = _includeSerial;
    cert.includeDate = _includeDate;
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
    );
    if (result != null && result.files.single.path != null) {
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
        if (map['student_name'] != null && map['student_name'].toString().trim().isNotEmpty) {
          parsed.add(CertificateModel.fromMap(map));
        }
      }
      setState(() {
        _filePath = path;
        _students = parsed;
        _selected = List.filled(parsed.length, true);
        _statusMessage = 'Found ${parsed.length} records. Select which to generate.';
      });
    }
  }

  Future<void> _generateAll() async {
    final selectedIndices = <int>[];
    for (int i = 0; i < _selected.length; i++) if (_selected[i]) selectedIndices.add(i);
    if (selectedIndices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select at least one')));
      return;
    }
    setState(() {
      _isProcessing = true;
      _progress = 0;
      _statusMessage = 'Starting...';
    });
    try {
      if (_mergeSinglePdf) {
        final mergedDoc = PdfDocument();
        mergedDoc.pageSettings.margins.all = 0;
        int success = 0;
        for (int idx = 0; idx < selectedIndices.length; idx++) {
          final i = selectedIndices[idx];
          final student = _students[i];
          setState(() {
            _progress = idx + 1;
            _statusMessage = 'Adding [${idx + 1}/${selectedIndices.length}]: ${student.studentName}';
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
        final filename = 'Certificates_Merged_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.pdf';
        await StorageService.savePdf(bytes: mergedBytes, filename: filename, subfolder: 'certificates');
        setState(() => _statusMessage = 'Completed! $success/${selectedIndices.length} merged into $filename');
        if (mounted) {
          Navigator.push(context, MaterialPageRoute(builder: (_) => PreviewScreen(pdfBytes: mergedBytes, title: 'Merged Certificates ($success)', filename: filename, subfolder: 'certificates')));
        }
      } else {
        int successCount = 0, imageCount = 0;
        for (int idx = 0; idx < selectedIndices.length; idx++) {
          final i = selectedIndices[idx];
          final student = _students[i];
          setState(() {
            _progress = idx + 1;
            _statusMessage = 'Generating [${idx + 1}/${selectedIndices.length}]: ${student.studentName}';
          });
          try {
            _applyLayout(student);
            final bytes = await CertificatePdfService.generatePdf(student);
            final cleanName = student.studentName.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
            final roll = student.rollNo.isNotEmpty ? '_${student.rollNo}' : '';
            final filename = '${(idx + 1).toString().padLeft(3, '0')}_${cleanName}${roll}_Certificate.pdf';
            await StorageService.savePdf(bytes: bytes, filename: filename, subfolder: 'certificates');
            if (_alsoExportImages) {
              try {
                final images = await ImageExportService.rasterise(pdfBytes: bytes, baseName: filename, format: _imageFormat);
                for (final image in images) {
                  await StorageService.saveBytes(bytes: image.bytes, filename: image.filename, subfolder: 'certificates');
                }
                imageCount += images.length;
              } catch (e) {
                debugPrint('Image export failed: $e');
              }
            }
            successCount++;
          } catch (e) {
            debugPrint('Error: $e');
          }
        }
        final imageNote = _alsoExportImages ? ' (+$imageCount ${_imageFormat.label})' : '';
        setState(() => _statusMessage = 'Completed! $successCount/${selectedIndices.length} saved$imageNote to /sdcard/Documents/rgen/certificates/');
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bulk CSV Generator — Selectable + Merged')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CertificateTemplatePicker(
              template: _template,
              includeSeal: _includeSeal,
              includeSignature: _includeSignature,
              includeSerial: _includeSerial,
              includeDate: _includeDate,
              enabled: !_isProcessing,
              onTemplateChanged: (id) => setState(() => _template = id),
              onSealChanged: (v) => setState(() => _includeSeal = v),
              onSignatureChanged: (v) => setState(() => _includeSignature = v),
              onSerialChanged: (v) => setState(() => _includeSerial = v),
              onDateChanged: (v) => setState(() => _includeDate = v),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _isProcessing ? null : _pickFile,
              icon: const Icon(Icons.upload_file),
              label: Text(_filePath == null ? 'Select CSV File' : 'File: ${_filePath!.split('/').last}'),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: SwitchListTile(contentPadding: EdgeInsets.zero, dense: true, title: const Text('Single merged PDF?', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)), subtitle: Text(_mergeSinglePdf ? 'One PDF with all' : 'Separate PDFs', style: const TextStyle(fontSize: 10)), value: _mergeSinglePdf, onChanged: _isProcessing ? null : (v) => setState(() => _mergeSinglePdf = v))),
                TextButton.icon(onPressed: _students.isEmpty ? null : () => setState(() => _selected = List.filled(_students.length, true)), icon: const Icon(Icons.select_all, size: 16), label: const Text('All', style: TextStyle(fontSize: 11))),
                TextButton.icon(onPressed: _students.isEmpty ? null : () => setState(() => _selected = List.filled(_students.length, false)), icon: const Icon(Icons.deselect, size: 16), label: const Text('Clear', style: TextStyle(fontSize: 11))),
              ],
            ),
            if (_students.isNotEmpty) ...[
              Text(_statusMessage, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  itemCount: _students.length,
                  itemBuilder: (ctx, idx) {
                    final s = _students[idx];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 4),
                      child: CheckboxListTile(
                        dense: true,
                        value: _selected[idx],
                        onChanged: _isProcessing ? null : (v) => setState(() => _selected[idx] = v ?? false),
                        title: Text(s.studentName, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        subtitle: Text('Roll: ${s.rollNo} | Reg: ${s.regNo}', style: const TextStyle(fontSize: 11)),
                        secondary: CircleAvatar(radius: 14, child: Text('${idx + 1}', style: const TextStyle(fontSize: 11))),
                      ),
                    );
                  },
                ),
              ),
              SwitchListTile(contentPadding: EdgeInsets.zero, dense: true, value: _alsoExportImages, onChanged: _isProcessing ? null : (v) => setState(() => _alsoExportImages = v), title: const Text('Also export images', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)), subtitle: const Text('Saves picture next to PDF', style: TextStyle(fontSize: 10))),
              if (_isProcessing) ...[LinearProgressIndicator(value: _selected.where((e) => e).length == 0 ? null : _progress / _selected.where((e) => e).length), const SizedBox(height: 6), Text(_statusMessage, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11))],
              const SizedBox(height: 8),
              FilledButton.icon(onPressed: _isProcessing ? null : _generateAll, icon: const Icon(Icons.bolt), label: Text(_mergeSinglePdf ? 'Generate Merged PDF (${_selected.where((e) => e).length} selected)' : 'Generate Separate PDFs (${_selected.where((e) => e).length} selected)'), style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14))),
            ] else ...[
              const Expanded(child: Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.table_chart_outlined, size: 64, color: Colors.grey), SizedBox(height: 12), Text('No CSV loaded.', style: TextStyle(color: Colors.grey, fontSize: 12))]))),
            ],
          ],
        ),
      ),
    );
  }
}
