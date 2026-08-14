import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import '../services/storage_service.dart';
import '../services/image_export_service.dart';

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
  bool _isExporting = false;
  String? _lastImagePath;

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

  /// Ask which format and resolution, then rasterise and save.
  Future<void> _exportImage() async {
    final choice = await showModalBottomSheet<_ExportChoice>(
      context: context,
      builder: (context) => const _ExportOptionsSheet(),
    );
    if (choice == null || !mounted) return;

    setState(() => _isExporting = true);

    try {
      final images = await ImageExportService.rasterise(
        pdfBytes: widget.pdfBytes,
        baseName: widget.filename,
        format: choice.format,
        dpi: choice.dpi,
      );

      String? firstPath;
      for (final image in images) {
        final path = await StorageService.saveBytes(
          bytes: image.bytes,
          filename: image.filename,
          subfolder: widget.subfolder,
        );
        firstPath ??= path;
      }

      if (!mounted) return;
      setState(() {
        _isExporting = false;
        _lastImagePath = firstPath;
      });

      final count = images.length;
      _showSnack(
        firstPath == null
            ? 'Could not save the image.'
            : 'Saved $count ${choice.format.label} '
                '${count == 1 ? "image" : "images"} to $firstPath',
        action: firstPath == null
            ? null
            : SnackBarAction(
                label: 'Open',
                onPressed: () => StorageService.openFile(firstPath!),
              ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isExporting = false);
      // The PDF is already safely on disk, so an image failure is
      // never fatal - report it and leave the document untouched.
      _showSnack('Image export failed: $e');
    }
  }

  void _showSnack(String message, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 5),
        action: action,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.image_outlined),
            tooltip: 'Export as PNG / JPG',
            onPressed: _isExporting ? null : _exportImage,
          ),
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: 'Share PDF',
            onPressed: () async {
              if (_savedPath != null) {
                await StorageService.shareFile(_savedPath!, widget.title);
              } else {
                await Printing.sharePdf(
                    bytes: widget.pdfBytes, filename: widget.filename);
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (_isSaving) const LinearProgressIndicator(minHeight: 2),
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
                      style: const TextStyle(
                          fontSize: 12,
                          color: Colors.green,
                          fontWeight: FontWeight.w600),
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
          if (_lastImagePath != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: Colors.blue.shade50,
              child: Row(
                children: [
                  const Icon(Icons.image, color: Colors.blue, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Image: $_lastImagePath',
                      style: const TextStyle(
                          fontSize: 12,
                          color: Colors.blue,
                          fontWeight: FontWeight.w600),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: () => StorageService.openFile(_lastImagePath!),
                    child: const Text('Open'),
                  ),
                ],
              ),
            ),
          if (_isExporting)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2)),
                  SizedBox(width: 12),
                  Text('Rendering image...'),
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

class _ExportChoice {
  final ImageFormat format;
  final double dpi;

  const _ExportChoice(this.format, this.dpi);
}

/// Format + resolution picker shown before rasterising.
class _ExportOptionsSheet extends StatefulWidget {
  const _ExportOptionsSheet();

  @override
  State<_ExportOptionsSheet> createState() => _ExportOptionsSheetState();
}

class _ExportOptionsSheetState extends State<_ExportOptionsSheet> {
  ImageFormat _format = ImageFormat.png;
  double _dpi = ImageExportService.defaultDpi;

  static const Map<String, double> _presets = {
    'Screen (150 DPI)': 150,
    'Standard (200 DPI)': 200,
    'Print (300 DPI)': 300,
  };

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Export as image',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            const Text('Format', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            SegmentedButton<ImageFormat>(
              segments: const [
                ButtonSegment(
                    value: ImageFormat.png,
                    label: Text('PNG'),
                    icon: Icon(Icons.hd_outlined)),
                ButtonSegment(
                    value: ImageFormat.jpg,
                    label: Text('JPG'),
                    icon: Icon(Icons.compress)),
              ],
              selected: {_format},
              onSelectionChanged: (s) => setState(() => _format = s.first),
            ),
            const SizedBox(height: 6),
            Text(
              _format == ImageFormat.png
                  ? 'Lossless, sharpest text. Larger file.'
                  : 'Smaller file, ideal for sharing.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 16),
            const Text('Resolution',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: _presets.entries.map((entry) {
                return ChoiceChip(
                  label: Text(entry.key),
                  selected: _dpi == entry.value,
                  onSelected: (_) => setState(() => _dpi = entry.value),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.download),
                label: Text('Export ${_format.label}'),
                onPressed: () =>
                    Navigator.pop(context, _ExportChoice(_format, _dpi)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
