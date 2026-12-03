import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/certificate_model.dart';
import '../services/certificate_pdf.dart';
import '../services/image_export_service.dart';
import '../services/pdf_merge_util.dart';
import '../services/spreadsheet_template_service.dart';
import '../services/storage_service.dart';
import '../services/studio_data_service.dart';
import '../widgets/certificate_template_picker.dart';
import '../widgets/csv_template_sheet.dart';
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

  void _applyLayout(CertificateModel cert) {
    cert.template = _template;
    cert.includeSeal = _includeSeal;
    cert.includeSignature = _includeSignature;
    cert.includeSerial = _includeSerial;
    cert.includeDate = _includeDate;
  }

  void _openCsvTemplateSheet() {
    showCsvTemplateExportSheet(
      context,
      SpreadsheetTemplateService.certificateSpec(),
    );
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'xlsx'],
      );
      if (result == null || result.files.single.path == null) return;
      final path = result.files.single.path!;
      final rows = await StudioDataService.readRows(path);
      final List<CertificateModel> parsed = [];
      for (final map in rows) {
        final studentName = (map['student_name'] ?? map['name'] ?? '').trim();
        if (studentName.isEmpty) continue;
        final normalized = <String, dynamic>{...map};
        normalized['student_name'] ??= studentName;
        parsed.add(CertificateModel.fromMap(normalized));
      }
      if (!mounted) return;
      setState(() {
        _filePath = path;
        _students = parsed;
        _selected = List.filled(parsed.length, true);
        _statusMessage = parsed.isEmpty
            ? 'No valid records found. Use Export Template to check column names.'
            : 'Found ${parsed.length} records. Select which to generate.';
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not read file: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _generateAll() async {
    final selectedIndices = <int>[];
    for (int i = 0; i < _selected.length; i++) {
      if (_selected[i]) selectedIndices.add(i);
    }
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
              PdfMergeUtil.addPageFrom(mergedDoc, tempDoc.pages[p]);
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
        final mergedPath = await StorageService.savePdf(
            bytes: mergedBytes, filename: filename, subfolder: 'certificates');
        setState(() => _statusMessage = mergedPath == null
            ? 'Merged $success/${selectedIndices.length} but the file could not be saved — check storage permission.'
            : 'Completed! $success/${selectedIndices.length} merged into $filename\n$mergedPath');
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
        int successCount = 0, imageCount = 0, saveFailures = 0;
        String savedDir = '';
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
            final savedPdf = await StorageService.savePdf(
                bytes: bytes, filename: filename, subfolder: 'certificates');
            if (savedPdf == null) {
              saveFailures++;
              debugPrint('Could not save $filename');
              continue;
            }
            savedDir = savedPdf;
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
        final where = savedDir.isEmpty
            ? ''
            : ' to ${savedDir.substring(0, savedDir.lastIndexOf('/') > 0 ? savedDir.lastIndexOf('/') : savedDir.length)}';
        setState(() => _statusMessage = saveFailures == 0
            ? 'Completed! $successCount/${selectedIndices.length} saved$imageNote$where'
            : 'Saved $successCount/${selectedIndices.length}$imageNote — $saveFailures file(s) could not be written (storage permission).');
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedCount = _selected.where((e) => e).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bulk Certificates — CSV / XLSX'),
        actions: [
          IconButton(
            tooltip: 'Export CSV / Excel Template',
            icon: const Icon(Icons.download_for_offline_outlined),
            onPressed: _openCsvTemplateSheet,
          ),
        ],
      ),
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
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isProcessing ? null : _pickFile,
                    icon: const Icon(Icons.upload_file),
                    label: Text(
                      _filePath == null ? 'Select CSV / XLSX' : _filePath!.split('/').last,
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  onPressed: _isProcessing ? null : _openCsvTemplateSheet,
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: const Text('Template'),
                  style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Single merged PDF?', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    subtitle: Text(_mergeSinglePdf ? 'One PDF with all' : 'Separate PDFs', style: const TextStyle(fontSize: 10)),
                    value: _mergeSinglePdf,
                    onChanged: _isProcessing ? null : (v) => setState(() => _mergeSinglePdf = v),
                  ),
                ),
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
              if (!_mergeSinglePdf)
                Row(
                  children: [
                    Expanded(
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: _alsoExportImages,
                        onChanged: _isProcessing ? null : (v) => setState(() => _alsoExportImages = v),
                        title: const Text('Also export images', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        subtitle: const Text('Saves picture next to PDF', style: TextStyle(fontSize: 10)),
                      ),
                    ),
                    if (_alsoExportImages)
                      SegmentedButton<ImageFormat>(
                        segments: const [
                          ButtonSegment(value: ImageFormat.png, label: Text('PNG', style: TextStyle(fontSize: 11))),
                          ButtonSegment(value: ImageFormat.jpg, label: Text('JPG', style: TextStyle(fontSize: 11))),
                        ],
                        selected: {_imageFormat},
                        onSelectionChanged: _isProcessing ? null : (v) => setState(() => _imageFormat = v.first),
                      ),
                  ],
                ),
              if (_isProcessing) ...[
                LinearProgressIndicator(value: selectedCount == 0 ? null : _progress / selectedCount),
                const SizedBox(height: 6),
                Text(_statusMessage, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
              ],
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _isProcessing ? null : _generateAll,
                icon: const Icon(Icons.bolt),
                label: Text(_mergeSinglePdf ? 'Generate Merged PDF ($selectedCount selected)' : 'Generate Separate PDFs ($selectedCount selected)'),
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
              ),
            ] else ...[
              const Expanded(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.table_chart_outlined, size: 64, color: Colors.grey),
                      SizedBox(height: 12),
                      Text('No CSV / XLSX loaded.', style: TextStyle(color: Colors.grey, fontSize: 13)),
                      SizedBox(height: 4),
                      Text('Tap "Template" to export a sample or blank CSV/XLSX.', style: TextStyle(color: Colors.grey, fontSize: 11)),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
