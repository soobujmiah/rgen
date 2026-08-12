import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import '../services/storage_service.dart';

class PreviewScreen extends StatefulWidget {
  final Uint8List pdfBytes;
  final String title;
  final String filename;
  final String subfolder;

  const PreviewScreen({
    super.key,
    required this.pdfBytes,
    required this.title,
    required this.filename,
    required this.subfolder,
  });

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  String? _savedPath;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _autoSave();
  }

  Future<void> _autoSave() async {
    setState(() => _isSaving = true);
    final path = await StorageService.savePdf(
      bytes: widget.pdfBytes,
      filename: widget.filename,
      subfolder: widget.subfolder,
    );
    if (mounted) {
      setState(() {
        _savedPath = path;
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: 'Share PDF',
            onPressed: () async {
              if (_savedPath != null) {
                await StorageService.shareFile(_savedPath!, widget.title);
              } else {
                await Printing.sharePdf(bytes: widget.pdfBytes, filename: widget.filename);
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (_savedPath != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: Colors.green.shade50,
              child: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.green, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Saved to: $_savedPath',
                      style: const TextStyle(fontSize: 12, color: Colors.green, fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: () => StorageService.openFile(_savedPath!),
                    child: const Text('Open'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: PdfPreview(
              build: (format) => widget.pdfBytes,
              canChangeOrientation: false,
              canChangePageFormat: false,
              allowPrinting: true,
              allowSharing: true,
              pdfFileName: widget.filename,
            ),
          ),
        ],
      ),
    );
  }
}
