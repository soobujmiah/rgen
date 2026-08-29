import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:csv/csv.dart';
import 'package:intl/intl.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import '../models/testimonial_model.dart';
import '../services/testimonial_pdf.dart';
import '../services/storage_service.dart';
import '../services/image_export_service.dart';
import 'preview_screen.dart';

class BulkTestimonialScreen extends StatefulWidget {
  const BulkTestimonialScreen({super.key});
  @override
  State<BulkTestimonialScreen> createState() => _BulkTestimonialScreenState();
}

class _BulkTestimonialScreenState extends State<BulkTestimonialScreen> {
  String? _filePath;
  List<TestimonialModel> _students = [];
  List<bool> _selected = [];
  bool _isProcessing = false;
  bool _alsoExportImages = false;
  ImageFormat _imageFormat = ImageFormat.png;
  int _progress = 0;
  String _statusMessage = '';
  bool _mergeSinglePdf = false;

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['csv']);
    if (result == null || result.files.single.path == null) return;
    final path = result.files.single.path!;
    final content = await File(path).readAsString(encoding: utf8);
    final rows = const CsvToListConverter(shouldParseNumbers: false).convert(content, eol: '\n');
    if (rows.isEmpty) return;
    final headers = rows.first.map((e) => e.toString().trim().replaceAll('\uFEFF', '').toLowerCase()).toList();
    final List<TestimonialModel> parsed = [];
    for (int i = 1; i < rows.length; i++) {
      final row = rows[i];
      if (row.isEmpty) continue;
      final map = <String, dynamic>{};
      for (int j = 0; j < headers.length && j < row.length; j++) map[headers[j]] = row[j];
      final name = map['name']?.toString().trim() ?? '';
      if (name.isEmpty) continue;
      parsed.add(TestimonialModel.fromMap(map));
    }
    setState(() {
      _filePath = path;
      _students = parsed;
      _selected = List.filled(parsed.length, true);
      _statusMessage = 'Found ${parsed.length} records. Select which to generate.';
    });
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
        // Testimonial MUST stay landscape 842x595, not portrait
        final mergedDoc = PdfDocument();
        mergedDoc.pageSettings.margins.all = 0;
        mergedDoc.pageSettings.size = const Size(842, 595);
        mergedDoc.pageSettings.orientation = PdfPageOrientation.landscape;
        int success = 0;
        for (int idx = 0; idx < selectedIndices.length; idx++) {
          final i = selectedIndices[idx];
          final student = _students[i];
          if (student.slNo.trim().isEmpty) student.slNo = (i + 1).toString().padLeft(4, '0');
          setState(() {
            _progress = idx + 1;
            _statusMessage = 'Adding [${idx + 1}/${selectedIndices.length}]: ${student.name}';
          });
          try {
            final bytes = await TestimonialPdfService.generatePdf(student);
            final tempDoc = PdfDocument(inputBytes: bytes);
            for (int p = 0; p < tempDoc.pages.count; p++) {
              final srcPage = tempDoc.pages[p];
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
        final filename = 'Testimonials_Merged_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.pdf';
        await StorageService.savePdf(bytes: mergedBytes, filename: filename, subfolder: 'testimonials');
        setState(() => _statusMessage = 'Completed! $success/${selectedIndices.length} merged into $filename');
        if (mounted) {
          Navigator.push(context, MaterialPageRoute(builder: (_) => PreviewScreen(pdfBytes: mergedBytes, title: 'Merged Testimonials ($success)', filename: filename, subfolder: 'testimonials')));
        }
      } else {
        int successCount = 0, imageCount = 0;
        for (int idx = 0; idx < selectedIndices.length; idx++) {
          final i = selectedIndices[idx];
          final student = _students[i];
          if (student.slNo.trim().isEmpty) student.slNo = (i + 1).toString().padLeft(4, '0');
          setState(() {
            _progress = idx + 1;
            _statusMessage = 'Generating [${idx + 1}/${selectedIndices.length}]: ${student.name}';
          });
          try {
            final bytes = await TestimonialPdfService.generatePdf(student);
            final base = student.suggestedFilename.replaceAll('.pdf', '').replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
            final roll = student.roll.trim().isNotEmpty ? '_${student.roll.trim()}' : '';
            final filename = '${(idx + 1).toString().padLeft(3, '0')}_$base$roll.pdf';
            await StorageService.savePdf(bytes: bytes, filename: filename, subfolder: 'testimonials');
            if (_alsoExportImages) {
              try {
                final images = await ImageExportService.rasterise(pdfBytes: bytes, baseName: filename, format: _imageFormat);
                for (final image in images) {
                  await StorageService.saveBytes(bytes: image.bytes, filename: image.filename, subfolder: 'testimonials');
                }
                imageCount += images.length;
              } catch (e) {
                debugPrint('Image export failed: $e');
              }
            }
            successCount++;
          } catch (e) {
            debugPrint('Failed: $e');
          }
        }
        final imageNote = _alsoExportImages ? ' (+$imageCount ${_imageFormat.label})' : '';
        setState(() => _statusMessage = 'Completed. $successCount/${selectedIndices.length} saved$imageNote to /sdcard/Documents/rgen/testimonials/');
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bulk Testimonials — Selectable + Merged')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OutlinedButton.icon(onPressed: _isProcessing ? null : _pickFile, icon: const Icon(Icons.upload_file), label: Text(_filePath == null ? 'Select CSV File' : 'File: ${_filePath!.split('/').last}'), style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14))),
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
                        title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                        subtitle: Text('Roll: ${s.roll} | Reg: ${s.registrationNo}\nVill: ${s.vill}, Dist: ${s.dist}', style: const TextStyle(fontSize: 11), maxLines: 2),
                        secondary: CircleAvatar(radius: 14, child: Text('${idx + 1}', style: const TextStyle(fontSize: 11))),
                        isThreeLine: true,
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
