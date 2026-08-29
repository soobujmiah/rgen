import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/custom_template.dart';

Future<StudioElement?> showStudioElementProperties(
  BuildContext context,
  StudioElement source, {
  required Future<String> Function(String path, String folder) importAsset,
  ValueChanged<StudioElement>? onLiveUpdate,
}) {
  // FIX: 62% height bottom sheet that does NOT cover full document
  // User request: settings full screen covering doc, can't see changes
  return showModalBottomSheet<StudioElement>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withOpacity(0.15),
    builder: (ctx) => DraggableScrollableSheet(
      initialChildSize: 0.62,
      minChildSize: 0.35,
      maxChildSize: 0.92,
      expand: false,
      builder: (_, scrollController) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 12)],
        ),
        child: StudioElementPropertiesSheet(
          element: source.copy(),
          importAsset: importAsset,
          scrollController: scrollController,
          onLiveUpdate: onLiveUpdate,
        ),
      ),
    ),
  );
}

class StudioElementPropertiesSheet extends StatefulWidget {
  final StudioElement element;
  final Future<String> Function(String path, String folder) importAsset;
  final ScrollController? scrollController;
  final ValueChanged<StudioElement>? onLiveUpdate;

  const StudioElementPropertiesSheet({
    super.key,
    required this.element,
    required this.importAsset,
    this.scrollController,
    this.onLiveUpdate,
  });

  @override
  State<StudioElementPropertiesSheet> createState() =>
      _StudioElementPropertiesSheetState();
}

class _StudioElementPropertiesSheetState
    extends State<StudioElementPropertiesSheet> {
  late StudioElement e;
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
    valueController.addListener(_liveUpdate);
    labelController.addListener(_liveUpdate);
  }

  void _liveUpdate() {
    e.defaultValue = valueController.text;
    e.label = labelController.text.trim();
    final combined = '${e.defaultValue} ${e.pattern} ${e.label}';
    final hasBengali = RegExp(r'[\u0980-\u09FF]').hasMatch(combined);
    if (hasBengali && e.fontFamily != 'custom' && e.fontFamily != 'bengali') {
      e.fontFamily = 'bengali';
    }
    widget.onLiveUpdate?.call(e);
    setState(() {});
  }

  @override
  void dispose() {
    for (final c in [
      keyController,
      labelController,
      valueController,
      patternController,
      prefixController,
      suffixController,
      startController,
      incrementController,
    ]) {
      c.dispose();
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
      widget.onLiveUpdate?.call(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(
          text,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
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
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
        Slider(
          value: value.clamp(min, max).toDouble(),
          min: min,
          max: max,
          divisions: divisions,
          onChanged: (v) {
            setState(() => onChanged(v));
            widget.onLiveUpdate?.call(e);
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final textLike = e.type.isTextLike;
    final dataField = e.type.acceptsData;
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          ),
          child: Column(
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade400,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.tune, size: 18, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Live Edit — document visible behind',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () {
                            _applyText();
                            Navigator.pop(context, e);
                          },
                    child: const Text('Done'),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (busy) const LinearProgressIndicator(minHeight: 2),
        Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.blueGrey.withOpacity(0.3)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Color(e.fillColorArgb == 0 ? 0xFFE3F2FD : e.fillColorArgb),
                  border: Border.all(color: Color(e.borderColorArgb)),
                  shape: e.type == StudioElementType.ellipse ? BoxShape.circle : BoxShape.rectangle,
                ),
                child: textLike
                    ? Center(
                        child: Text(
                          e.defaultValue.isEmpty ? 'Aa' : e.defaultValue.characters.take(2).toString(),
                          style: TextStyle(
                            fontFamily: e.fontFamily == 'bengali' ? 'NotoSansBengali' : e.fontFamily == 'serif' ? 'NotoSerif' : 'NotoSans',
                            color: Color(e.colorArgb),
                            fontWeight: e.bold ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                      )
                    : Icon(Icons.text_fields, color: Color(e.colorArgb)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.label.isEmpty ? e.type.label : e.label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                    Text(
                      e.sampleValue.isEmpty ? 'Preview: ${e.defaultValue}' : 'Preview: ${e.sampleValue}',
                      style: const TextStyle(fontSize: 11),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            controller: widget.scrollController,
            padding: EdgeInsets.fromLTRB(
              16,
              4,
              16,
              20 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            children: [
              if (dataField) ...[
                _heading('Data field — edit original PDF text'),
                TextField(
                  controller: labelController,
                  decoration: const InputDecoration(
                    labelText: 'Display label',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: keyController,
                  decoration: const InputDecoration(
                    labelText: 'Data key / CSV column',
                    helperText: 'student_name, roll',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: valueController,
                  maxLines: e.type == StudioElementType.multilineText ? 3 : 1,
                  decoration: const InputDecoration(
                    labelText: 'Editable value (original PDF text)',
                    hintText: 'Change text inside PDF',
                    border: OutlineInputBorder(),
                    isDense: true,
                    helperText: 'Live — doc behind updates',
                  ),
                ),
                if (textLike && e.type != StudioElementType.serial) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: patternController,
                    decoration: const InputDecoration(
                      labelText: 'Formula / pattern',
                      helperText: 'Ref: {registration_no} / {roll}',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
              ],
              if (textLike) ...[
                _heading('Typography — match source'),
                DropdownButtonFormField<String>(
                  initialValue: e.fontFamily,
                  isDense: true,
                  decoration: const InputDecoration(
                    labelText: 'Font family',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'sans', child: Text('Noto Sans (Arial like)', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'serif', child: Text('Noto Serif (Times like)', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'calligraphy', child: Text('RGEN Calligraphy', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'bengali', child: Text('Noto Sans Bengali — বাংলা', style: TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'custom', child: Text('Imported custom — exact match', style: TextStyle(fontSize: 12))),
                  ],
                  onChanged: (v) {
                    setState(() => e.fontFamily = v ?? 'sans');
                    widget.onLiveUpdate?.call(e);
                  },
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: busy ? null : () => _pickAsset(font: true),
                  icon: const Icon(Icons.font_download_outlined, size: 18),
                  label: Text(
                    e.fontPath.isEmpty ? 'Import TTF/OTF to match source' : 'Replace custom font',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                _slider('Font size', e.fontSize, 5, 96, (v) => e.fontSize = v, divisions: 182, suffix: ' pt'),
                _slider('Min auto-fit', e.minFontSize, 4, e.fontSize.clamp(4, 96).toDouble(), (v) => e.minFontSize = v, divisions: 92, suffix: ' pt'),
                DropdownButtonFormField<int>(
                  isDense: true,
                  initialValue: palette.containsKey(e.colorArgb) ? e.colorArgb : 0xFF000000,
                  decoration: const InputDecoration(labelText: 'Text color', border: OutlineInputBorder(), isDense: true),
                  items: palette.entries
                      .where((en) => en.key != 0)
                      .map((en) => DropdownMenuItem(
                            value: en.key,
                            child: Row(children: [Container(width: 14, height: 14, color: Color(en.key)), const SizedBox(width: 8), Text(en.value, style: const TextStyle(fontSize: 12))]),
                          ))
                      .toList(),
                  onChanged: (v) {
                    setState(() => e.colorArgb = v ?? 0xFF000000);
                    widget.onLiveUpdate?.call(e);
                  },
                ),
                const SizedBox(height: 8),
                SegmentedButton<StudioTextAlignment>(
                  segments: const [
                    ButtonSegment(value: StudioTextAlignment.left, icon: Icon(Icons.format_align_left, size: 16)),
                    ButtonSegment(value: StudioTextAlignment.center, icon: Icon(Icons.format_align_center, size: 16)),
                    ButtonSegment(value: StudioTextAlignment.right, icon: Icon(Icons.format_align_right, size: 16)),
                    ButtonSegment(value: StudioTextAlignment.justify, icon: Icon(Icons.format_align_justify, size: 16)),
                  ],
                  selected: {e.alignment},
                  onSelectionChanged: (v) {
                    setState(() => e.alignment = v.first);
                    widget.onLiveUpdate?.call(e);
                  },
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    FilterChip(label: const Text('Bold', style: TextStyle(fontSize: 11)), selected: e.bold, onSelected: (v) { setState(() => e.bold = v); widget.onLiveUpdate?.call(e); }),
                    FilterChip(label: const Text('Italic', style: TextStyle(fontSize: 11)), selected: e.italic, onSelected: (v) { setState(() => e.italic = v); widget.onLiveUpdate?.call(e); }),
                    FilterChip(label: const Text('Underline', style: TextStyle(fontSize: 11)), selected: e.underline, onSelected: (v) { setState(() => e.underline = v); widget.onLiveUpdate?.call(e); }),
                    FilterChip(label: const Text('Auto-fit', style: TextStyle(fontSize: 11)), selected: e.autoFit, onSelected: (v) { setState(() => e.autoFit = v); widget.onLiveUpdate?.call(e); }),
                  ],
                ),
              ],
              _heading('Position'),
              _slider('X', e.x * 100, 0, 100, (v) => e.x = v / 100, suffix: '%'),
              _slider('Y', e.y * 100, 0, 100, (v) => e.y = v / 100, suffix: '%'),
              _slider('Width', e.width * 100, 1, 100, (v) => e.width = v / 100, suffix: '%'),
              _slider('Height', e.height * 100, 0.5, 100, (v) => e.height = v / 100, suffix: '%'),
              _slider('Rotation', e.rotation, -180, 180, (v) => e.rotation = v, divisions: 360, suffix: '°'),
              _slider('Opacity', e.opacity * 100, 5, 100, (v) => e.opacity = v / 100, divisions: 95, suffix: '%'),
              SwitchListTile(dense: true, contentPadding: EdgeInsets.zero, title: const Text('Lock', style: TextStyle(fontSize: 12)), value: e.locked, onChanged: (v) { setState(() => e.locked = v); widget.onLiveUpdate?.call(e); }),
              SwitchListTile(dense: true, contentPadding: EdgeInsets.zero, title: const Text('Hide in output', style: TextStyle(fontSize: 12)), value: e.hidden, onChanged: (v) { setState(() => e.hidden = v); widget.onLiveUpdate?.call(e); }),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: busy ? null : () { _applyText(); Navigator.pop(context, e); },
                icon: const Icon(Icons.check_circle_outline, size: 18),
                label: const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Text('Apply & Close')),
              ),
              const SizedBox(height: 10),
              const Text('Tip: Panel is 62% height so you can see doc behind. Drag to expand. Live update enabled.', style: TextStyle(fontSize: 10, color: Colors.grey)),
            ],
          ),
        ),
      ],
    );
  }
}
