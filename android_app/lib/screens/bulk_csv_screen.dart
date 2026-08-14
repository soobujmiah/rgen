import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:csv/csv.dart';
import '../models/certificate_model.dart';
import '../services/certificate_pdf.dart';
import '../services/storage_service.dart';
import '../services/image_export_service.dart';

class BulkCsvScreen extends StatefulWidget {
  const BulkCsvScreen({super.key});

  @override
  State<BulkCsvScreen> createState() => _BulkCsvScreenState();
}

class _BulkCsvScreenState extends State<BulkCsvScreen> {
  String? _filePath;
  List<CertificateModel> _students = [];
  bool _isProcessing = false;

  /// Optional PNG/JPG alongside each generated PDF.
  bool _alsoExportImages = false;
  ImageFormat _imageFormat = ImageFormat.png;
  int _progress = 0;
  int _total = 0;
  String _statusMessage = '';

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
    );

    if (result != null && result.files.single.path != null) {
      final path = result.files.single.path!;
      final file = File(path);
      final content = await file.readAsString(encoding: utf8);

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
        _total = parsed.length;
      });
    }
  }

  Future<void> _generateAll() async {
    if (_students.isEmpty) return;

    setState(() {
      _isProcessing = true;
      _progress = 0;
      _statusMessage = 'Starting batch generation...';
    });

    int successCount = 0;
    int imageCount = 0;

    for (int i = 0; i < _students.length; i++) {
      final student = _students[i];
      setState(() {
        _progress = i + 1;
        _statusMessage = 'Generating [${i + 1}/${_students.length}]: ${student.studentName}';
      });

      try {
        final bytes = await CertificatePdfService.generatePdf(student);
        final cleanName = student.studentName.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
        final roll = student.rollNo.isNotEmpty ? '_${student.rollNo}' : '';
        final filename = '${(i + 1).toString().padLeft(3, '0')}_${cleanName}${roll}_Certificate.pdf';

        await StorageService.savePdf(
          bytes: bytes,
          filename: filename,
          subfolder: 'certificates',
        );

        if (_alsoExportImages) {
          // A raster failure must not fail the row: the PDF, which is
          // the document of record, is already safely written.
          try {
            final images = await ImageExportService.rasterise(
              pdfBytes: bytes,
              baseName: filename,
              format: _imageFormat,
            );
            for (final image in images) {
              await StorageService.saveBytes(
                bytes: image.bytes,
                filename: image.filename,
                subfolder: 'certificates',
              );
            }
            imageCount += images.length;
          } catch (e) {
            debugPrint('Image export failed for ${student.studentName}: $e');
          }
        }

        successCount++;
      } catch (e) {
        debugPrint('Error generating for ${student.studentName}: $e');
      }
    }

    setState(() {
      _isProcessing = false;
      final imageNote =
          _alsoExportImages ? ' (+$imageCount ${_imageFormat.label})' : '';
      _statusMessage = 'Completed! $successCount/$_total certificates '
          'saved$imageNote to /sdcard/Documents/rgen/certificates/';
    });

    if (mounted) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Batch Generation Complete'),
          content: Text('Successfully generated $successCount certificates.\n\nSaved to your phone storage:\n/sdcard/Documents/rgen/certificates/'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    }
  }

  /// Opt-in PNG/JPG output alongside every generated PDF.
  Widget _buildImageExportToggle() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: _alsoExportImages,
          onChanged: _isProcessing
              ? null
              : (v) => setState(() => _alsoExportImages = v),
          title: const Text('Also export images',
              style: TextStyle(fontWeight: FontWeight.w600)),
          subtitle: const Text(
            'Saves a picture of each document next to its PDF',
            style: TextStyle(fontSize: 12),
          ),
        ),
        if (_alsoExportImages)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: SegmentedButton<ImageFormat>(
              segments: const [
                ButtonSegment(value: ImageFormat.png, label: Text('PNG')),
                ButtonSegment(value: ImageFormat.jpg, label: Text('JPG')),
              ],
              selected: {_imageFormat},
              onSelectionChanged: _isProcessing
                  ? null
                  : (sel) => setState(() => _imageFormat = sel.first),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bulk CSV Generator'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OutlinedButton.icon(
              onPressed: _isProcessing ? null : _pickFile,
              icon: const Icon(Icons.upload_file),
              label: Text(_filePath == null ? 'Select CSV File from Phone' : 'File: ${_filePath!.split('/').last}'),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
            ),
            const SizedBox(height: 16),
            if (_students.isNotEmpty) ...[
              Text(
                'Found ${_students.length} student records in CSV:',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.builder(
                  itemCount: _students.length,
                  itemBuilder: (ctx, idx) {
                    final s = _students[idx];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        leading: CircleAvatar(child: Text('${idx + 1}')),
                        title: Text(s.studentName, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('Roll: ${s.rollNo} | Reg: ${s.regNo}\n${s.instituteName}', maxLines: 2),
                        isThreeLine: true,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 4),
              _buildImageExportToggle(),
              const SizedBox(height: 12),
              if (_isProcessing) ...[
                LinearProgressIndicator(value: _total > 0 ? _progress / _total : null),
                const SizedBox(height: 8),
                Text(_statusMessage, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 8),
              ],
              FilledButton.icon(
                onPressed: _isProcessing ? null : _generateAll,
                icon: const Icon(Icons.bolt),
                label: Text('Generate All ${_students.length} Certificates Now'),
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
              ),
            ] else ...[
              const Expanded(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.table_chart_outlined, size: 64, color: Colors.grey),
                      SizedBox(height: 12),
                      Text('No CSV file loaded.', style: TextStyle(color: Colors.grey)),
                      SizedBox(height: 4),
                      Text('Select bulk_students_example.csv or your custom CSV', style: TextStyle(fontSize: 12, color: Colors.grey)),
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
