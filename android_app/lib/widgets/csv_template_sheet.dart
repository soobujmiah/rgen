import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/spreadsheet_template_service.dart';
import '../services/storage_service.dart';

/// Reusable bottom sheet to preview column specs and export/share blank or
/// sample CSV / XLSX templates for any generator.
Future<void> showCsvTemplateExportSheet(
  BuildContext context,
  CsvTemplateSpec spec,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _CsvTemplateSheet(spec: spec),
  );
}

class _CsvTemplateSheet extends StatefulWidget {
  final CsvTemplateSpec spec;

  const _CsvTemplateSheet({required this.spec});

  @override
  State<_CsvTemplateSheet> createState() => _CsvTemplateSheetState();
}

class _CsvTemplateSheetState extends State<_CsvTemplateSheet> {
  SpreadsheetFormat _format = SpreadsheetFormat.csv;
  bool _includeSamples = true;
  bool _saving = false;
  String? _savedPath;

  Future<void> _save({required bool shareAfter}) async {
    if (widget.spec.headers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No data columns available to export yet.'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final path = await SpreadsheetTemplateService.saveTemplate(
        widget.spec,
        format: _format,
        includeSampleRows: _includeSamples,
      );
      if (!mounted) return;
      if (path == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not write template file to storage.'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      setState(() => _savedPath = path);
      if (shareAfter) {
        await StorageService.shareFile(path, widget.spec.title);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Export failed: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _copyHeaders() {
    final text = widget.spec.headers.join(',');
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Copied ${widget.spec.headers.length} column headers'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final headers = widget.spec.headers;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (_, scrollController) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
            child: Column(
              children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.table_chart_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.spec.title,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${headers.length} columns • Ready for Excel, Google Sheets & RGEN bulk',
                            style: TextStyle(
                              fontSize: 11,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              controller: scrollController,
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  widget.spec.description,
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'File format',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                SegmentedButton<SpreadsheetFormat>(
                  segments: const [
                    ButtonSegment(
                      value: SpreadsheetFormat.csv,
                      icon: Icon(Icons.description_outlined, size: 18),
                      label: Text('CSV (.csv)'),
                    ),
                    ButtonSegment(
                      value: SpreadsheetFormat.xlsx,
                      icon: Icon(Icons.grid_on_outlined, size: 18),
                      label: Text('Excel (.xlsx)'),
                    ),
                  ],
                  selected: {_format},
                  onSelectionChanged: _saving
                      ? null
                      : (v) => setState(() {
                            _format = v.first;
                            _savedPath = null;
                          }),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Include sample example rows',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    _includeSamples
                        ? 'Adds ${widget.spec.sampleRows.length} example row(s) showing date & field formats'
                        : 'Headers only (blank sheet ready for data entry)',
                    style: const TextStyle(fontSize: 11),
                  ),
                  value: _includeSamples,
                  onChanged: _saving
                      ? null
                      : (v) => setState(() {
                            _includeSamples = v;
                            _savedPath = null;
                          }),
                ),
                if (_savedPath != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.green.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.check_circle,
                              color: Colors.green,
                              size: 18,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Template saved successfully',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.green,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _savedPath!,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            TextButton.icon(
                              onPressed: () =>
                                  StorageService.openFile(_savedPath!),
                              icon: const Icon(Icons.open_in_new, size: 16),
                              label: const Text('Open'),
                            ),
                            TextButton.icon(
                              onPressed: () => StorageService.shareFile(
                                _savedPath!,
                                widget.spec.title,
                              ),
                              icon: const Icon(Icons.share, size: 16),
                              label: const Text('Share'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Columns & format guide',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: headers.isEmpty ? null : _copyHeaders,
                      icon: const Icon(Icons.copy, size: 16),
                      label: const Text(
                        'Copy headers',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
                if (headers.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(14),
                      child: Text(
                        'This template has no data fields yet. Add text, date, serial, or image fields in the Studio editor.',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                  )
                else
                  for (var i = 0; i < headers.length; i++)
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 11,
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(fontSize: 10),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  headers[i],
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                                if ((widget.spec.columnHints[headers[i]] ?? '')
                                    .isNotEmpty)
                                  Text(
                                    widget.spec.columnHints[headers[i]]!,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                if (_includeSamples &&
                                    widget.spec.sampleRows.isNotEmpty &&
                                    i < widget.spec.sampleRows.first.length &&
                                    widget.spec.sampleRows.first[i]
                                        .isNotEmpty)
                                  Text(
                                    'Example: ${widget.spec.sampleRows.first[i]}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: theme.colorScheme.primary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saving || headers.isEmpty
                        ? null
                        : () => _save(shareAfter: false),
                    icon: const Icon(Icons.download_outlined),
                    label: Text('Save ${_format.extension.toUpperCase()}'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _saving || headers.isEmpty
                        ? null
                        : () => _save(shareAfter: true),
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.ios_share),
                    label: const Text('Save & Share'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
