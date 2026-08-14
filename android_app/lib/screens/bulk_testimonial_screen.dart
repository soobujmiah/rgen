import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:csv/csv.dart';
import '../models/testimonial_model.dart';
import '../services/testimonial_pdf.dart';
import '../services/storage_service.dart';

/// ===================================================================
/// RGEN - Bulk Testimonial generator (CSV batch)
/// ===================================================================
/// Reads a spreadsheet exported from Excel / Google Sheets and renders
/// one Testimonial PDF per row straight into phone storage.
///
/// Expected header row (order is irrelevant, extra columns ignored):
///
///   name, sd_of, vill, po, ps, dist, held_on, issue_date,
///   registration_no, roll, session, ref_no, course_duration
///
/// The same file works unchanged with `batch_testimonial.py` on Termux.
/// ===================================================================
class BulkTestimonialScreen extends StatefulWidget {
  const BulkTestimonialScreen({super.key});

  @override
  State<BulkTestimonialScreen> createState() => _BulkTestimonialScreenState();
}

class _BulkTestimonialScreenState extends State<BulkTestimonialScreen> {
  String? _filePath;
  List<TestimonialModel> _students = [];
  bool _isProcessing = false;
  int _progress = 0;
  int _total = 0;
  String _statusMessage = '';

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
    );

    if (result == null || result.files.single.path == null) return;

    final path = result.files.single.path!;
    final content = await File(path).readAsString(encoding: utf8);
    final rows = const CsvToListConverter(shouldParseNumbers: false)
        .convert(content, eol: '\n');

    if (rows.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That CSV file appears to be empty.')),
      );
      return;
    }

    // Normalise headers: trim, lower-case, strip a UTF-8 BOM if present.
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
      if (name.isEmpty) continue; // skip blank filler rows
      parsed.add(TestimonialModel.fromMap(map));
    }

    setState(() {
      _filePath = path;
      _students = parsed;
      _total = parsed.length;
      _progress = 0;
      _statusMessage = '';
    });
  }

  Future<void> _generateAll() async {
    if (_students.isEmpty) return;

    setState(() {
      _isProcessing = true;
      _progress = 0;
      _statusMessage = 'Starting batch generation...';
    });

    int successCount = 0;
    int failCount = 0;

    for (int i = 0; i < _students.length; i++) {
      final student = _students[i];
      setState(() {
        _progress = i + 1;
        _statusMessage =
            'Generating [${i + 1}/${_students.length}]: ${student.name}';
      });

      try {
        final bytes = await TestimonialPdfService.generatePdf(student);
        final base = student.suggestedFilename
            .replaceAll('.pdf', '')
            .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
        final roll = student.roll.trim().isNotEmpty ? '_${student.roll.trim()}' : '';
        final filename =
            '${(i + 1).toString().padLeft(3, '0')}_$base$roll.pdf';

        await StorageService.savePdf(
          bytes: bytes,
          filename: filename,
          subfolder: 'testimonials',
        );
        successCount++;
      } catch (e) {
        failCount++;
        debugPrint('Testimonial failed for ${student.name}: $e');
      }
    }

    setState(() {
      _isProcessing = false;
      _statusMessage =
          'Completed. $successCount/$_total saved to /sdcard/Documents/rgen/testimonials/';
    });

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Batch Generation Complete'),
        content: Text(
          'Successfully generated $successCount testimonial(s).'
          '${failCount > 0 ? '\n$failCount row(s) failed.' : ''}'
          '\n\nSaved to your phone storage:\n/sdcard/Documents/rgen/testimonials/',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Bulk Testimonials (CSV)')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OutlinedButton.icon(
              onPressed: _isProcessing ? null : _pickFile,
              icon: const Icon(Icons.upload_file),
              label: Text(
                _filePath == null
                    ? 'Select CSV File from Phone'
                    : 'File: ${_filePath!.split('/').last}',
              ),
              style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16)),
            ),
            const SizedBox(height: 16),
            if (_students.isNotEmpty) ...[
              Text(
                'Found ${_students.length} student record(s) in CSV:',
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
                        title: Text(s.name,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          'Roll: ${s.roll} | Reg: ${s.registrationNo}\n'
                          'Vill: ${s.vill}, P.S: ${s.ps}, Dist: ${s.dist}',
                          maxLines: 2,
                        ),
                        isThreeLine: true,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              if (_isProcessing) ...[
                LinearProgressIndicator(
                    value: _total > 0 ? _progress / _total : null),
                const SizedBox(height: 8),
                Text(_statusMessage,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12)),
                const SizedBox(height: 8),
              ],
              FilledButton.icon(
                onPressed: _isProcessing ? null : _generateAll,
                icon: const Icon(Icons.bolt),
                label: Text('Generate All ${_students.length} Testimonials Now'),
                style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16)),
              ),
            ] else ...[
              const Expanded(
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.table_chart_outlined,
                          size: 64, color: Colors.grey),
                      SizedBox(height: 12),
                      Text('No CSV file loaded.',
                          style: TextStyle(color: Colors.grey)),
                      SizedBox(height: 8),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 24),
                        child: Text(
                          'Required columns:\nname, sd_of, vill, po, ps, dist, held_on,\n'
                          'issue_date, registration_no, roll, session,\nref_no, course_duration',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      ),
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
