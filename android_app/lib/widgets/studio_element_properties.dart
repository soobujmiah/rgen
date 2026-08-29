import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/custom_template.dart';

Future<StudioElement?> showStudioElementProperties(
  BuildContext context,
  StudioElement source, {
  required Future<String> Function(String path, String folder) importAsset,
}) {
  return showModalBottomSheet<StudioElement>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => StudioElementPropertiesSheet(
      element: source.copy(),
      importAsset: importAsset,
    ),
  );
}

class StudioElementPropertiesSheet extends StatefulWidget {
  final StudioElement element;
  final Future<String> Function(String path, String folder) importAsset;

  const StudioElementPropertiesSheet({
    super.key,
    required this.element,
    required this.importAsset,
  });

  @override
  State<StudioElementPropertiesSheet> createState() =>
      _StudioElementPropertiesSheetState();
}

class _StudioElementPropertiesSheetState
    extends State<StudioElementPropertiesSheet> {
  late final StudioElement e;
  late final TextEditingController keyController;
  late final TextEditingController labelController;
  late final TextEditingController valueController;
  late final TextEditingController patternController;
  late final TextEditingController prefixController;
  late final TextEditingController suffixController;
  late final TextEditingController startController;
  late final TextEditingController incrementController;
  bool busy = false;

  static const palette = <int, String>{
    0xFF000000: 'Black',
    0xFF333333: 'Charcoal',
    0xFFFFFFFF: 'White',
    0xFF0070C0: 'Blue',
    0xFF00A5E3: 'Cyan',
    0xFFB00020: 'Red',
    0xFF1B5E20: 'Green',
    0xFF8B5A2B: 'Brown',
    0xFFD4AF37: 'Gold',
    0x00000000: 'Transparent',
  };

  @override
  void initState() {
    super.initState();
    e = widget.element;
    keyController = TextEditingController(text: e.keyName);
    labelController = TextEditingController(text: e.label);
    valueController = TextEditingController(text: e.defaultValue);
    patternController = TextEditingController(text: e.pattern);
    prefixController = TextEditingController(text: e.serialPrefix);
    suffixController = TextEditingController(text: e.serialSuffix);
    startController = TextEditingController(text: e.serialStart.toString());
    incrementController = TextEditingController(
      text: e.serialIncrement.toString(),
    );
  }

  @override
  void dispose() {
    for (final controller in [
      keyController,
      labelController,
      valueController,
      patternController,
      prefixController,
      suffixController,
      startController,
      incrementController,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _applyText() {
    e.keyName = keyController.text.trim().toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9_]+'),
      '_',
    );
    e.label = labelController.text.trim();
    e.defaultValue = valueController.text;
    e.pattern = patternController.text;
    e.serialPrefix = prefixController.text;
    e.serialSuffix = suffixController.text;
    e.serialStart = int.tryParse(startController.text) ?? 1;
    e.serialIncrement = int.tryParse(incrementController.text) ?? 1;

    // Auto-detect Bangla: if user typed Bangla characters, switch to Bengali font
    // unless they explicitly chose a custom font. This fixes the reported
    // "Bangla font is not editable" issue where text was typed but font stayed sans.
    final combinedText = '${e.defaultValue} ${e.pattern} ${e.label}';
    final hasBengali = RegExp(r'[\u0980-\u09FF]').hasMatch(combinedText);
    if (hasBengali && e.fontFamily != 'custom' && e.fontFamily != 'bengali') {
      e.fontFamily = 'bengali';
    }

    e.clampGeometry();
  }

  Future<void> _pickAsset({required bool font}) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: font
          ? ['ttf', 'otf']
          : ['png', 'jpg', 'jpeg', 'webp', 'bmp'],
    );
    final path = result?.files.single.path;
    if (path == null) return;
    setState(() => busy = true);
    try {
      final relative = await widget.importAsset(
        path,
        font ? 'fonts' : 'assets',
      );
      if (!mounted) return;
      setState(() {
        if (font) {
          e.fontFamily = 'custom';
          e.fontPath = relative;
        } else {
          e.assetPath = relative;
        }
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Text(
      text,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
    ),
  );

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged, {
    int divisions = 100,
    String? suffix,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$label: ${value.toStringAsFixed(1)}${suffix ?? ''}',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        Slider(
          value: value.clamp(min, max).toDouble(),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: (v) => setState(() => onChanged(v)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final textLike = e.type.isTextLike;
    final dataField = e.type.acceptsData;
    return Scaffold(
      appBar: AppBar(
        title: Text('${e.type.label} properties'),
        actions: [
          TextButton.icon(
            onPressed: busy
                ? null
                : () {
                    _applyText();
                    Navigator.pop(context, e);
                  },
            icon: const Icon(Icons.check),
            label: const Text('Apply'),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          8,
          20,
          30 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        children: [
          if (busy) const LinearProgressIndicator(),
          if (dataField) ...[
            _heading('Data field'),
            TextField(
              controller: labelController,
              decoration: const InputDecoration(
                labelText: 'Display label',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: keyController,
              decoration: const InputDecoration(
                labelText: 'Data key / CSV column',
                helperText: 'Example: student_name, roll, issue_date',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: valueController,
              maxLines: e.type == StudioElementType.multilineText ? 4 : 1,
              decoration: InputDecoration(
                labelText: e.type.isImageLike
                    ? 'Fallback file path (normally use Import below)'
                    : 'Default / preview value',
                border: const OutlineInputBorder(),
              ),
            ),
            if (textLike && e.type != StudioElementType.serial) ...[
              const SizedBox(height: 12),
              TextField(
                controller: patternController,
                decoration: const InputDecoration(
                  labelText: 'Optional formula / pattern',
                  helperText: 'Example: Ref: {registration_no} / {roll}',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Required before generation'),
              value: e.required,
              onChanged: (v) => setState(() => e.required = v),
            ),
          ],
          if (textLike) ...[
            _heading('Typography'),
            DropdownButtonFormField<String>(
              initialValue: e.fontFamily,
              decoration: const InputDecoration(
                labelText: 'Font family',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'sans', child: Text('Noto Sans')),
                DropdownMenuItem(value: 'serif', child: Text('Noto Serif')),
                DropdownMenuItem(
                  value: 'calligraphy',
                  child: Text('RGEN Calligraphy'),
                ),
                DropdownMenuItem(
                  value: 'bengali',
                  child: Text('Noto Sans Bengali'),
                ),
                DropdownMenuItem(
                  value: 'custom',
                  child: Text('Imported custom font'),
                ),
              ],
              onChanged: (v) => setState(() => e.fontFamily = v ?? 'sans'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: busy ? null : () => _pickAsset(font: true),
              icon: const Icon(Icons.font_download_outlined),
              label: Text(
                e.fontPath.isEmpty
                    ? 'Import TTF / OTF font'
                    : 'Replace custom font',
              ),
            ),
            _slider(
              'Font size',
              e.fontSize,
              5,
              96,
              (v) => e.fontSize = v,
              divisions: 182,
              suffix: ' pt',
            ),
            _slider(
              'Minimum auto-fit size',
              e.minFontSize,
              4,
              e.fontSize.clamp(4, 96).toDouble(),
              (v) => e.minFontSize = v,
              divisions: 92,
              suffix: ' pt',
            ),
            DropdownButtonFormField<int>(
              initialValue: palette.containsKey(e.colorArgb)
                  ? e.colorArgb
                  : 0xFF000000,
              decoration: const InputDecoration(
                labelText: 'Text color',
                border: OutlineInputBorder(),
              ),
              items: palette.entries
                  .where((entry) => entry.key != 0)
                  .map(
                    (entry) => DropdownMenuItem(
                      value: entry.key,
                      child: Row(
                        children: [
                          Container(
                            width: 18,
                            height: 18,
                            color: Color(entry.key),
                          ),
                          const SizedBox(width: 10),
                          Text(entry.value),
                        ],
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => e.colorArgb = v ?? 0xFF000000),
            ),
            const SizedBox(height: 12),
            SegmentedButton<StudioTextAlignment>(
              segments: const [
                ButtonSegment(
                  value: StudioTextAlignment.left,
                  icon: Icon(Icons.format_align_left),
                ),
                ButtonSegment(
                  value: StudioTextAlignment.center,
                  icon: Icon(Icons.format_align_center),
                ),
                ButtonSegment(
                  value: StudioTextAlignment.right,
                  icon: Icon(Icons.format_align_right),
                ),
                ButtonSegment(
                  value: StudioTextAlignment.justify,
                  icon: Icon(Icons.format_align_justify),
                ),
              ],
              selected: {e.alignment},
              onSelectionChanged: (v) => setState(() => e.alignment = v.first),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                FilterChip(
                  label: const Text('Bold'),
                  selected: e.bold,
                  onSelected: (v) => setState(() => e.bold = v),
                ),
                FilterChip(
                  label: const Text('Italic'),
                  selected: e.italic,
                  onSelected: (v) => setState(() => e.italic = v),
                ),
                FilterChip(
                  label: const Text('Underline'),
                  selected: e.underline,
                  onSelected: (v) => setState(() => e.underline = v),
                ),
                FilterChip(
                  label: const Text('Auto-fit'),
                  selected: e.autoFit,
                  onSelected: (v) => setState(() => e.autoFit = v),
                ),
              ],
            ),
          ],
          if (e.type == StudioElementType.serial) ...[
            _heading('Serial-number rule'),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: prefixController,
                    decoration: const InputDecoration(
                      labelText: 'Prefix',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: suffixController,
                    decoration: const InputDecoration(
                      labelText: 'Suffix',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: startController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Start',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: incrementController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Increment',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            _slider(
              'Minimum digits',
              e.serialDigits.toDouble(),
              1,
              10,
              (v) => e.serialDigits = v.round(),
              divisions: 9,
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Preview: ${prefixController.text}${e.serialStart.toString().padLeft(e.serialDigits, '0')}${suffixController.text}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
          if (e.type.isImageLike) ...[
            _heading('Image source'),
            OutlinedButton.icon(
              onPressed: busy ? null : () => _pickAsset(font: false),
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(
                e.assetPath.isEmpty
                    ? 'Import default image / signature'
                    : 'Replace imported image',
              ),
            ),
            if (e.assetPath.isNotEmpty)
              Text(
                e.assetPath,
                style: const TextStyle(fontSize: 11),
                overflow: TextOverflow.ellipsis,
              ),
          ],
          if ({
            StudioElementType.line,
            StudioElementType.rectangle,
            StudioElementType.ellipse,
          }.contains(e.type)) ...[
            _heading('Shape'),
            _slider(
              'Line width',
              e.borderWidth,
              0.25,
              12,
              (v) => e.borderWidth = v,
              divisions: 47,
              suffix: ' pt',
            ),
            DropdownButtonFormField<int>(
              initialValue: palette.containsKey(e.borderColorArgb)
                  ? e.borderColorArgb
                  : 0xFF000000,
              decoration: const InputDecoration(
                labelText: 'Border color',
                border: OutlineInputBorder(),
              ),
              items: palette.entries
                  .where((entry) => entry.key != 0)
                  .map(
                    (entry) => DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                  )
                  .toList(),
              onChanged: (v) =>
                  setState(() => e.borderColorArgb = v ?? 0xFF000000),
            ),
            if (e.type != StudioElementType.line) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: palette.containsKey(e.fillColorArgb)
                    ? e.fillColorArgb
                    : 0,
                decoration: const InputDecoration(
                  labelText: 'Fill color',
                  border: OutlineInputBorder(),
                ),
                items: palette.entries
                    .map(
                      (entry) => DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => e.fillColorArgb = v ?? 0),
              ),
            ],
          ],
          _heading('Position and behavior'),
          _slider('X', e.x * 100, 0, 100, (v) => e.x = v / 100, suffix: '%'),
          _slider('Y', e.y * 100, 0, 100, (v) => e.y = v / 100, suffix: '%'),
          _slider(
            'Width',
            e.width * 100,
            1,
            100,
            (v) => e.width = v / 100,
            suffix: '%',
          ),
          _slider(
            'Height',
            e.height * 100,
            0.5,
            100,
            (v) => e.height = v / 100,
            suffix: '%',
          ),
          _slider(
            'Rotation',
            e.rotation,
            -180,
            180,
            (v) => e.rotation = v,
            divisions: 360,
            suffix: '°',
          ),
          _slider(
            'Opacity',
            e.opacity * 100,
            5,
            100,
            (v) => e.opacity = v / 100,
            divisions: 95,
            suffix: '%',
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Lock element'),
            subtitle: const Text('Prevents accidental dragging/resizing'),
            value: e.locked,
            onChanged: (v) => setState(() => e.locked = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Hide in output'),
            value: e.hidden,
            onChanged: (v) => setState(() => e.hidden = v),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: busy
                ? null
                : () {
                    _applyText();
                    Navigator.pop(context, e);
                  },
            icon: const Icon(Icons.check_circle_outline),
            label: const Padding(
              padding: EdgeInsets.symmetric(vertical: 13),
              child: Text('Apply changes'),
            ),
          ),
        ],
      ),
    );
  }
}
