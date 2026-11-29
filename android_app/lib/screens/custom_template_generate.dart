import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

import '../models/custom_template.dart';
import '../services/custom_pdf_service.dart';
import '../services/image_export_service.dart';
import '../services/spreadsheet_template_service.dart';
import '../services/storage_service.dart';
import '../services/studio_data_service.dart';
import '../widgets/csv_template_sheet.dart';
import '../widgets/signature_pad_dialog.dart';
import 'custom_template_editor.dart';
import 'preview_screen.dart';

class _BatchRecord {
  Map<String, String> values;
  bool selected;

  _BatchRecord({required this.values, this.selected = true});

  _BatchRecord copy() => _BatchRecord(
    values: Map<String, String>.from(values),
    selected: selected,
  );
}

class CustomTemplateGenerateScreen extends StatefulWidget {
  final CustomTemplate template;
  final int initialTabIndex;

  const CustomTemplateGenerateScreen({
    super.key,
    required this.template,
    this.initialTabIndex = 0,
  });

  @override
  State<CustomTemplateGenerateScreen> createState() =>
      _CustomTemplateGenerateScreenState();
}

class _CustomTemplateGenerateScreenState
    extends State<CustomTemplateGenerateScreen>
    with SingleTickerProviderStateMixin {
  late CustomTemplate template;
  late TabController _tabController;
  late final List<StudioElement> fields;

  // Single document controllers & values
  final Map<String, TextEditingController> controllers = {};
  final Map<String, String> values = {};

  // Multi / Batch records
  final List<_BatchRecord> _records = [];
  String? _batchSourceLabel;
  String _batchOutputMode = 'merged'; // merged | zip | individual
  bool _alsoExportImages = false;
  ImageFormat _imageFormat = ImageFormat.png;

  bool busy = false;
  int _progress = 0;
  int _progressTotal = 0;
  String _statusText = '';

  @override
  void initState() {
    super.initState();
    template = widget.template.copy();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    );
    fields = template.dataFields;
    for (final f in fields) {
      final initial = f.type == StudioElementType.serial
          ? f.serialStart.toString().padLeft(f.serialDigits, '0')
          : f.defaultValue;
      values[f.keyName] = initial;
      if (!f.type.isImageLike && f.type != StudioElementType.checkbox) {
        controllers[f.keyName] = TextEditingController(text: initial);
      }
    }
    // Seed 1 initial batch record using current defaults so Multi mode is immediately usable
    _records.add(_BatchRecord(values: _currentSingleRecord(batchIndex: 0)));
  }

  @override
  void dispose() {
    _tabController.dispose();
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> _currentSingleRecord({int batchIndex = 0}) {
    final map = <String, String>{};
    for (final f in fields) {
      if (f.type.isImageLike || f.type == StudioElementType.checkbox) {
        map[f.keyName] = values[f.keyName] ?? f.defaultValue;
      } else {
        final raw = controllers[f.keyName]?.text ?? '';
        if (raw.isEmpty && f.type == StudioElementType.serial) {
          map[f.keyName] = (f.serialStart + batchIndex * f.serialIncrement)
              .toString()
              .padLeft(f.serialDigits, '0');
        } else {
          map[f.keyName] = raw;
        }
      }
    }
    return map;
  }

  Future<void> _pickImageForField(
    StudioElement f, {
    required ValueChanged<String> onSelected,
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
    );
    final path = result?.files.single.path;
    if (path != null) onSelected(path);
  }

  Future<void> _drawSignatureForField(
    StudioElement f, {
    required ValueChanged<String> onSavedPath,
  }) async {
    final pngBytes = await showSignaturePadDialog(
      context,
      title: 'Draw ${f.label.isEmpty ? "Signature" : f.label}',
    );
    if (pngBytes == null) return;
    final tempDir = await getTemporaryDirectory();
    final outFile = File(
      '${tempDir.path}/gen_sig_${DateTime.now().microsecondsSinceEpoch}.png',
    );
    await outFile.writeAsBytes(pngBytes, flush: true);
    onSavedPath(outFile.path);
  }

  Future<void> _generateSinglePdf() async {
    final data = _currentSingleRecord();
    for (final f in fields) {
      if (f.required &&
          (data[f.keyName] ?? '').trim().isEmpty &&
          !(f.type.isImageLike && f.assetPath.isNotEmpty)) {
        _msg('Please fill required field: ${f.label}');
        return;
      }
    }
    setState(() => busy = true);
    try {
      final bytes = await CustomPdfService.render(template, data);
      if (!mounted) return;
      final nameStem = _suggestName(data);
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PreviewScreen(
            pdfBytes: bytes,
            title: template.name,
            filename: '$nameStem.pdf',
            subfolder: 'custom',
          ),
        ),
      );
    } catch (e) {
      _msg('PDF generation failed: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _exportSingleImage(ImageFormat format) async {
    final data = _currentSingleRecord();
    setState(() => busy = true);
    try {
      final pdfBytes = await CustomPdfService.render(template, data);
      final nameStem = _suggestName(data);
      final images = await ImageExportService.rasterise(
        pdfBytes: pdfBytes,
        baseName: nameStem,
        format: format,
      );
      if (images.isEmpty) {
        _msg('No image page produced.');
        return;
      }
      String? lastSaved;
      for (final imgOut in images) {
        lastSaved = await StorageService.saveBytes(
          bytes: imgOut.bytes,
          filename: imgOut.filename,
          subfolder: 'custom',
        );
      }
      if (!mounted) return;
      if (lastSaved != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Saved ${images.length} ${format.label} file(s) to $lastSaved',
            ),
            action: SnackBarAction(
              label: 'Share',
              onPressed: () =>
                  StorageService.shareFile(lastSaved!, template.name),
            ),
          ),
        );
      }
    } catch (e) {
      _msg('Image export failed: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  // ===================== MULTI / BATCH ACTIONS =====================

  void _addEmptyRecord() {
    final idx = _records.length;
    setState(() {
      _records.add(_BatchRecord(values: _currentSingleRecord(batchIndex: idx)));
    });
  }

  Future<void> _quickGenerateSequentialRows() async {
    final countCtrl = TextEditingController(text: '10');
    final count = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quick Generate Sequential Rows'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Adds multiple rows pre-filled with your template defaults & auto-incrementing Serial Numbers.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: countCtrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Number of records to add',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final n = int.tryParse(countCtrl.text.trim()) ?? 0;
              Navigator.pop(ctx, n.clamp(1, 500));
            },
            child: const Text('Add Rows'),
          ),
        ],
      ),
    );
    countCtrl.dispose();
    if (count == null || count <= 0) return;
    setState(() {
      final base = _records.length;
      for (var i = 0; i < count; i++) {
        _records.add(
          _BatchRecord(values: _currentSingleRecord(batchIndex: base + i)),
        );
      }
    });
    _msg('Added $count sequential records.');
  }

  Future<void> _editBatchRecord(int index) async {
    final rec = _records[index];
    final rowCtrls = <String, TextEditingController>{};
    final rowMap = Map<String, String>.from(rec.values);
    for (final f in fields) {
      if (!f.type.isImageLike && f.type != StudioElementType.checkbox) {
        rowCtrls[f.keyName] = TextEditingController(
          text: rowMap[f.keyName] ?? '',
        );
      }
    }

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: Text(
                    'Edit Record #${index + 1}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  trailing: FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Save Row'),
                  ),
                ),
                const Divider(height: 1),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(ctx).height * 0.65,
                  ),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    shrinkWrap: true,
                    children: [
                      for (final f in fields)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _buildSheetField(
                            f,
                            rowMap: rowMap,
                            ctrl: rowCtrls[f.keyName],
                            refresh: () => setSheet(() {}),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (saved == true) {
      for (final entry in rowCtrls.entries) {
        rowMap[entry.key] = entry.value.text;
      }
      setState(() => _records[index].values = rowMap);
    }
    for (final c in rowCtrls.values) {
      c.dispose();
    }
  }

  Widget _buildSheetField(
    StudioElement f, {
    required Map<String, String> rowMap,
    TextEditingController? ctrl,
    required VoidCallback refresh,
  }) {
    if (f.type == StudioElementType.checkbox) {
      final checked = {
        '1',
        'true',
        'yes',
        'x',
      }.contains((rowMap[f.keyName] ?? '').toLowerCase());
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(f.label.isEmpty ? f.keyName : f.label),
        value: checked,
        onChanged: (v) {
          rowMap[f.keyName] = v.toString();
          refresh();
        },
      );
    }
    if (f.type.isImageLike) {
      final p = rowMap[f.keyName] ?? '';
      return Row(
        children: [
          Expanded(
            child: Text(
              '${f.label}: ${p.isEmpty ? "Default" : p.split('/').last}',
              style: const TextStyle(fontSize: 12),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton.icon(
            onPressed: () => _pickImageForField(
              f,
              onSelected: (picked) {
                rowMap[f.keyName] = picked;
                refresh();
              },
            ),
            icon: const Icon(Icons.image, size: 16),
            label: const Text('Pick'),
          ),
          if (f.type == StudioElementType.signature)
            TextButton.icon(
              onPressed: () => _drawSignatureForField(
                f,
                onSavedPath: (picked) {
                  rowMap[f.keyName] = picked;
                  refresh();
                },
              ),
              icon: const Icon(Icons.draw, size: 16),
              label: const Text('Draw'),
            ),
        ],
      );
    }
    return TextField(
      controller: ctrl,
      maxLines: f.type == StudioElementType.multilineText ? 3 : 1,
      decoration: InputDecoration(
        labelText: f.label.isEmpty ? f.keyName : f.label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    );
  }

  Future<void> _importSpreadsheet() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'xlsx'],
      withData: true,
    );
    if (result == null) return;
    final picked = result.files.single;
    List<Map<String, String>> rawRows;
    if (picked.path != null) {
      rawRows = await StudioDataService.readRows(picked.path!);
    } else if (picked.bytes != null) {
      rawRows = await StudioDataService.readRowsFromBytes(
        picked.bytes!,
        extension: picked.extension,
      );
    } else {
      _msg('Could not read the selected spreadsheet file.');
      return;
    }
    if (rawRows.isEmpty) {
      _msg('The selected spreadsheet is empty.');
      return;
    }
    final headerSet = <String>{};
    for (final row in rawRows) {
      headerSet.addAll(row.keys);
    }
    final headers = headerSet.toList();
    if (!mounted) return;
    final mapping = await _mapColumns(headers);
    if (mapping == null) return;

    final imported = <_BatchRecord>[];
    for (var i = 0; i < rawRows.length; i++) {
      final raw = rawRows[i];
      final row = _currentSingleRecord(batchIndex: i);
      for (final f in fields) {
        final mappedCol = mapping[f.keyName];
        if (mappedCol != null && mappedCol.isNotEmpty) {
          final v = raw[mappedCol];
          if (v != null && v.trim().isNotEmpty) {
            row[f.keyName] = v.trim();
          }
        }
      }
      imported.add(_BatchRecord(values: row));
    }
    setState(() {
      _records
        ..clear()
        ..addAll(imported);
      _batchSourceLabel = '${picked.name} (${imported.length} rows)';
    });
    _msg('Loaded ${imported.length} records from ${picked.name}.');
  }

  Future<Map<String, String>?> _mapColumns(List<String> headers) {
    final map = <String, String>{};
    for (final f in fields) {
      map[f.keyName] = _guessColumn(f, headers);
    }
    return showDialog<Map<String, String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('Match Spreadsheet Columns'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final f in fields)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: DropdownButtonFormField<String>(
                      initialValue: map[f.keyName],
                      decoration: InputDecoration(
                        labelText: '${f.label} (${f.keyName})',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('Keep template default'),
                        ),
                        for (final h in headers)
                          DropdownMenuItem(value: h, child: Text(h)),
                      ],
                      onChanged: (v) => setDialog(() => map[f.keyName] = v ?? ''),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, map),
              child: const Text('Load Rows'),
            ),
          ],
        ),
      ),
    );
  }

  String _guessColumn(StudioElement field, List<String> headers) {
    final targetKey = field.keyName.toLowerCase().replaceAll('_', '');
    final targetLabel = field.label.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    for (final h in headers) {
      final norm = h.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
      if (norm == targetKey || (targetLabel.isNotEmpty && norm == targetLabel)) {
        return h;
      }
    }
    return '';
  }

  Future<void> _exportCurrentRowsCsv() async {
    if (_records.isEmpty) {
      _msg('No records to export.');
      return;
    }
    final baseSpec = SpreadsheetTemplateService.customTemplateSpec(template);
    final keys = fields.map((f) => f.keyName).toList();
    final rows = _records
        .map((r) => keys.map((k) => r.values[k] ?? '').toList())
        .toList();
    final customSpec = CsvTemplateSpec(
      title: '${template.name} Records',
      description: 'Exported batch data rows for ${template.name}.',
      baseFilename: '${baseSpec.baseFilename}_records',
      subfolder: 'templates',
      headers: keys,
      sampleRows: rows,
      columnHints: baseSpec.columnHints,
    );
    await showCsvTemplateExportSheet(context, customSpec);
  }

  Future<void> _runBatchGeneration() async {
    final selectedRows = <int>[];
    for (var i = 0; i < _records.length; i++) {
      if (_records[i].selected) selectedRows.add(i);
    }
    if (selectedRows.isEmpty) {
      _msg('Select at least one record.');
      return;
    }

    setState(() {
      busy = true;
      _progress = 0;
      _progressTotal = selectedRows.length;
      _statusText = 'Generating ${selectedRows.length} document(s)…';
    });

    try {
      final stem = _safe(template.name);
      if (_batchOutputMode == 'merged') {
        final payload = selectedRows
            .map((i) => _records[i].values)
            .toList(growable: false);
        final pdfBytes = await CustomPdfService.renderBatchMerged(
          template,
          payload,
        );
        if (_alsoExportImages) {
          final imgs = await ImageExportService.rasterise(
            pdfBytes: pdfBytes,
            baseName: '${stem}_merged',
            format: _imageFormat,
          );
          for (final im in imgs) {
            await StorageService.saveBytes(
              bytes: im.bytes,
              filename: im.filename,
              subfolder: 'custom/${stem}_images',
            );
          }
        }
        if (!mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PreviewScreen(
              pdfBytes: pdfBytes,
              title: '${template.name} (${selectedRows.length} records)',
              filename: '${stem}_batch_${selectedRows.length}.pdf',
              subfolder: 'custom',
            ),
          ),
        );
      } else {
        final archive = Archive();
        final subfolder = 'custom/${stem}_batch';
        String? firstSaved;
        var savedImages = 0;

        for (var idx = 0; idx < selectedRows.length; idx++) {
          final rowIdx = selectedRows[idx];
          final data = _records[rowIdx].values;
          final pdfBytes = await CustomPdfService.render(
            template,
            data,
            batchIndex: rowIdx,
          );
          final name = '${(idx + 1).toString().padLeft(3, '0')}_${_suggestName(data)}';
          if (_batchOutputMode == 'zip') {
            archive.addFile(ArchiveFile('$name.pdf', pdfBytes.length, pdfBytes));
          } else {
            final saved = await StorageService.savePdf(
              bytes: pdfBytes,
              filename: '$name.pdf',
              subfolder: subfolder,
            );
            firstSaved ??= saved;
          }
          if (_alsoExportImages) {
            final imgs = await ImageExportService.rasterise(
              pdfBytes: pdfBytes,
              baseName: name,
              format: _imageFormat,
            );
            for (final im in imgs) {
              if (_batchOutputMode == 'zip') {
                archive.addFile(
                  ArchiveFile('images/${im.filename}', im.bytes.length, im.bytes),
                );
              } else {
                await StorageService.saveBytes(
                  bytes: im.bytes,
                  filename: im.filename,
                  subfolder: '$subfolder/images',
                );
              }
              savedImages++;
            }
          }
          if (mounted) {
            setState(() {
              _progress = idx + 1;
              _statusText = 'Rendered ${idx + 1} / ${selectedRows.length}…';
            });
          }
        }

        if (_batchOutputMode == 'zip') {
          final zipBytes = ZipEncoder().encode(archive);
          if (zipBytes != null) {
            final zipPath = await StorageService.saveBytes(
              bytes: Uint8List.fromList(zipBytes),
              filename: '${stem}_batch_${selectedRows.length}.zip',
              subfolder: 'custom',
            );
            if (zipPath != null && mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Saved ZIP (${selectedRows.length} PDFs${savedImages > 0 ? " + $savedImages images" : ""}) to $zipPath',
                  ),
                  action: SnackBarAction(
                    label: 'Share ZIP',
                    onPressed: () =>
                        StorageService.shareFile(zipPath, template.name),
                  ),
                ),
              );
            }
          }
        } else if (firstSaved != null && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Saved ${selectedRows.length} PDF(s)${savedImages > 0 ? " + $savedImages ${_imageFormat.label}(s)" : ""} in Documents/rgen/$subfolder',
              ),
              action: SnackBarAction(
                label: 'Open 1st',
                onPressed: () => StorageService.openFile(firstSaved!),
              ),
            ),
          );
        }
      }
    } catch (e) {
      _msg('Batch generation failed: $e');
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          _statusText = '';
        });
      }
    }
  }

  String _suggestName(Map<String, String> data) {
    final base = _safe(template.name);
    for (final f in fields) {
      final v = _safe(data[f.keyName] ?? '');
      if (v.isNotEmpty && f.type.isTextLike) {
        return '${base}_$v';
      }
    }
    return base;
  }

  String _safe(String value) {
    final cleaned = value
        .replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '_');
    return cleaned.isEmpty ? 'document' : cleaned;
  }

  String _rowSummary(_BatchRecord rec) {
    final parts = <String>[];
    for (final f in fields) {
      if (f.type.isTextLike) {
        final v = (rec.values[f.keyName] ?? '').trim();
        if (v.isNotEmpty) parts.add(v);
        if (parts.length >= 2) break;
      }
    }
    return parts.isEmpty ? 'Empty record' : parts.join(' • ');
  }

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(template.name),
        actions: [
          IconButton(
            tooltip: 'Open in Visual Editor',
            icon: const Icon(Icons.edit_outlined),
            onPressed: busy
                ? null
                : () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            CustomTemplateEditorScreen(template: template),
                      ),
                    );
                    if (mounted) setState(() {});
                  },
          ),
          IconButton(
            tooltip: 'Download CSV / XLSX Data Template',
            icon: const Icon(Icons.table_chart_outlined),
            onPressed: () => showCsvTemplateExportSheet(
              context,
              SpreadsheetTemplateService.customTemplateSpec(template),
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.description_outlined), text: 'Single Document'),
            Tab(icon: Icon(Icons.dynamic_feed_outlined), text: 'Multi / Batch'),
          ],
        ),
      ),
      body: Column(
        children: [
          if (busy) LinearProgressIndicator(
            value: _progressTotal > 0 ? _progress / _progressTotal : null,
            minHeight: 3,
          ),
          if (_statusText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Text(_statusText, style: const TextStyle(fontSize: 12)),
            ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildSingleTab(),
                _buildMultiTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSingleTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (fields.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'This template currently has static artwork/shapes only. You can still generate it directly or tap the pencil icon above to add dynamic fields.',
              ),
            ),
          ),
        for (final f in fields) _singleFieldWidget(f),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: busy ? null : _generateSinglePdf,
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('Generate & Preview Vector PDF'),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy ? null : () => _exportSingleImage(ImageFormat.png),
                icon: const Icon(Icons.image_outlined),
                label: const Text('Export PNG'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy ? null : () => _exportSingleImage(ImageFormat.jpg),
                icon: const Icon(Icons.photo_outlined),
                label: const Text('Export JPG'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMultiTab() {
    final selectedCount = _records.where((r) => r.selected).length;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Data Source & Batch Records',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 4),
                Text(
                  _batchSourceLabel ??
                      'Build records manually below, auto-generate sequential rows, or import CSV / XLSX.',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: busy ? null : _addEmptyRecord,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add Row'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: busy ? null : _quickGenerateSequentialRows,
                      icon: const Icon(Icons.format_list_numbered, size: 18),
                      label: const Text('Auto N Rows'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: busy ? null : _importSpreadsheet,
                      icon: const Icon(Icons.upload_file_outlined, size: 18),
                      label: const Text('Import CSV / XLSX'),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : _exportCurrentRowsCsv,
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: const Text('Export / Template'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Text(
              'Records (${_records.length}, $selectedCount selected)',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            TextButton(
              onPressed: () => setState(() {
                final allSelected = _records.every((r) => r.selected);
                for (final r in _records) {
                  r.selected = !allSelected;
                }
              }),
              child: Text(
                _records.every((r) => r.selected) ? 'Deselect All' : 'Select All',
              ),
            ),
            if (_records.length > 1)
              TextButton(
                onPressed: () => setState(() => _records.clear()),
                child: const Text('Clear', style: TextStyle(color: Colors.red)),
              ),
          ],
        ),
        if (_records.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'No batch records yet. Tap "Add Row", "Auto N Rows", or "Import CSV / XLSX" above.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        for (var i = 0; i < _records.length; i++)
          Card(
            child: ListTile(
              leading: Checkbox(
                value: _records[i].selected,
                onChanged: (v) =>
                    setState(() => _records[i].selected = v ?? false),
              ),
              title: Text('Record #${i + 1}'),
              subtitle: Text(
                _rowSummary(_records[i]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => _editBatchRecord(i),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Edit row',
                    icon: const Icon(Icons.edit_outlined, size: 19),
                    onPressed: () => _editBatchRecord(i),
                  ),
                  IconButton(
                    tooltip: 'Duplicate row',
                    icon: const Icon(Icons.copy, size: 18),
                    onPressed: () => setState(
                      () => _records.insert(i + 1, _records[i].copy()),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove row',
                    icon: const Icon(Icons.delete_outline, color: Colors.red, size: 19),
                    onPressed: () => setState(() => _records.removeAt(i)),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Output Format',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'merged', label: Text('Merged PDF', style: TextStyle(fontSize: 12))),
                    ButtonSegment(value: 'zip', label: Text('ZIP Archive', style: TextStyle(fontSize: 12))),
                    ButtonSegment(value: 'individual', label: Text('Files', style: TextStyle(fontSize: 12))),
                  ],
                  selected: {_batchOutputMode},
                  onSelectionChanged: (v) =>
                      setState(() => _batchOutputMode = v.first),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Also export PNG / JPG images'),
                  value: _alsoExportImages,
                  onChanged: (v) => setState(() => _alsoExportImages = v),
                ),
                if (_alsoExportImages)
                  SegmentedButton<ImageFormat>(
                    segments: const [
                      ButtonSegment(value: ImageFormat.png, label: Text('PNG')),
                      ButtonSegment(value: ImageFormat.jpg, label: Text('JPG')),
                    ],
                    selected: {_imageFormat},
                    onSelectionChanged: (v) =>
                        setState(() => _imageFormat = v.first),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: busy || selectedCount == 0 ? null : _runBatchGeneration,
          icon: const Icon(Icons.rocket_launch_outlined),
          label: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Generate $selectedCount Document${selectedCount == 1 ? "" : "s"}',
            ),
          ),
        ),
      ],
    );
  }

  Widget _singleFieldWidget(StudioElement f) {
    final label = '${f.label.isEmpty ? f.keyName : f.label}'
        '${f.required ? " *" : ""}';
    if (f.type == StudioElementType.checkbox) {
      final checked = {
        '1',
        'true',
        'yes',
        'x',
      }.contains((values[f.keyName] ?? '').toLowerCase());
      return SwitchListTile(
        title: Text(label),
        value: checked,
        onChanged: (v) => setState(() => values[f.keyName] = v.toString()),
      );
    }
    if (f.type.isImageLike) {
      final chosen = values[f.keyName] ?? '';
      return Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: ListTile(
          leading: Icon(
            f.type == StudioElementType.signature
                ? Icons.draw_outlined
                : Icons.image_outlined,
          ),
          title: Text(label),
          subtitle: Text(
            chosen.isEmpty
                ? (f.assetPath.isEmpty
                      ? 'Optional — no file selected'
                      : 'Using template default (${f.assetPath.split('/').last})')
                : chosen.split('/').last,
          ),
          trailing: Wrap(
            spacing: 4,
            children: [
              if (chosen.isNotEmpty)
                IconButton(
                  tooltip: 'Clear override',
                  icon: const Icon(Icons.clear, size: 18),
                  onPressed: () => setState(() => values[f.keyName] = ''),
                ),
              if (f.type == StudioElementType.signature)
                IconButton(
                  tooltip: 'Draw Signature',
                  icon: const Icon(Icons.draw),
                  onPressed: () => _drawSignatureForField(
                    f,
                    onSavedPath: (path) =>
                        setState(() => values[f.keyName] = path),
                  ),
                ),
              IconButton(
                tooltip: 'Pick Image',
                icon: const Icon(Icons.photo_library_outlined),
                onPressed: () => _pickImageForField(
                  f,
                  onSelected: (path) =>
                      setState(() => values[f.keyName] = path),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controllers[f.keyName],
        maxLines: f.type == StudioElementType.multilineText ? 3 : 1,
        decoration: InputDecoration(
          labelText: label,
          hintText: f.sampleValue,
          border: const OutlineInputBorder(),
          suffixIcon: f.type == StudioElementType.date
              ? IconButton(
                  icon: const Icon(Icons.calendar_month),
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: DateTime.now(),
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2040),
                    );
                    if (picked != null) {
                      final fmt = f.dateFormat.isEmpty
                          ? 'dd/MM/yyyy'
                          : f.dateFormat;
                      controllers[f.keyName]!.text = DateFormat(fmt).format(picked);
                    }
                  },
                )
              : null,
        ),
      ),
    );
  }
}
