import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/custom_template.dart';
import '../services/custom_pdf_service.dart';
import '../services/storage_service.dart';
import '../services/studio_data_service.dart';
import 'preview_screen.dart';

class CustomTemplateGenerateScreen extends StatefulWidget {
  final CustomTemplate template;

  const CustomTemplateGenerateScreen({super.key, required this.template});

  @override
  State<CustomTemplateGenerateScreen> createState() =>
      _CustomTemplateGenerateScreenState();
}

class _CustomTemplateGenerateScreenState
    extends State<CustomTemplateGenerateScreen> {
  final formKey = GlobalKey<FormState>();
  final controllers = <String, TextEditingController>{};
  final checkboxValues = <String, bool>{};
  bool busy = false;
  int progress = 0;
  int total = 0;
  String status = '';

  List<StudioElement> get fields => widget.template.dataFields;

  @override
  void initState() {
    super.initState();
    for (final field in fields) {
      if (field.type == StudioElementType.checkbox) {
        checkboxValues[field.keyName] = {
          '1',
          'true',
          'yes',
          'x',
        }.contains(field.defaultValue.toLowerCase());
      } else {
        controllers[field.keyName] = TextEditingController(
          text: field.type == StudioElementType.serial
              ? ''
              : field.defaultValue,
        );
      }
    }
  }

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Map<String, String> _values() {
    final map = <String, String>{};
    for (final field in fields) {
      if (field.type == StudioElementType.checkbox) {
        map[field.keyName] = (checkboxValues[field.keyName] ?? false)
            .toString();
      } else {
        map[field.keyName] = controllers[field.keyName]?.text.trim() ?? '';
      }
    }
    return map;
  }

  Future<void> _pickFieldAsset(StudioElement field) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'bmp'],
    );
    final path = result?.files.single.path;
    if (path != null) setState(() => controllers[field.keyName]?.text = path);
  }

  Future<void> _generateSingle() async {
    if (!(formKey.currentState?.validate() ?? false)) return;
    setState(() {
      busy = true;
      status = 'Rendering vector PDF…';
    });
    try {
      final values = _values();
      final bytes = await CustomPdfService.render(widget.template, values);
      if (!mounted) return;
      final name = _outputBase(values, 1);
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PreviewScreen(
            pdfBytes: bytes,
            title: '${widget.template.name} — $name',
            filename: '$name.pdf',
            subfolder: 'custom',
          ),
        ),
      );
    } catch (error) {
      _message('Generation failed: $error');
    } finally {
      if (mounted)
        setState(() {
          busy = false;
          status = '';
        });
    }
  }

  Future<void> _generateBatch() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'xlsx'],
    );
    final path = result?.files.single.path;
    if (path == null) return;
    setState(() {
      busy = true;
      status = 'Reading spreadsheet…';
    });
    try {
      final rawRows = await StudioDataService.readRows(path);
      if (rawRows.isEmpty) throw const FormatException('No data rows found.');
      if (!mounted) return;
      final rows = await _mapColumns(rawRows);
      if (rows == null || !mounted) return;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Generate batch?'),
          content: Text(
            '${rows.length} documents will be generated using “${widget.template.name}”.\n\n'
            'PDFs will be saved individually and combined in a ZIP archive.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Generate'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;

      total = rows.length;
      progress = 0;
      final archive = Archive();
      var saved = 0;
      for (var i = 0; i < rows.length; i++) {
        if (!mounted) return;
        setState(() {
          progress = i + 1;
          status = 'Generating ${i + 1}/${rows.length}…';
        });
        final bytes = await CustomPdfService.render(
          widget.template,
          rows[i],
          batchIndex: i,
        );
        final filename = '${_outputBase(rows[i], i + 1)}.pdf';
        archive.addFile(ArchiveFile(filename, bytes.length, bytes));
        final output = await StorageService.savePdf(
          bytes: bytes,
          filename: filename,
          subfolder: 'custom/${_safe(widget.template.name)}',
        );
        if (output != null) saved++;
      }
      final encoded = ZipEncoder().encode(archive);
      if (encoded == null) throw StateError('Could not create batch ZIP.');
      final zipBytes = Uint8List.fromList(encoded);
      final zipName =
          '${_safe(widget.template.name)}_'
          '${DateTime.now().millisecondsSinceEpoch}_batch.zip';
      final zipPath = await StorageService.saveBytes(
        bytes: zipBytes,
        filename: zipName,
        subfolder: 'custom',
      );
      if (!mounted) return;
      setState(() => status = 'Completed: $saved/${rows.length} PDFs saved.');
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green),
              SizedBox(width: 10),
              Text('Batch complete'),
            ],
          ),
          content: Text(
            '$saved individual PDFs saved.\n\nZIP archive:\n${zipPath ?? "Could not save ZIP"}',
          ),
          actions: [
            if (zipPath != null)
              TextButton.icon(
                onPressed: () => StorageService.shareFile(zipPath, zipName),
                icon: const Icon(Icons.share),
                label: const Text('Share ZIP'),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } catch (error) {
      _message('Batch generation failed: $error');
    } finally {
      if (mounted)
        setState(() {
          busy = false;
          progress = 0;
          total = 0;
        });
    }
  }

  Future<List<Map<String, String>>?> _mapColumns(
    List<Map<String, String>> rows,
  ) async {
    final headers = rows.first.keys.toList()..sort();
    final mapping = <String, String?>{};
    for (final field in fields) {
      final labelKey = _normalise(field.label);
      mapping[field.keyName] = headers.contains(field.keyName)
          ? field.keyName
          : (headers.contains(labelKey) ? labelKey : null);
    }
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Map spreadsheet columns'),
          content: SizedBox(
            width: double.maxFinite,
            height: math.min(520, MediaQuery.sizeOf(context).height * 0.65),
            child: ListView.separated(
              itemCount: fields.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final field = fields[i];
                return DropdownButtonFormField<String?>(
                  value: mapping[field.keyName],
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: '${field.label}  →  ${field.keyName}',
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Use default / leave blank'),
                    ),
                    ...headers.map(
                      (h) =>
                          DropdownMenuItem<String?>(value: h, child: Text(h)),
                    ),
                  ],
                  onChanged: (v) =>
                      setDialogState(() => mapping[field.keyName] = v),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Use mapping'),
            ),
          ],
        ),
      ),
    );
    if (accepted != true) return null;
    return rows.map((raw) {
      final mapped = <String, String>{};
      for (final field in fields) {
        final header = mapping[field.keyName];
        mapped[field.keyName] = header == null ? '' : raw[header] ?? '';
      }
      return mapped;
    }).toList();
  }

  String _normalise(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9_]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');

  String _outputBase(Map<String, String> values, int index) {
    String candidate = '';
    for (final key in [
      'filename',
      'student_name',
      'name',
      'full_name',
      'roll',
    ]) {
      if ((values[key] ?? '').trim().isNotEmpty) {
        candidate = values[key]!.trim();
        break;
      }
    }
    candidate = _safe(candidate);
    if (candidate.isEmpty) candidate = _safe(widget.template.name);
    return '${index.toString().padLeft(3, '0')}_$candidate';
  }

  String _safe(String value) => value
      .replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '')
      .trim()
      .replaceAll(RegExp(r'\s+'), '_');

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 6)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Generate — ${widget.template.name}'),
        actions: [
          IconButton(
            tooltip: 'CSV / XLSX batch',
            onPressed: busy ? null : _generateBatch,
            icon: const Icon(Icons.table_view_outlined),
          ),
        ],
      ),
      body: Form(
        key: formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(
                      Icons.auto_awesome,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        '${widget.template.pages.length} page(s) • ${fields.length} data field(s)\n'
                        'Vector PDF • Offline • English + বাংলা',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (busy) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: total > 0 ? progress / total : null,
              ),
              const SizedBox(height: 6),
              Text(status, textAlign: TextAlign.center),
            ],
            const SizedBox(height: 12),
            if (fields.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Text(
                    'This template has no data fields. It can still be exported using its fixed elements.',
                  ),
                ),
              ),
            for (final field in fields) ...[
              _fieldWidget(field),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: busy ? null : _generateSingle,
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Padding(
                padding: EdgeInsets.symmetric(vertical: 13),
                child: Text('Generate and preview PDF'),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: busy ? null : _generateBatch,
              icon: const Icon(Icons.table_view_outlined),
              label: const Padding(
                padding: EdgeInsets.symmetric(vertical: 13),
                child: Text('Generate batch from CSV / XLSX'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fieldWidget(StudioElement field) {
    if (field.type == StudioElementType.checkbox) {
      return Card(
        child: SwitchListTile(
          title: Text(field.label),
          subtitle: Text(field.keyName),
          value: checkboxValues[field.keyName] ?? false,
          onChanged: busy
              ? null
              : (v) => setState(() => checkboxValues[field.keyName] = v),
        ),
      );
    }
    final controller = controllers[field.keyName]!;
    final imageLike = field.type.isImageLike;
    return TextFormField(
      controller: controller,
      enabled: !busy,
      maxLines: field.type == StudioElementType.multilineText ? 4 : 1,
      keyboardType: field.type == StudioElementType.serial
          ? TextInputType.number
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: field.label,
        helperText: imageLike
            ? field.keyName
            : '${field.keyName}${field.type == StudioElementType.serial ? " • blank = automatic" : ""}',
        border: const OutlineInputBorder(),
        prefixIcon: Icon(_fieldIcon(field.type)),
        suffixIcon: imageLike
            ? IconButton(
                tooltip: 'Choose image',
                onPressed: () => _pickFieldAsset(field),
                icon: const Icon(Icons.folder_open),
              )
            : null,
      ),
      validator: field.required
          ? (value) => (value ?? '').trim().isEmpty
                ? '${field.label} is required'
                : null
          : null,
    );
  }
}

IconData _fieldIcon(StudioElementType type) => switch (type) {
  StudioElementType.text => Icons.text_fields,
  StudioElementType.multilineText => Icons.notes,
  StudioElementType.date => Icons.calendar_today,
  StudioElementType.serial => Icons.numbers,
  StudioElementType.image => Icons.image,
  StudioElementType.photo => Icons.person,
  StudioElementType.signature => Icons.draw,
  StudioElementType.checkbox => Icons.check_box,
  StudioElementType.qrCode => Icons.qr_code,
  StudioElementType.barcode => Icons.view_week,
  _ => Icons.edit,
};
