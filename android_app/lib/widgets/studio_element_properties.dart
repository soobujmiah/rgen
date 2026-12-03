import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

import '../models/custom_template.dart';
import 'color_picker_dialog.dart';
import 'signature_pad_dialog.dart';

Future<StudioElement?> showStudioElementProperties(
  BuildContext context,
  StudioElement source, {
  required Future<String> Function(String path, String folder) importAsset,
  ValueChanged<StudioElement>? onLiveUpdate,
  List<String> availableFieldKeys = const [],
  String Function(String relativePath)? resolveAssetPath,
}) {
  return showModalBottomSheet<StudioElement>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.15),
    builder: (ctx) => DraggableScrollableSheet(
      initialChildSize: 0.62,
      minChildSize: 0.35,
      maxChildSize: 0.94,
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
          availableFieldKeys: availableFieldKeys,
          resolveAssetPath: resolveAssetPath,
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
  final List<String> availableFieldKeys;
  final String Function(String relativePath)? resolveAssetPath;

  const StudioElementPropertiesSheet({
    super.key,
    required this.element,
    required this.importAsset,
    this.scrollController,
    this.onLiveUpdate,
    this.availableFieldKeys = const [],
    this.resolveAssetPath,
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

  static const _quickColors = <int>[
    0xFF000000,
    0xFF333333,
    0xFF1E3A8A,
    0xFF0070C0,
    0xFF00838F,
    0xFFB00020,
    0xFF1B5E20,
    0xFFD4AF37,
    0xFFFFFFFF,
  ];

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
    patternController.addListener(_liveUpdate);
    prefixController.addListener(_liveUpdate);
    suffixController.addListener(_liveUpdate);
    startController.addListener(_liveUpdate);
    incrementController.addListener(_liveUpdate);
  }

  void _liveUpdate() {
    e.defaultValue = valueController.text;
    e.label = labelController.text.trim();
    e.pattern = patternController.text;
    e.serialPrefix = prefixController.text;
    e.serialSuffix = suffixController.text;
    e.serialStart = int.tryParse(startController.text) ?? 1;
    e.serialIncrement = int.tryParse(incrementController.text) ?? 1;

    final combined = '${e.defaultValue} ${e.pattern} ${e.label}';
    final hasBengali = RegExp(r'[\u0980-\u09FF]').hasMatch(combined);
    if (hasBengali && e.fontFamily != 'custom' && e.fontFamily != 'bengali') {
      e.fontFamily = 'bengali';
    }
    widget.onLiveUpdate?.call(e);
    if (mounted) setState(() {});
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
    final sanitized = keyController.text.trim().toLowerCase().replaceAll(
          RegExp(r'[^a-z0-9_]+'),
          '_',
        );
    e.keyName = sanitized.isEmpty ? e.keyName : sanitized;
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

  Future<void> _drawSignatureAsset() async {
    final pngBytes = await showSignaturePadDialog(
      context,
      title: 'Draw ${e.label.isEmpty ? "Signature / Stamp" : e.label}',
    );
    if (pngBytes == null || !mounted) return;
    setState(() => busy = true);
    File? tempFile;
    try {
      final tempDir = await getTemporaryDirectory();
      tempFile = File(
        '${tempDir.path}/sig_${DateTime.now().microsecondsSinceEpoch}.png',
      );
      await tempFile.writeAsBytes(pngBytes, flush: true);
      final relative = await widget.importAsset(tempFile.path, 'assets');
      if (!mounted) return;
      setState(() => e.assetPath = relative);
      widget.onLiveUpdate?.call(e);
    } finally {
      if (tempFile != null && await tempFile.exists()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _editExactNumber({
    required String title,
    required double currentValue,
    required double min,
    required double max,
    required String suffix,
    required ValueChanged<double> onSaved,
  }) async {
    final ctrl = TextEditingController(text: currentValue.toStringAsFixed(1));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Set $title'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          decoration: InputDecoration(
            labelText: '$title ($suffix)',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final parsed = double.tryParse(ctrl.text.trim());
      if (parsed != null) {
        setState(() => onSaved(parsed.clamp(min, max).toDouble()));
        widget.onLiveUpdate?.call(e);
      }
    }
    ctrl.dispose();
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
    String suffix = '',
    double step = 0.5,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '$label: ',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
            ),
            InkWell(
              onTap: () => _editExactNumber(
                title: label,
                currentValue: value,
                min: min,
                max: max,
                suffix: suffix.trim(),
                onSaved: onChanged,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '${value.toStringAsFixed(1)}$suffix',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const Spacer(),
            IconButton(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              icon: const Icon(Icons.remove, size: 16),
              onPressed: () {
                setState(
                  () => onChanged((value - step).clamp(min, max).toDouble()),
                );
                widget.onLiveUpdate?.call(e);
              },
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              icon: const Icon(Icons.add, size: 16),
              onPressed: () {
                setState(
                  () => onChanged((value + step).clamp(min, max).toDouble()),
                );
                widget.onLiveUpdate?.call(e);
              },
            ),
          ],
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

  Widget _colorRow({
    required String label,
    required int currentArgb,
    required ValueChanged<int> onChanged,
    bool allowTransparent = false,
  }) {
    final isTransparent = ((currentArgb >> 24) & 0xFF) == 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: () async {
                final picked = await showColorPickerDialog(
                  context,
                  initialArgb: isTransparent ? 0xFF000000 : currentArgb,
                  title: label,
                );
                if (picked != null && mounted) {
                  setState(() => onChanged(picked));
                  widget.onLiveUpdate?.call(e);
                }
              },
              icon: const Icon(Icons.colorize, size: 16),
              label: const Text('Custom Hex', style: TextStyle(fontSize: 11)),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            if (allowTransparent)
              _swatch(
                argb: 0x00FFFFFF,
                selected: isTransparent,
                transparent: true,
                onTap: () {
                  setState(() => onChanged(0x00FFFFFF));
                  widget.onLiveUpdate?.call(e);
                },
              ),
            for (final argb in _quickColors)
              _swatch(
                argb: argb,
                selected: !isTransparent && currentArgb == argb,
                onTap: () {
                  setState(() => onChanged(argb));
                  widget.onLiveUpdate?.call(e);
                },
              ),
            if (!isTransparent && !_quickColors.contains(currentArgb))
              _swatch(
                argb: currentArgb,
                selected: true,
                onTap: () {},
              ),
          ],
        ),
      ],
    );
  }

  Widget _swatch({
    required int argb,
    required bool selected,
    required VoidCallback onTap,
    bool transparent = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: transparent ? Colors.white : Color(argb),
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? Theme.of(context).colorScheme.primary
                : Colors.grey.shade400,
            width: selected ? 2.5 : 1,
          ),
        ),
        child: transparent
            ? const Icon(Icons.block, size: 16, color: Colors.grey)
            : null,
      ),
    );
  }

  String _resolvedAsset() {
    if (e.assetPath.isEmpty) return '';
    return widget.resolveAssetPath?.call(e.assetPath) ?? e.assetPath;
  }

  @override
  Widget build(BuildContext context) {
    final textLike = e.type.isTextLike;
    final dataField = e.type.acceptsData;
    final imageLike = e.type.isImageLike;
    final shapeLike = {
      StudioElementType.line,
      StudioElementType.rectangle,
      StudioElementType.ellipse,
      StudioElementType.checkbox,
    }.contains(e.type);

    final resolvedImgPath = _resolvedAsset();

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
                  Icon(
                    Icons.tune,
                    size: 18,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${e.type.label} — Live Edit',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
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
          margin: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: Colors.blueGrey.withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Color(
                    e.fillColorArgb == 0 ? 0xFFE3F2FD : e.fillColorArgb,
                  ),
                  border: Border.all(color: Color(e.borderColorArgb)),
                  shape: (e.type == StudioElementType.ellipse || e.circularClip)
                      ? BoxShape.circle
                      : BoxShape.rectangle,
                  borderRadius:
                      (e.type == StudioElementType.ellipse || e.circularClip)
                          ? null
                          : BorderRadius.circular(
                              e.borderRadius.clamp(0.0, 14.0),
                            ),
                ),
                child: textLike
                    ? Center(
                        child: Text(
                          e.sampleValue.isEmpty
                              ? 'Aa'
                              : e.sampleValue.characters.take(2).toString(),
                          style: TextStyle(
                            fontFamily: e.fontFamily == 'bengali'
                                ? 'NotoSansBengali'
                                : e.fontFamily == 'serif'
                                    ? 'NotoSerif'
                                    : 'NotoSans',
                            color: Color(e.colorArgb),
                            fontWeight:
                                e.bold ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                      )
                    : (imageLike &&
                            resolvedImgPath.isNotEmpty &&
                            File(resolvedImgPath).existsSync())
                        ? Image.file(
                            File(resolvedImgPath),
                            fit: BoxFit.contain,
                          )
                        : Icon(Icons.widgets_outlined, color: Color(e.colorArgb)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.label.isEmpty ? e.type.label : e.label,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      e.sampleValue.isEmpty
                          ? 'Key: ${e.keyName}'
                          : 'Preview: ${e.sampleValue}',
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
                _heading('Data field & CSV mapping'),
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
                  decoration: InputDecoration(
                    labelText: 'Data key / CSV column',
                    helperText: 'e.g. student_name, roll, reg_no',
                    border: const OutlineInputBorder(),
                    isDense: true,
                    suffixIcon: IconButton(
                      tooltip: 'Generate key from label',
                      icon: const Icon(Icons.auto_fix_normal, size: 18),
                      onPressed: () {
                        final k = labelController.text
                            .trim()
                            .toLowerCase()
                            .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
                            .replaceAll(RegExp(r'^_+|_+$'), '');
                        if (k.isNotEmpty) {
                          keyController.text = k;
                          e.keyName = k;
                        }
                      },
                    ),
                  ),
                ),
                if (e.type != StudioElementType.serial && !imageLike) ...[
                  const SizedBox(height: 10),
                  if (e.type == StudioElementType.checkbox)
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Default checked state'),
                      value: {
                        '1',
                        'true',
                        'yes',
                        'x',
                      }.contains(valueController.text.trim().toLowerCase()),
                      onChanged: (checked) {
                        valueController.text = checked.toString();
                      },
                    )
                  else
                    TextField(
                      controller: valueController,
                      maxLines:
                          e.type == StudioElementType.multilineText ? 3 : 1,
                      decoration: InputDecoration(
                        labelText: e.type == StudioElementType.qrCode
                            ? 'QR URL / Payload'
                            : e.type == StudioElementType.barcode
                                ? 'Barcode Value'
                                : 'Default / Editable value',
                        border: const OutlineInputBorder(),
                        isDense: true,
                        suffixIcon: e.type == StudioElementType.date
                            ? IconButton(
                                tooltip: 'Pick date',
                                icon: const Icon(Icons.calendar_month),
                                onPressed: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: DateTime.now(),
                                    firstDate: DateTime(2000),
                                    lastDate: DateTime(2040),
                                  );
                                  if (picked != null) {
                                    final fmt = e.dateFormat.isEmpty
                                        ? 'dd/MM/yyyy'
                                        : e.dateFormat;
                                    valueController.text =
                                        DateFormat(fmt).format(picked);
                                  }
                                },
                              )
                            : null,
                      ),
                    ),
                  if (e.type == StudioElementType.date) ...[
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: const [
                        'dd/MM/yyyy',
                        'dd-MM-yyyy',
                        'dd MMM yyyy',
                        'MMMM d, yyyy',
                        'yyyy-MM-dd',
                      ].contains(e.dateFormat)
                          ? e.dateFormat
                          : 'dd/MM/yyyy',
                      isDense: true,
                      decoration: const InputDecoration(
                        labelText: 'Auto Date Format',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'dd/MM/yyyy', child: Text('DD/MM/YYYY (29/11/2026)')),
                        DropdownMenuItem(value: 'dd-MM-yyyy', child: Text('DD-MM-YYYY (29-11-2026)')),
                        DropdownMenuItem(value: 'dd MMM yyyy', child: Text('DD MMM YYYY (29 Nov 2026)')),
                        DropdownMenuItem(value: 'MMMM d, yyyy', child: Text('Month D, YYYY (November 29, 2026)')),
                        DropdownMenuItem(value: 'yyyy-MM-dd', child: Text('ISO (2026-11-29)')),
                      ],
                      onChanged: (v) {
                        setState(() => e.dateFormat = v ?? 'dd/MM/yyyy');
                        widget.onLiveUpdate?.call(e);
                      },
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      children: [
                        ActionChip(
                          label: const Text('Auto Today', style: TextStyle(fontSize: 11)),
                          onPressed: () => valueController.clear(),
                        ),
                        ActionChip(
                          label: Text(
                            DateFormat(e.dateFormat).format(DateTime.now()),
                            style: const TextStyle(fontSize: 11),
                          ),
                          onPressed: () => valueController.text =
                              DateFormat(e.dateFormat).format(DateTime.now()),
                        ),
                      ],
                    ),
                  ],
                ],
                if (e.type.isTextLike &&
                    e.type != StudioElementType.serial) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'Document fields',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final token in const [
                        '{page}',
                        '{pages}',
                        '{today}',
                        '{today:dd MMM yyyy}',
                        '{today:dd/MM/yyyy}',
                      ])
                        ActionChip(
                          label: Text(token, style: const TextStyle(fontSize: 10)),
                          onPressed: () {
                            final next = valueController.text + token;
                            valueController.text = next;
                            _applyText();
                            widget.onLiveUpdate?.call(e);
                          },
                        ),
                    ],
                  ),
                  const Text(
                    '{page} = this page, {pages} = total pages, {today:…} = '
                    'today’s date in any pattern. Combine with a pattern such '
                    'as "Page {page} of {pages}".',
                    style: TextStyle(fontSize: 10, color: Colors.black54),
                  ),
                ],
                if (e.type == StudioElementType.serial) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Auto-Serial Numbering',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: prefixController,
                          decoration: const InputDecoration(
                            labelText: 'Prefix',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: suffixController,
                          decoration: const InputDecoration(
                            labelText: 'Suffix',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: startController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Start #',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: incrementController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Increment',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  _slider(
                    'Zero-pad digits',
                    e.serialDigits.toDouble(),
                    1,
                    10,
                    (v) => e.serialDigits = v.round(),
                    divisions: 9,
                    step: 1,
                  ),
                ],
                if ((textLike && e.type != StudioElementType.serial) ||
                    e.type == StudioElementType.qrCode ||
                    e.type == StudioElementType.barcode) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: patternController,
                    decoration: InputDecoration(
                      labelText: 'Formula / pattern',
                      helperText: e.type == StudioElementType.qrCode
                          ? 'Example: ID:{serial} | {student_name}'
                          : 'Example: Ref: {registration_no} / {roll}',
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  if (widget.availableFieldKeys.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final fk in widget.availableFieldKeys.take(10))
                          ActionChip(
                            label: Text('{$fk}', style: const TextStyle(fontSize: 10)),
                            onPressed: () {
                              patternController.text =
                                  '${patternController.text}{$fk}';
                            },
                          ),
                      ],
                    ),
                  ],
                ],
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Required when generating',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: e.required,
                  onChanged: (v) {
                    setState(() => e.required = v);
                    widget.onLiveUpdate?.call(e);
                  },
                ),
              ],
              if (imageLike) ...[
                _heading(
                  e.type == StudioElementType.signature
                      ? 'Signature / Stamp Image'
                      : 'Image / Photo Options',
                ),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: busy ? null : () => _pickAsset(font: false),
                        icon: const Icon(Icons.photo_library_outlined, size: 18),
                        label: Text(
                          e.assetPath.isEmpty ? 'Upload Image' : 'Replace Image',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                    if (e.type == StudioElementType.signature) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: busy ? null : _drawSignatureAsset,
                          icon: const Icon(Icons.draw_outlined, size: 18),
                          label: const Text(
                            'Draw Signature',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (e.assetPath.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Asset: ${e.assetPath.split('/').last}',
                          style: const TextStyle(fontSize: 11, color: Colors.grey),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          setState(() => e.assetPath = '');
                          widget.onLiveUpdate?.call(e);
                        },
                        icon: const Icon(Icons.clear, size: 16, color: Colors.red),
                        label: const Text('Clear', style: TextStyle(color: Colors.red)),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                SegmentedButton<StudioImageFit>(
                  segments: const [
                    ButtonSegment(value: StudioImageFit.contain, label: Text('Contain', style: TextStyle(fontSize: 11))),
                    ButtonSegment(value: StudioImageFit.cover, label: Text('Cover', style: TextStyle(fontSize: 11))),
                    ButtonSegment(value: StudioImageFit.fill, label: Text('Stretch', style: TextStyle(fontSize: 11))),
                  ],
                  selected: {e.imageFit},
                  onSelectionChanged: (v) {
                    setState(() => e.imageFit = v.first);
                    widget.onLiveUpdate?.call(e);
                  },
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Circular mask (round photo / seal)', style: TextStyle(fontSize: 12)),
                  value: e.circularClip,
                  onChanged: (v) {
                    setState(() => e.circularClip = v);
                    widget.onLiveUpdate?.call(e);
                  },
                ),
                _slider(
                  'Frame border width',
                  e.borderWidth,
                  0.0,
                  10.0,
                  (v) => e.borderWidth = v,
                  divisions: 40,
                  suffix: ' pt',
                ),
                if (e.borderWidth > 0) ...[
                  _colorRow(
                    label: 'Frame border color',
                    currentArgb: e.borderColorArgb,
                    onChanged: (c) => e.borderColorArgb = c,
                  ),
                  const SizedBox(height: 6),
                ],
                _slider(
                  'Corner radius',
                  e.borderRadius,
                  0.0,
                  40.0,
                  (v) => e.borderRadius = v,
                  divisions: 40,
                  suffix: ' pt',
                  step: 1,
                ),
              ],
              if (textLike) ...[
                _heading('Typography & Spacing'),
                DropdownButtonFormField<String>(
                  initialValue: e.fontFamily,
                  isDense: true,
                  decoration: const InputDecoration(
                    labelText: 'Font family',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'sans',
                      child: Text('Noto Sans (Arial like)', style: TextStyle(fontSize: 12)),
                    ),
                    DropdownMenuItem(
                      value: 'serif',
                      child: Text('Noto Serif (Times like)', style: TextStyle(fontSize: 12)),
                    ),
                    DropdownMenuItem(
                      value: 'calligraphy',
                      child: Text('RGEN Calligraphy', style: TextStyle(fontSize: 12)),
                    ),
                    DropdownMenuItem(
                      value: 'bengali',
                      child: Text('Noto Sans Bengali — বাংলা', style: TextStyle(fontSize: 12)),
                    ),
                    DropdownMenuItem(
                      value: 'custom',
                      child: Text('Imported custom font', style: TextStyle(fontSize: 12)),
                    ),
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
                    e.fontPath.isEmpty
                        ? 'Import TTF/OTF font'
                        : 'Replace custom font',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(height: 8),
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
                  'Min auto-fit',
                  e.minFontSize,
                  4,
                  e.fontSize.clamp(4, 96).toDouble(),
                  (v) => e.minFontSize = v,
                  divisions: 92,
                  suffix: ' pt',
                ),
                _slider(
                  'Line height',
                  e.lineHeight,
                  0.9,
                  2.5,
                  (v) => e.lineHeight = v,
                  divisions: 32,
                  suffix: 'x',
                  step: 0.1,
                ),
                _slider(
                  'Letter spacing',
                  e.letterSpacing,
                  -1.5,
                  10.0,
                  (v) => e.letterSpacing = v,
                  divisions: 46,
                  suffix: ' pt',
                ),
                _colorRow(
                  label: 'Text color',
                  currentArgb: e.colorArgb,
                  onChanged: (c) => e.colorArgb = c,
                ),
                const SizedBox(height: 10),
                const Text('Horizontal align', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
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
                const SizedBox(height: 8),
                const Text('Vertical align & Case', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                SegmentedButton<StudioVerticalAlignment>(
                  segments: const [
                    ButtonSegment(value: StudioVerticalAlignment.top, icon: Icon(Icons.vertical_align_top, size: 16), label: Text('Top', style: TextStyle(fontSize: 11))),
                    ButtonSegment(value: StudioVerticalAlignment.middle, icon: Icon(Icons.vertical_align_center, size: 16), label: Text('Mid', style: TextStyle(fontSize: 11))),
                    ButtonSegment(value: StudioVerticalAlignment.bottom, icon: Icon(Icons.vertical_align_bottom, size: 16), label: Text('Bot', style: TextStyle(fontSize: 11))),
                  ],
                  selected: {e.verticalAlignment},
                  onSelectionChanged: (v) {
                    setState(() => e.verticalAlignment = v.first);
                    widget.onLiveUpdate?.call(e);
                  },
                ),
                const SizedBox(height: 6),
                SegmentedButton<StudioTextTransform>(
                  segments: const [
                    ButtonSegment(value: StudioTextTransform.none, label: Text('Normal', style: TextStyle(fontSize: 10))),
                    ButtonSegment(value: StudioTextTransform.uppercase, label: Text('UPPER', style: TextStyle(fontSize: 10))),
                    ButtonSegment(value: StudioTextTransform.lowercase, label: Text('lower', style: TextStyle(fontSize: 10))),
                    ButtonSegment(value: StudioTextTransform.titleCase, label: Text('Title', style: TextStyle(fontSize: 10))),
                  ],
                  selected: {e.textTransform},
                  onSelectionChanged: (v) {
                    setState(() => e.textTransform = v.first);
                    widget.onLiveUpdate?.call(e);
                  },
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    FilterChip(
                      label: const Text('Bold', style: TextStyle(fontSize: 11)),
                      selected: e.bold,
                      onSelected: (v) {
                        setState(() => e.bold = v);
                        widget.onLiveUpdate?.call(e);
                      },
                    ),
                    FilterChip(
                      label: const Text('Italic', style: TextStyle(fontSize: 11)),
                      selected: e.italic,
                      onSelected: (v) {
                        setState(() => e.italic = v);
                        widget.onLiveUpdate?.call(e);
                      },
                    ),
                    FilterChip(
                      label: const Text('Underline', style: TextStyle(fontSize: 11)),
                      selected: e.underline,
                      onSelected: (v) {
                        setState(() => e.underline = v);
                        widget.onLiveUpdate?.call(e);
                      },
                    ),
                    FilterChip(
                      label: const Text('Auto-fit', style: TextStyle(fontSize: 11)),
                      selected: e.autoFit,
                      onSelected: (v) {
                        setState(() => e.autoFit = v);
                        widget.onLiveUpdate?.call(e);
                      },
                    ),
                  ],
                ),
                _heading('Text Box Background & Border'),
                _colorRow(
                  label: 'Box Fill Color',
                  currentArgb: e.fillColorArgb,
                  allowTransparent: true,
                  onChanged: (c) => e.fillColorArgb = c,
                ),
                const SizedBox(height: 8),
                _slider(
                  'Box border width',
                  e.borderWidth,
                  0.0,
                  8.0,
                  (v) => e.borderWidth = v,
                  divisions: 32,
                  suffix: ' pt',
                ),
                if (e.borderWidth > 0)
                  _colorRow(
                    label: 'Box border color',
                    currentArgb: e.borderColorArgb,
                    onChanged: (c) => e.borderColorArgb = c,
                  ),
                _slider(
                  'Corner radius',
                  e.borderRadius,
                  0.0,
                  32.0,
                  (v) => e.borderRadius = v,
                  divisions: 32,
                  suffix: ' pt',
                  step: 1,
                ),
                _slider(
                  'Inner padding',
                  e.padding,
                  0.0,
                  20.0,
                  (v) => e.padding = v,
                  divisions: 40,
                  suffix: ' pt',
                ),
              ],
              if (e.type == StudioElementType.qrCode ||
                  e.type == StudioElementType.barcode) ...[
                _heading('Code Format & Color'),
                if (e.type == StudioElementType.barcode) ...[
                  DropdownButtonFormField<StudioBarcodeType>(
                    initialValue: e.barcodeType,
                    isDense: true,
                    decoration: const InputDecoration(
                      labelText: 'Barcode Format',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: StudioBarcodeType.code128, child: Text('Code 128 (Alphanumeric)')),
                      DropdownMenuItem(value: StudioBarcodeType.code39, child: Text('Code 39')),
                      DropdownMenuItem(value: StudioBarcodeType.ean13, child: Text('EAN-13 (12/13 digits)')),
                      DropdownMenuItem(value: StudioBarcodeType.dataMatrix, child: Text('Data Matrix (2D)')),
                    ],
                    onChanged: (v) {
                      setState(() => e.barcodeType = v ?? StudioBarcodeType.code128);
                      widget.onLiveUpdate?.call(e);
                    },
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Show human-readable text below bars', style: TextStyle(fontSize: 12)),
                    value: e.showBarcodeText,
                    onChanged: (v) {
                      setState(() => e.showBarcodeText = v);
                      widget.onLiveUpdate?.call(e);
                    },
                  ),
                ],
                _colorRow(
                  label: 'Code Color',
                  currentArgb: e.colorArgb,
                  onChanged: (c) => e.colorArgb = c,
                ),
              ],
              if (shapeLike) ...[
                _heading('Shape, Line & Border Style'),
                _slider(
                  'Border / Stroke width',
                  e.borderWidth,
                  e.type == StudioElementType.line ? 0.5 : 0.0,
                  14.0,
                  (v) => e.borderWidth = v,
                  divisions: 56,
                  suffix: ' pt',
                ),
                _colorRow(
                  label: 'Stroke / Border Color',
                  currentArgb: e.borderColorArgb,
                  onChanged: (c) => e.borderColorArgb = c,
                ),
                if (e.type != StudioElementType.ellipse)
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Dashed stroke', style: TextStyle(fontSize: 12)),
                    value: e.dashed,
                    onChanged: (v) {
                      setState(() => e.dashed = v);
                      widget.onLiveUpdate?.call(e);
                    },
                  ),
                if (e.type == StudioElementType.rectangle ||
                    e.type == StudioElementType.checkbox)
                  _slider(
                    'Corner radius',
                    e.borderRadius,
                    0.0,
                    40.0,
                    (v) => e.borderRadius = v,
                    divisions: 40,
                    suffix: ' pt',
                    step: 1,
                  ),
                if (e.type != StudioElementType.line) ...[
                  const SizedBox(height: 8),
                  _colorRow(
                    label: 'Fill Color',
                    currentArgb: e.fillColorArgb,
                    allowTransparent: true,
                    onChanged: (c) => e.fillColorArgb = c,
                  ),
                ],
                if (e.type == StudioElementType.checkbox) ...[
                  const SizedBox(height: 10),
                  SegmentedButton<StudioCheckboxStyle>(
                    segments: const [
                      ButtonSegment(value: StudioCheckboxStyle.tick, label: Text('Tick ✓', style: TextStyle(fontSize: 11))),
                      ButtonSegment(value: StudioCheckboxStyle.cross, label: Text('Cross ✕', style: TextStyle(fontSize: 11))),
                      ButtonSegment(value: StudioCheckboxStyle.solid, label: Text('Solid ■', style: TextStyle(fontSize: 11))),
                    ],
                    selected: {e.checkboxStyle},
                    onSelectionChanged: (v) {
                      setState(() => e.checkboxStyle = v.first);
                      widget.onLiveUpdate?.call(e);
                    },
                  ),
                  const SizedBox(height: 10),
                  _colorRow(
                    label: 'Checkmark / Fill Color',
                    currentArgb: e.colorArgb,
                    onChanged: (c) => e.colorArgb = c,
                  ),
                ],
              ],
              _heading('Position, Size & Transform (tap pill to type)'),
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
                step: 5,
              ),
              _slider(
                'Opacity',
                e.opacity * 100,
                5,
                100,
                (v) => e.opacity = v / 100,
                divisions: 95,
                suffix: '%',
                step: 5,
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Lock position', style: TextStyle(fontSize: 12)),
                value: e.locked,
                onChanged: (v) {
                  setState(() => e.locked = v);
                  widget.onLiveUpdate?.call(e);
                },
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Hide in output', style: TextStyle(fontSize: 12)),
                value: e.hidden,
                onChanged: (v) {
                  setState(() => e.hidden = v);
                  widget.onLiveUpdate?.call(e);
                },
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: busy
                    ? null
                    : () {
                        _applyText();
                        Navigator.pop(context, e);
                      },
                icon: const Icon(Icons.check_circle_outline, size: 18),
                label: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text('Apply & Close'),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Tip: Drag top handle to resize panel. Tap any numeric badge to type an exact value.',
                style: TextStyle(fontSize: 10, color: Colors.grey),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
