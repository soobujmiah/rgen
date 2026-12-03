import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:barcode/barcode.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/custom_template.dart';
import '../services/custom_pdf_service.dart';
import '../services/custom_template_store.dart';
import '../services/smart_editable_service.dart';
import '../services/spreadsheet_template_service.dart';
import '../services/studio_document_tools.dart';
import '../services/studio_ocr_service.dart';
import '../widgets/color_picker_dialog.dart';
import '../widgets/csv_template_sheet.dart';
import '../widgets/studio_element_properties.dart';
import 'custom_template_generate.dart';
import 'preview_screen.dart';

class CustomTemplateEditorScreen extends StatefulWidget {
  final CustomTemplate template;

  const CustomTemplateEditorScreen({super.key, required this.template});

  @override
  State<CustomTemplateEditorScreen> createState() =>
      _CustomTemplateEditorScreenState();
}

class _CustomTemplateEditorScreenState
    extends State<CustomTemplateEditorScreen> {
  final store = CustomTemplateStore();
  final transformation = TransformationController();
  late CustomTemplate template;
  int pageIndex = 0;
  String? selectedId;
  bool showGrid = true;
  bool cleanPreview = false;
  bool zoomMode = false;
  bool busy = false;
  bool dirty = false;
  bool _snapCenterH = false;
  bool _snapCenterV = false;

  /// Elements selected on top of [selectedId] (long-press / select-all).
  final Set<String> _extraSelection = <String>{};
  final Map<String, Offset> _dragOrigins = <String, Offset>{};
  Offset _dragAccum = Offset.zero;

  StudioElement? _copiedStyle;
  StudioElement? _clipboardElement;

  final undoStack = <String>[];
  final redoStack = <String>[];
  final Set<String> _loadedCustomFonts = {};
  final Map<String, String> _customFontFamilyMap = {};

  StudioPage get page => template.pages[pageIndex];

  StudioElement? get selected {
    if (selectedId == null) return null;
    for (final e in page.elements) {
      if (e.id == selectedId) return e;
    }
    return null;
  }

  /// Every element currently selected, primary first. Multi-select is additive
  /// on top of [selectedId] so the whole single-element workflow (properties,
  /// resize handles, quick edit) keeps working unchanged.
  List<StudioElement> get selectedElements {
    final list = <StudioElement>[];
    final primary = selected;
    if (primary != null) list.add(primary);
    for (final e in page.elements) {
      if (e.id == selectedId) continue;
      if (_extraSelection.contains(e.id)) list.add(e);
    }
    return list;
  }

  int get selectionCount => selectedElements.length;

  bool _isSelected(String id) =>
      id == selectedId || _extraSelection.contains(id);

  /// Long-press on the canvas: adds / removes an element from the selection.
  void _toggleInSelection(StudioElement element) {
    _checkpoint();
    setState(() {
      if (selectionCount <= 1) {
        selectedId = element.id;
        _extraSelection.clear();
        return;
      }
      if (_extraSelection.contains(element.id)) {
        _extraSelection.remove(element.id);
      } else if (selectedId == element.id) {
        // Promote another element to primary so the first tap still deselects.
        final remaining =
            page.elements.where((e) => _extraSelection.contains(e.id)).toList();
        if (remaining.isNotEmpty) {
          _extraSelection.remove(remaining.first.id);
          selectedId = remaining.first.id;
        } else {
          selectedId = null;
        }
      } else {
        _extraSelection.add(element.id);
      }
    });
  }

  void _selectAllOnPage() {
    setState(() {
      _extraSelection
        ..clear()
        ..addAll(page.elements.map((e) => e.id));
      if (page.elements.isNotEmpty) {
        selectedId = page.elements.last.id;
        _extraSelection.remove(selectedId);
      }
    });
  }

  void _clearSelection() {
    setState(() {
      selectedId = null;
      _extraSelection.clear();
    });
  }

  @override
  void initState() {
    super.initState();
    template = widget.template.copy();
    _preloadCustomFonts();
  }

  Future<void> _preloadCustomFonts() async {
    for (final p in template.pages) {
      for (final e in p.elements) {
        if (e.fontFamily == 'custom' && e.fontPath.isNotEmpty) {
          await _loadCustomFont(e);
        }
      }
    }
  }

  Future<void> _loadCustomFont(StudioElement e) async {
    final path = template.resolvePath(e.fontPath);
    if (_loadedCustomFonts.contains(path)) return;
    try {
      final file = File(path);
      if (!await file.exists()) return;
      final bytes = await file.readAsBytes();
      final familyName = 'Custom_${e.fontPath.hashCode}';
      final loader = FontLoader(familyName);
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
      await loader.load();
      _loadedCustomFonts.add(path);
      _customFontFamilyMap[e.fontPath] = familyName;
      if (mounted) setState(() {});
    } catch (_) {}
  }

  @override
  void dispose() {
    transformation.dispose();
    super.dispose();
  }

  String _snapshot() => jsonEncode(template.toJson());

  void _checkpoint() {
    undoStack.add(_snapshot());
    if (undoStack.length > 80) undoStack.removeAt(0);
    redoStack.clear();
    dirty = true;
  }

  void _restore(String snapshot) {
    final base = template.basePath;
    template = CustomTemplate.fromJson(
      Map<String, dynamic>.from(jsonDecode(snapshot) as Map),
    );
    template.basePath = base;
    pageIndex = pageIndex
        .clamp(0, math.max(0, template.pages.length - 1))
        .toInt();
    selectedId = null;
    _extraSelection.clear();
    _dragOrigins.clear();
    _dragAccum = Offset.zero;
    dirty = true;
    setState(() {});
  }

  void _undo() {
    if (undoStack.isEmpty) return;
    redoStack.add(_snapshot());
    _restore(undoStack.removeLast());
  }

  void _redo() {
    if (redoStack.isEmpty) return;
    undoStack.add(_snapshot());
    _restore(redoStack.removeLast());
  }

  Future<void> _save({bool notify = true}) async {
    setState(() => busy = true);
    try {
      await store.save(template);
      dirty = false;
      if (notify && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Template saved offline.')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _saveAndOpenGenerator({int initialTab = 0}) async {
    await _save(notify: false);
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomTemplateGenerateScreen(
          template: template,
          initialTabIndex: initialTab,
        ),
      ),
    );
  }

  Future<void> _preview() async {
    setState(() => busy = true);
    try {
      final bytes = await CustomPdfService.render(template, const {});
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PreviewScreen(
            pdfBytes: bytes,
            title: '${template.name} Preview',
            filename: '${_safe(template.name)}_preview.pdf',
            subfolder: 'custom',
          ),
        ),
      );
    } catch (error) {
      _message('Preview failed: $error');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String _safe(String value) => value
      .replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '')
      .trim()
      .replaceAll(RegExp(r'\s+'), '_');

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _openProperties(StudioElement element) async {
    _checkpoint();
    final originalIndex = page.elements.indexWhere((e) => e.id == element.id);
    if (originalIndex < 0) return;

    void onLive(StudioElement live) {
      final idx = page.elements.indexWhere((e) => e.id == element.id);
      if (idx >= 0) {
        page.elements[idx] = live;
        setState(() {});
      }
    }

    final keys = template.dataFields
        .map((f) => f.keyName)
        .where((k) => k != element.keyName)
        .toList();

    final updated = await showStudioElementProperties(
      context,
      element,
      importAsset: (path, folder) =>
          store.importAsset(template, path, folder: folder),
      onLiveUpdate: onLive,
      availableFieldKeys: keys,
      resolveAssetPath: template.resolvePath,
    );
    if (updated == null) {
      if (undoStack.isNotEmpty) {
        _restore(undoStack.removeLast());
        redoStack.clear();
      }
      return;
    }
    final index = page.elements.indexWhere((e) => e.id == element.id);
    if (index >= 0) page.elements[index] = updated;
    selectedId = updated.id;
    if (updated.fontFamily == 'custom' && updated.fontPath.isNotEmpty) {
      await _loadCustomFont(updated);
    }
    setState(() {});
  }

  Future<void> _quickEditSelected() async {
    final e = selected;
    if (e == null) return;
    if (!e.type.acceptsData || e.type.isImageLike || e.type == StudioElementType.checkbox) {
      await _openProperties(e);
      return;
    }
    final ctrl = TextEditingController(text: e.defaultValue);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Quick Edit — ${e.label}'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: e.type == StudioElementType.multilineText ? 4 : 2,
          decoration: const InputDecoration(
            labelText: 'Value',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx, false);
              _openProperties(e);
            },
            child: const Text('All Properties'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true) {
      _checkpoint();
      e.defaultValue = ctrl.text;
      setState(() {});
    }
    ctrl.dispose();
  }

  Future<void> _addElement() async {
    final choice = await showModalBottomSheet<_PickerSelection>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _ElementPicker(),
    );
    if (choice == null) return;
    _checkpoint();
    if (choice.type != null) {
      final element =
          StudioElement.create(choice.type!, page.elements.length + 1);
      var offset = page.elements.length * 0.018;
      if (offset > 0.30) offset = 0;
      element.x = (0.15 + offset).clamp(0, 0.7).toDouble();
      element.y = (0.15 + offset).clamp(0, 0.8).toDouble();
      page.elements.add(element);
      selectedId = element.id;
      setState(() {});
      await _openProperties(element);
    } else if (choice.blockId != null) {
      _insertBuildingBlock(choice.blockId!);
    }
  }

  void _insertBuildingBlock(String blockId) {
    final seq = page.elements.length + 1;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    switch (blockId) {
      case 'header_block':
        page.elements.addAll([
          StudioElement(
            id: '${stamp}_h1',
            type: StudioElementType.text,
            keyName: 'organization_$seq',
            label: 'Organization Name',
            defaultValue: 'INSTITUTE / ORGANIZATION NAME',
            x: 0.08,
            y: 0.06,
            width: 0.84,
            height: 0.06,
            fontFamily: 'serif',
            fontSize: 20,
            bold: true,
            colorArgb: 0xFF1E3A8A,
            alignment: StudioTextAlignment.center,
          ),
          StudioElement(
            id: '${stamp}_h2',
            type: StudioElementType.text,
            keyName: 'subtitle_$seq',
            label: 'Address / Subtitle',
            defaultValue: 'Address • Phone • Official Document',
            x: 0.12,
            y: 0.12,
            width: 0.76,
            height: 0.04,
            fontSize: 11,
            colorArgb: 0xFF475569,
            alignment: StudioTextAlignment.center,
          ),
          StudioElement(
            id: '${stamp}_hl',
            type: StudioElementType.line,
            keyName: 'divider_$seq',
            label: 'Header Divider',
            x: 0.08,
            y: 0.17,
            width: 0.84,
            height: 0.01,
            borderColorArgb: 0xFF1E3A8A,
            borderWidth: 1.5,
          ),
        ]);
        break;
      case 'signature_block':
        page.elements.addAll([
          StudioElement(
            id: '${stamp}_sig',
            type: StudioElementType.signature,
            keyName: 'authority_signature_$seq',
            label: 'Signature',
            x: 0.64,
            y: 0.76,
            width: 0.26,
            height: 0.09,
          ),
          StudioElement(
            id: '${stamp}_sline',
            type: StudioElementType.line,
            keyName: 'sig_line_$seq',
            label: 'Signature Line',
            x: 0.62,
            y: 0.855,
            width: 0.30,
            height: 0.01,
            borderColorArgb: 0xFF000000,
            borderWidth: 1.0,
          ),
          StudioElement(
            id: '${stamp}_slbl',
            type: StudioElementType.text,
            keyName: 'signer_title_$seq',
            label: 'Signatory Title',
            defaultValue: 'Authorized Signature',
            x: 0.62,
            y: 0.865,
            width: 0.30,
            height: 0.045,
            fontSize: 11,
            bold: true,
            alignment: StudioTextAlignment.center,
          ),
        ]);
        break;
      case 'photo_frame':
        page.elements.addAll([
          StudioElement(
            id: '${stamp}_pbox',
            type: StudioElementType.rectangle,
            keyName: 'photo_frame_$seq',
            label: 'Photo Frame',
            x: 0.72,
            y: 0.18,
            width: 0.20,
            height: 0.18,
            borderColorArgb: 0xFF1E3A8A,
            fillColorArgb: 0xFFF8FAFC,
            borderWidth: 1.5,
            borderRadius: 6,
          ),
          StudioElement(
            id: '${stamp}_photo',
            type: StudioElementType.photo,
            keyName: 'photo_$seq',
            label: 'Student Photo',
            x: 0.73,
            y: 0.19,
            width: 0.18,
            height: 0.16,
            imageFit: StudioImageFit.cover,
          ),
        ]);
        break;
      case 'footer_block':
        page.elements.addAll([
          StudioElement(
            id: '${stamp}_fline',
            type: StudioElementType.line,
            keyName: 'footer_line_$seq',
            label: 'Footer Divider',
            x: 0.08,
            y: 0.915,
            width: 0.84,
            height: 0.01,
            borderColorArgb: 0xFF94A3B8,
            borderWidth: 0.8,
          ),
          StudioElement(
            id: '${stamp}_fnote',
            type: StudioElementType.text,
            keyName: 'footer_note_$seq',
            label: 'Footer Note',
            defaultValue: 'This document was issued by RGEN.',
            x: 0.08,
            y: 0.925,
            width: 0.56,
            height: 0.035,
            fontSize: 9,
            colorArgb: 0xFF475569,
            alignment: StudioTextAlignment.left,
          ),
          StudioElement(
            id: '${stamp}_fpage',
            type: StudioElementType.text,
            keyName: '',
            label: 'Page Number',
            defaultValue: 'Page {page} of {pages}',
            x: 0.66,
            y: 0.925,
            width: 0.26,
            height: 0.035,
            fontSize: 9,
            colorArgb: 0xFF475569,
            alignment: StudioTextAlignment.right,
          ),
        ]);
        break;
      case 'page_number_block':
        page.elements.add(
          StudioElement(
            id: '${stamp}_pn',
            type: StudioElementType.text,
            keyName: '',
            label: 'Page Number',
            defaultValue: 'Page {page} of {pages}',
            x: 0.38,
            y: 0.93,
            width: 0.24,
            height: 0.035,
            fontSize: 9,
            alignment: StudioTextAlignment.center,
            colorArgb: 0xFF475569,
          ),
        );
        break;
      case 'date_line_block':
        page.elements.addAll([
          StudioElement(
            id: '${stamp}_dl',
            type: StudioElementType.text,
            keyName: '',
            label: 'Issue Date',
            defaultValue: 'Date: {today:dd MMM yyyy}',
            x: 0.08,
            y: 0.86,
            width: 0.30,
            height: 0.035,
            fontSize: 10,
          ),
          StudioElement(
            id: '${stamp}_dline',
            type: StudioElementType.line,
            keyName: 'issue_date_line_$seq',
            label: 'Date Line',
            x: 0.36,
            y: 0.885,
            width: 0.22,
            height: 0.01,
            borderColorArgb: 0xFF000000,
            borderWidth: 0.8,
          ),
        ]);
        break;
      case 'page_frame':
        page.showPageBorder = true;
        page.pageBorderWidth = 2.5;
        page.pageBorderColorArgb = 0xFF1E3A8A;
        break;
    }
    if (page.elements.isNotEmpty) {
      selectedId = page.elements.last.id;
    }
    setState(() {});
  }

  void _copyElementToClipboard() {
    final e = selected;
    if (e == null) return;
    _clipboardElement = e.copy();
    _message('Copied element "${e.label}" — switch page or paste now.');
  }

  void _pasteClipboardElement() {
    final clip = _clipboardElement;
    if (clip == null) return;
    _checkpoint();
    final copy = clip.copy();
    copy.id = '${DateTime.now().microsecondsSinceEpoch}_paste';
    copy.x = (copy.x + 0.02).clamp(0, 1 - copy.width).toDouble();
    copy.y = (copy.y + 0.02).clamp(0, 1 - copy.height).toDouble();
    page.elements.add(copy);
    selectedId = copy.id;
    setState(() {});
  }

  void _copyStyleFromSelected() {
    final e = selected;
    if (e == null) return;
    _copiedStyle = e.copy();
    _message('Style copied from "${e.label}". Select another element and Paste Style.');
    setState(() {});
  }

  void _pasteStyleToSelected() {
    final src = _copiedStyle;
    if (src == null) return;
    final targets = selectedElements;
    if (targets.isEmpty) return;
    _checkpoint();
    final target = targets.first;
    for (final extra in targets.skip(1)) {
      _copyStyleOnto(extra, src);
    }
    target
      ..fontFamily = src.fontFamily
      ..fontPath = src.fontPath
      ..fontSize = src.fontSize
      ..minFontSize = src.minFontSize
      ..colorArgb = src.colorArgb
      ..bold = src.bold
      ..italic = src.italic
      ..underline = src.underline
      ..alignment = src.alignment
      ..verticalAlignment = src.verticalAlignment
      ..textTransform = src.textTransform
      ..lineHeight = src.lineHeight
      ..letterSpacing = src.letterSpacing
      ..borderColorArgb = src.borderColorArgb
      ..fillColorArgb = src.fillColorArgb
      ..borderWidth = src.borderWidth
      ..borderRadius = src.borderRadius
      ..padding = src.padding
      ..opacity = src.opacity;
    setState(() {});
    _message('Applied style to "${target.label}".');
  }

  /// Deletes the primary element and every multi-selected element.
  void _deleteSelected() {
    final targets = selectedElements.where((e) => !e.locked).toList();
    if (targets.isEmpty) return;
    _checkpoint();
    final ids = targets.map((e) => e.id).toSet();
    page.elements.removeWhere((e) => ids.contains(e.id));
    selectedId = null;
    _extraSelection.clear();
    setState(() {});
  }

  /// Locks or unlocks every selected element at once.
  void _setSelectionLocked(bool locked) {
    final targets = selectedElements;
    if (targets.isEmpty) return;
    _checkpoint();
    for (final e in targets) {
      e.locked = locked;
    }
    setState(() {});
    _message(locked
        ? 'Locked ${targets.length} element(s).'
        : 'Unlocked ${targets.length} element(s).');
  }

  /// Duplicates the primary element; multi-selected elements are duplicated
  /// too so a group of boxes can be cloned in one step.
  void _duplicateSelection() {
    final targets = selectedElements;
    if (targets.isEmpty) return;
    _checkpoint();
    final created = <String>[];
    final stamp = DateTime.now().microsecondsSinceEpoch;
    for (var i = 0; i < targets.length; i++) {
      final copy = targets[i].copy();
      copy.id = '${stamp}_copy$i';
      copy.keyName =
          copy.keyName.isEmpty ? '' : '${copy.keyName}_copy${i + 1}';
      copy.label = copy.label.isEmpty ? '' : '${copy.label} Copy';
      copy.x = (copy.x + 0.025).clamp(0.0, 1 - copy.width).toDouble();
      copy.y = (copy.y + 0.025).clamp(0.0, 1 - copy.height).toDouble();
      page.elements.add(copy);
      created.add(copy.id);
    }
    selectedId = created.isEmpty ? null : created.last;
    _extraSelection
      ..clear()
      ..addAll(created.take(created.length - 1));
    setState(() {});
  }

  /// Applies a style to every selected element (multi-select aware).
  void _applyStyleToSelection(StudioElement source) {
    _copiedStyle = source.copy();
    final targets = selectedElements.where((e) => e.id != source.id).toList();
    if (targets.isEmpty) {
      _message('Style copied from "${source.label}". Select another element and Paste Style.');
      setState(() {});
      return;
    }
    _checkpoint();
    for (final target in targets) {
      _copyStyleOnto(target, source);
    }
    setState(() {});
    _message('Applied style to ${targets.length} element(s).');
  }

  void _copyStyleOnto(StudioElement target, StudioElement src) {
    target
      ..fontFamily = src.fontFamily
      ..fontPath = src.fontPath
      ..fontSize = src.fontSize
      ..minFontSize = src.minFontSize
      ..colorArgb = src.colorArgb
      ..bold = src.bold
      ..italic = src.italic
      ..underline = src.underline
      ..alignment = src.alignment
      ..verticalAlignment = src.verticalAlignment
      ..textTransform = src.textTransform
      ..lineHeight = src.lineHeight
      ..letterSpacing = src.letterSpacing
      ..borderColorArgb = src.borderColorArgb
      ..fillColorArgb = src.fillColorArgb
      ..borderWidth = src.borderWidth
      ..borderRadius = src.borderRadius
      ..padding = src.padding
      ..opacity = src.opacity;
  }

  void _alignElementSelection(String mode) {
    final targets = selectedElements;
    if (targets.length < 2) {
      _alignSelected(mode);
      return;
    }
    _checkpoint();
    StudioDocumentTools.alignSelection(targets, mode);
    setState(() {});
    _message('Aligned ${targets.length} elements.');
  }

  void _distributeSelection({required bool horizontal}) {
    final targets = selectedElements;
    if (targets.length < 3) {
      _message('Select three or more elements to distribute them evenly.');
      return;
    }
    _checkpoint();
    StudioDocumentTools.distributeSelection(targets, horizontal: horizontal);
    setState(() {});
    _message(horizontal
        ? 'Distributed ${targets.length} elements horizontally.'
        : 'Distributed ${targets.length} elements vertically.');
  }

  void _moveLayer(int direction) {
    final element = selected;
    if (element == null) return;
    final index = page.elements.indexOf(element);
    final target = (index + direction)
        .clamp(0, page.elements.length - 1)
        .toInt();
    if (target == index) return;
    _checkpoint();
    page.elements.removeAt(index);
    page.elements.insert(target, element);
    setState(() {});
  }

  void _nudgeSelected(double dx, double dy) {
    final targets = selectedElements.where((e) => !e.locked).toList();
    if (targets.isEmpty) return;
    _checkpoint();
    for (final element in targets) {
      element.x = (element.x + dx).clamp(0.0, 1.0 - element.width).toDouble();
      element.y = (element.y + dy).clamp(0.0, 1.0 - element.height).toDouble();
    }
    setState(() {});
  }

  void _alignSelected(String alignment) {
    final element = selected;
    if (element == null || element.locked) return;
    _checkpoint();
    switch (alignment) {
      case 'left':
        element.x = 0.04;
        break;
      case 'center_h':
        element.x = ((1.0 - element.width) / 2).clamp(0.0, 1.0).toDouble();
        break;
      case 'right':
        element.x = (0.96 - element.width).clamp(0.0, 1.0).toDouble();
        break;
      case 'top':
        element.y = 0.04;
        break;
      case 'center_v':
        element.y = ((1.0 - element.height) / 2).clamp(0.0, 1.0).toDouble();
        break;
      case 'bottom':
        element.y = (0.96 - element.height).clamp(0.0, 1.0).toDouble();
        break;
      case 'full_w':
        element.x = 0.06;
        element.width = 0.88;
        break;
      case 'square':
        final sidePt = math.min(
          element.width * page.widthPoints,
          element.height * page.heightPoints,
        );
        element.width = (sidePt / page.widthPoints).clamp(0.04, 0.95);
        element.height = (sidePt / page.heightPoints).clamp(0.04, 0.95);
        element.clampGeometry();
        break;
    }
    setState(() {});
  }

  void _nudgeLeftShortcut() => _nudgeSelected(-0.004, 0);
  void _nudgeRightShortcut() => _nudgeSelected(0.004, 0);
  void _nudgeUpShortcut() => _nudgeSelected(0, -0.004);
  void _nudgeDownShortcut() => _nudgeSelected(0, 0.004);

  double _snap(double value) {
    if (!template.snapToGrid) return value;
    return (value / template.gridStep).round() * template.gridStep;
  }

  Future<void> _editTemplateSettings() async {
    final nameCtrl = TextEditingController(text: template.name);
    final descCtrl = TextEditingController(text: template.description);
    var gridStep = template.gridStep;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Template Settings'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Template Name',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Grid Snap Step: ${(gridStep * 100).toStringAsFixed(1)}%',
                style: const TextStyle(fontSize: 12),
              ),
              Slider(
                value: gridStep.clamp(0.01, 0.1),
                min: 0.01,
                max: 0.10,
                divisions: 18,
                onChanged: (v) => setDialog(() => gridStep = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      _checkpoint();
      if (nameCtrl.text.trim().isNotEmpty) {
        template.name = nameCtrl.text.trim();
      }
      template.description = descCtrl.text.trim();
      template.gridStep = gridStep;
      setState(() {});
    }
    nameCtrl.dispose();
    descCtrl.dispose();
  }

  Future<void> _replacePageBackgroundImage() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
        withData: true,
      );
      if (result == null) return;
      var path = result.files.single.path;
      Uint8List? bytes;
      if (path != null) {
        bytes = await File(path).readAsBytes();
      } else if (result.files.single.bytes != null) {
        bytes = result.files.single.bytes!;
        final tempDir = await store.root;
        path =
            '${tempDir.path}/bg_${DateTime.now().millisecondsSinceEpoch}_${result.files.single.name}';
        await File(path).writeAsBytes(bytes);
      }
      if (path == null || bytes == null) return;
      _checkpoint();
      final rel = await store.importAsset(template, path, folder: 'background');
      page.backgroundType = StudioBackgroundType.image;
      page.backgroundPath = rel;
      page.previewPath = rel;
      page.hideBackground = false;
      page.backgroundOpacity = 1.0;
      setState(() {});
    } catch (e) {
      _message('Set background image failed: $e');
    }
  }

  Future<void> _showPageSizeDialog() async {
    final presets = <String, Size>{
      'A4 Portrait (595×842)': const Size(595.28, 841.89),
      'A4 Landscape (842×595)': const Size(841.89, 595.28),
      'A5 Portrait (420×595)': const Size(419.53, 595.28),
      'A5 Landscape (595×420)': const Size(595.28, 419.53),
      'US Letter (612×792)': const Size(612.0, 792.0),
      'ID Card Vertical (324×504)': const Size(324.0, 504.0),
      'ID Card Horizontal (504×324)': const Size(504.0, 324.0),
      'Square 1:1 (600×600)': const Size(600.0, 600.0),
    };
    final wCtrl = TextEditingController(text: page.widthPoints.toStringAsFixed(1));
    final hCtrl = TextEditingController(text: page.heightPoints.toStringAsFixed(1));

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Page Size & Orientation'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final entry in presets.entries)
                ListTile(
                  dense: true,
                  title: Text(entry.key, style: const TextStyle(fontSize: 13)),
                  onTap: () {
                    _checkpoint();
                    page.widthPoints = entry.value.width;
                    page.heightPoints = entry.value.height;
                    setState(() {});
                    Navigator.pop(ctx);
                  },
                ),
              const Divider(),
              const Text('Custom points (72 pt = 1 inch):', style: TextStyle(fontSize: 11)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: wCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Width pt', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: hCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Height pt', border: OutlineInputBorder(), isDense: true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final w = double.tryParse(wCtrl.text.trim());
              final h = double.tryParse(hCtrl.text.trim());
              if (w != null && h != null && w >= 72 && h >= 72) {
                _checkpoint();
                page.widthPoints = w;
                page.heightPoints = h;
                setState(() {});
              }
              Navigator.pop(ctx);
            },
            child: const Text('Apply Custom'),
          ),
        ],
      ),
    );
    wCtrl.dispose();
    hCtrl.dispose();
  }

  Future<void> _runOcr() async {
    var path = page.previewPath.isNotEmpty
        ? template.resolvePath(page.previewPath)
        : template.resolvePath(page.backgroundPath);
    if (path.isEmpty || !await File(path).exists()) {
      _message('This page has no raster preview available for OCR.');
      return;
    }
    setState(() => busy = true);
    try {
      final text = await StudioOcrService.recognize(path);
      if (!mounted) return;
      final lines = StudioOcrService.usefulLines(text);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Offline OCR — English + বাংলা'),
          content: SizedBox(
            width: double.maxFinite,
            child: lines.isEmpty
                ? const Text(
                    'No readable text was detected. Try a sharper 300 DPI scan.',
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    itemCount: lines.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, i) => ListTile(
                      dense: true,
                      title: Text(lines[i]),
                      trailing: IconButton(
                        tooltip: 'Add as field',
                        icon: const Icon(Icons.add_box_outlined),
                        onPressed: () {
                          _addOcrLine(lines[i], i);
                          Navigator.pop(dialogContext);
                        },
                      ),
                    ),
                  ),
          ),
          actions: [
            TextButton.icon(
              onPressed: lines.isEmpty
                  ? null
                  : () {
                      Clipboard.setData(ClipboardData(text: text));
                      _message('OCR text copied.');
                    },
              icon: const Icon(Icons.copy),
              label: const Text('Copy'),
            ),
            TextButton(
              onPressed: lines.isEmpty
                  ? null
                  : () {
                      _checkpoint();
                      for (var i = 0; i < math.min(12, lines.length); i++) {
                        _addOcrLine(lines[i], i, checkpoint: false);
                      }
                      Navigator.pop(dialogContext);
                    },
              child: const Text('Add first 12 as fields'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } catch (error) {
      _message('OCR failed: $error');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _addOcrLine(String text, int index, {bool checkpoint = true}) {
    if (checkpoint) _checkpoint();
    final e = StudioElement.create(
      StudioElementType.text,
      page.elements.length + 1,
    );
    final englishKey = text
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    e.keyName = englishKey.isEmpty ? 'ocr_field_${index + 1}' : englishKey;
    e.label = text.length > 45 ? '${text.substring(0, 45)}…' : text;
    e.defaultValue = text;
    e.fontFamily = RegExp(r'[\u0980-\u09FF]').hasMatch(text)
        ? 'bengali'
        : 'sans';
    e.x = 0.08;
    e.y = (0.08 + index * 0.065).clamp(0.02, 0.90).toDouble();
    e.width = 0.84;
    e.height = 0.055;
    page.elements.add(e);
    selectedId = e.id;
    setState(() {});
  }

  Future<void> _addImagePage() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
        withData: true,
      );
      if (result == null) return;
      String? path = result.files.single.path;
      Uint8List? bytes;
      if (path != null) {
        bytes = await File(path).readAsBytes();
      } else if (result.files.single.bytes != null) {
        bytes = result.files.single.bytes!;
        final tempDir = await store.root;
        path =
            '${tempDir.path}/temp_img_${DateTime.now().millisecondsSinceEpoch}_${result.files.single.name}';
        await File(path).writeAsBytes(bytes);
      }
      if (path == null || bytes == null) {
        _message('Could not read image. Try again.');
        return;
      }
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        _message('Unsupported image format. Use PNG, JPG, or WEBP.');
        return;
      }
      _checkpoint();
      final relative = await store.importAsset(
        template,
        path,
        folder: 'background',
      );
      final portrait = decoded.height >= decoded.width;
      const longEdge = 841.89;
      final width = portrait
          ? longEdge * decoded.width / decoded.height
          : longEdge;
      final height = portrait
          ? longEdge
          : longEdge * decoded.height / decoded.width;
      template.pages.add(
        StudioPage(
          id: 'page_${template.pages.length + 1}_${DateTime.now().millisecondsSinceEpoch}',
          backgroundType: StudioBackgroundType.image,
          backgroundPath: relative,
          previewPath: relative,
          widthPoints: width,
          heightPoints: height,
        ),
      );
      pageIndex = template.pages.length - 1;
      selectedId = null;
      setState(() {});
    } catch (e) {
      _message('Add image page failed: $e');
    }
  }

  void _addBlankPage() {
    _checkpoint();
    template.pages.add(
      StudioPage(
        id: 'page_${template.pages.length + 1}_${DateTime.now().millisecondsSinceEpoch}',
        backgroundType: StudioBackgroundType.blank,
        widthPoints: page.widthPoints,
        heightPoints: page.heightPoints,
      ),
    );
    pageIndex = template.pages.length - 1;
    selectedId = null;
    setState(() {});
  }

  void _duplicatePage() {
    _checkpoint();
    final copy = page.copy()
      ..id = 'page_${DateTime.now().microsecondsSinceEpoch}';
    template.pages.insert(pageIndex + 1, copy);
    pageIndex = pageIndex + 1;
    selectedId = null;
    setState(() {});
  }

  void _deletePage() {
    if (template.pages.length == 1) {
      _message('A template must contain at least one page.');
      return;
    }
    _checkpoint();
    template.pages.removeAt(pageIndex);
    pageIndex = pageIndex.clamp(0, template.pages.length - 1).toInt();
    selectedId = null;
    setState(() {});
  }

  void _reorderPage(int delta) {
    final target = pageIndex + delta;
    if (target < 0 || target >= template.pages.length) return;
    _checkpoint();
    final moving = template.pages.removeAt(pageIndex);
    template.pages.insert(target, moving);
    pageIndex = target;
    setState(() {});
  }

  Future<void> _smartMakeEditable() async {
    var bgPath = page.backgroundPath.isNotEmpty
        ? template.resolvePath(page.backgroundPath)
        : '';
    var previewPath = page.previewPath.isNotEmpty
        ? template.resolvePath(page.previewPath)
        : bgPath;

    if (bgPath.isEmpty && previewPath.isEmpty) {
      _message('No background PDF/image on this page to make editable.');
      return;
    }

    final usePath = previewPath.isNotEmpty ? previewPath : bgPath;
    if (!await File(usePath).exists() &&
        (bgPath.isEmpty || !await File(bgPath).exists())) {
      _message('Background file not found for smart edit.');
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.auto_fix_high, color: Colors.deepPurple),
            SizedBox(width: 8),
            Text('Perfect Replica Mode'),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Creates a faithful editable replica of your document:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            SizedBox(height: 8),
            Text('• Extracts text at exact top-down coordinates & font size'),
            Text('• Supports both English + বাংলা (Tesseract HOCR + ML Kit)'),
            Text('• Keeps borders, logos & stamps intact'),
            Text('• Covers original PDF text cleanly so edits never double-layer'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Create Replica'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => busy = true);
    try {
      List<OcrEditableBlock> blocks = [];

      if (page.backgroundType == StudioBackgroundType.pdf && bgPath.isNotEmpty) {
        final isScanned = await _isPdfScanned(bgPath);
        if (isScanned && await File(usePath).exists()) {
          blocks = await SmartEditableService.extractFromImage(
            usePath,
            page.widthPoints,
            page.heightPoints,
          );
        } else {
          blocks = await SmartEditableService.extractFromPdf(
            bgPath,
            page.sourcePageIndex,
            page.widthPoints,
            page.heightPoints,
          );
        }
      } else if (await File(usePath).exists()) {
        blocks = await SmartEditableService.extractFromImage(
          usePath,
          page.widthPoints,
          page.heightPoints,
        );
      }

      if (blocks.isEmpty && await File(usePath).exists()) {
        final text = await StudioOcrService.recognize(usePath);
        final lines = StudioOcrService.usefulLines(text);
        for (var i = 0; i < lines.length; i++) {
          final txt = lines[i];
          blocks.add(
            OcrEditableBlock(
              text: txt,
              x: 0.08,
              y: (0.05 + i * 0.052).clamp(0.02, 0.92).toDouble(),
              width: 0.84,
              height: 0.042,
              isBengali: StudioOcrService.hasBengali(txt),
            ),
          );
        }
      }

      if (blocks.isEmpty) {
        _message('No text detected. Try a clearer image or text PDF.');
        return;
      }

      _checkpoint();
      page.elements.clear();
      final newElements = SmartEditableService.blocksToElements(
        blocks,
        pageHeightPoints: page.heightPoints,
      );
      page.elements.addAll(newElements);

      if (page.backgroundType == StudioBackgroundType.image) {
        page.hideBackground = true;
        page.backgroundOpacity = 0.0;
      } else {
        page.hideBackground = false;
        page.hideOriginalText = true;
        page.backgroundOpacity = 1.0;
      }

      setState(() {});
      await _save(notify: false);
      _message(
        'Perfect replica: ${newElements.length} editable fields extracted.',
      );
    } catch (e) {
      _message('Perfect replica failed: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> _isPdfScanned(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      final doc = PdfDocument(inputBytes: bytes);
      final extractor = PdfTextExtractor(doc);
      final text = extractor.extractText(
        startPageIndex: page.sourcePageIndex,
        endPageIndex: page.sourcePageIndex,
      );
      doc.dispose();
      return text.trim().length < 20;
    } catch (_) {
      return true;
    }
  }

  void _toggleHideBackground() {
    _checkpoint();
    page.hideBackground = !page.hideBackground;
    setState(() {});
    _message(
      page.hideBackground
          ? 'Background hidden — only editable fields shown.'
          : 'Background visible again.',
    );
  }

  void _toggleHideOriginalText() {
    _checkpoint();
    page.hideOriginalText = !page.hideOriginalText;
    setState(() {});
    _message(
      page.hideOriginalText
          ? 'Original text masked with clean white boxes.'
          : 'Original text mask disabled.',
    );
  }

  void _showPageSettings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Page Design, Background & Replica Settings',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _showPageSizeDialog();
                          },
                          icon: const Icon(Icons.aspect_ratio, size: 18),
                          label: Text(
                            'Size: ${page.widthPoints.round()}×${page.heightPoints.round()}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _replacePageBackgroundImage();
                          },
                          icon: const Icon(Icons.image_outlined, size: 18),
                          label: const Text('Set BG Image', style: TextStyle(fontSize: 12)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Page Background Color'),
                    subtitle: const Text('Works cleanly on blank/masked pages'),
                    trailing: InkWell(
                      onTap: () async {
                        final picked = await showColorPickerDialog(
                          ctx,
                          initialArgb: page.backgroundColorArgb,
                          title: 'Page Color',
                        );
                        if (picked != null) {
                          _checkpoint();
                          page.backgroundColorArgb = picked;
                          setSheet(() {});
                          setState(() {});
                        }
                      },
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Color(page.backgroundColorArgb),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey),
                        ),
                      ),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Show decorative page border'),
                    value: page.showPageBorder,
                    onChanged: (v) {
                      _checkpoint();
                      page.showPageBorder = v;
                      setSheet(() {});
                      setState(() {});
                    },
                  ),
                  if (page.showPageBorder) ...[
                    Row(
                      children: [
                        const Text('Border color:', style: TextStyle(fontSize: 12)),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: () async {
                            final picked = await showColorPickerDialog(
                              ctx,
                              initialArgb: page.pageBorderColorArgb,
                              title: 'Page Border Color',
                            );
                            if (picked != null) {
                              _checkpoint();
                              page.pageBorderColorArgb = picked;
                              setSheet(() {});
                              setState(() {});
                            }
                          },
                          child: Container(
                            width: 32,
                            height: 28,
                            decoration: BoxDecoration(
                              color: Color(page.pageBorderColorArgb),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.grey),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Slider(
                            value: page.pageBorderWidth.clamp(0.5, 10.0),
                            min: 0.5,
                            max: 10.0,
                            divisions: 19,
                            label: '${page.pageBorderWidth.toStringAsFixed(1)} pt',
                            onChanged: (v) {
                              page.pageBorderWidth = v;
                              dirty = true;
                              setSheet(() {});
                              setState(() {});
                            },
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Border Margin: ${page.pageBorderMargin.toStringAsFixed(0)} pt',
                      style: const TextStyle(fontSize: 11),
                    ),
                    Slider(
                      value: page.pageBorderMargin.clamp(4.0, 60.0),
                      min: 4.0,
                      max: 60.0,
                      divisions: 28,
                      onChanged: (v) {
                        page.pageBorderMargin = v;
                        dirty = true;
                        setSheet(() {});
                        setState(() {});
                      },
                    ),
                  ],
                  const Divider(),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Hide background PDF / image'),
                    subtitle: const Text(
                      'Final PDF renders only your fields & shapes cleanly',
                    ),
                    value: page.hideBackground,
                    onChanged: (v) {
                      _checkpoint();
                      page.hideBackground = v;
                      setSheet(() {});
                      setState(() {});
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Mask original text under fields'),
                    subtitle: const Text(
                      'Covers original PDF text cleanly to avoid double layers',
                    ),
                    value: page.hideOriginalText,
                    onChanged: (v) {
                      _checkpoint();
                      page.hideOriginalText = v;
                      setSheet(() {});
                      setState(() {});
                    },
                  ),
                  Text(
                    'Background opacity: ${(page.backgroundOpacity * 100).toStringAsFixed(0)}%',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  Slider(
                    value: page.backgroundOpacity.clamp(0.0, 1.0),
                    min: 0,
                    max: 1,
                    divisions: 20,
                    onChanged: (v) {
                      page.backgroundOpacity = v;
                      dirty = true;
                      setSheet(() {});
                      setState(() {});
                    },
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Done'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<bool> _confirmLeave() async {
    if (!dirty) return true;
    final answer = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save changes?'),
        content: const Text('Your template has unsaved changes.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'discard'),
            child: const Text('Discard'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'cancel'),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'save'),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (answer == 'save') {
      await _save(notify: false);
      return true;
    }
    return answer == 'discard';
  }

  void _showLayers() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, sheetSetState) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.70,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.layers_outlined),
                  title: Text(
                    'Layers (${page.elements.length})',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text('Topmost item is at the bottom of the list'),
                  trailing: _clipboardElement != null
                      ? TextButton.icon(
                          onPressed: () {
                            _pasteClipboardElement();
                            sheetSetState(() {});
                          },
                          icon: const Icon(Icons.paste, size: 16),
                          label: const Text('Paste'),
                        )
                      : null,
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.builder(
                    itemCount: page.elements.length,
                    itemBuilder: (_, index) {
                      final e = page.elements[index];
                      return ListTile(
                        selected: e.id == selectedId,
                        leading: Icon(_iconFor(e.type)),
                        title: Text(e.label.isEmpty ? e.type.label : e.label),
                        subtitle: Text('${e.keyName} • ${e.type.label}'),
                        onTap: () {
                          selectedId = e.id;
                          setState(() {});
                          sheetSetState(() {});
                        },
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: e.hidden ? 'Show' : 'Hide',
                              icon: Icon(
                                e.hidden ? Icons.visibility_off : Icons.visibility,
                              ),
                              onPressed: () {
                                _checkpoint();
                                e.hidden = !e.hidden;
                                setState(() {});
                                sheetSetState(() {});
                              },
                            ),
                            IconButton(
                              icon: Icon(
                                e.locked ? Icons.lock : Icons.lock_open,
                              ),
                              onPressed: () {
                                _checkpoint();
                                e.locked = !e.locked;
                                setState(() {});
                                sheetSetState(() {});
                              },
                            ),
                            IconButton(
                              tooltip: 'Move down',
                              icon: const Icon(Icons.keyboard_arrow_down),
                              onPressed: index == 0
                                  ? null
                                  : () {
                                      _checkpoint();
                                      page.elements.removeAt(index);
                                      page.elements.insert(index - 1, e);
                                      setState(() {});
                                      sheetSetState(() {});
                                    },
                            ),
                            IconButton(
                              tooltip: 'Move up',
                              icon: const Icon(Icons.keyboard_arrow_up),
                              onPressed: index == page.elements.length - 1
                                  ? null
                                  : () {
                                      _checkpoint();
                                      page.elements.removeAt(index);
                                      page.elements.insert(index + 1, e);
                                      setState(() {});
                                      sheetSetState(() {});
                                    },
                            ),
                            IconButton(
                              tooltip: 'Delete',
                              icon: const Icon(Icons.delete_outline, color: Colors.red),
                              onPressed: () {
                                _checkpoint();
                                page.elements.removeAt(index);
                                if (selectedId == e.id) selectedId = null;
                                setState(() {});
                                sheetSetState(() {});
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  // ------------------------------------------------- document tools (UI)

  Future<void> _openFindReplace() async {
    final searchCtrl = TextEditingController();
    final replaceCtrl = TextEditingController();
    var matchCase = false;
    var includeKeys = true;
    var hits = <DocumentHit>[];

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.find_replace, size: 20),
              SizedBox(width: 8),
              Text('Find & Replace'),
            ],
          ),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: searchCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Find in labels, keys, values & formulas',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (_) => setDialogState(() {
                    hits = StudioDocumentTools.find(
                      template,
                      searchCtrl.text,
                      matchCase: matchCase,
                      includeKeys: includeKeys,
                    );
                  }),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: replaceCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Replace with',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: matchCase,
                  onChanged: (v) => setDialogState(() {
                    matchCase = v;
                    hits = StudioDocumentTools.find(
                      template,
                      searchCtrl.text,
                      matchCase: matchCase,
                      includeKeys: includeKeys,
                    );
                  }),
                  title: const Text('Match case', style: TextStyle(fontSize: 13)),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: includeKeys,
                  onChanged: (v) => setDialogState(() {
                    includeKeys = v;
                    hits = StudioDocumentTools.find(
                      template,
                      searchCtrl.text,
                      matchCase: matchCase,
                      includeKeys: includeKeys,
                    );
                  }),
                  title: const Text('Also rename data keys (CSV columns)',
                      style: TextStyle(fontSize: 13)),
                ),
                const Divider(),
                if (searchCtrl.text.isNotEmpty && hits.isEmpty)
                  const Text('No matches.', style: TextStyle(fontSize: 12))
                else
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${hits.length} matching element(s)',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                if (hits.isNotEmpty)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 160),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final hit in hits.take(50))
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.search, size: 16),
                            title: Text(
                              '${hit.elementLabel}  ·  ${hit.field}',
                              style: const TextStyle(fontSize: 12),
                            ),
                            subtitle: Text(hit.pageLabel,
                                style: const TextStyle(fontSize: 10)),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            FilledButton.icon(
              onPressed: searchCtrl.text.isEmpty
                  ? null
                  : () {
                      _checkpoint();
                      final count = StudioDocumentTools.replaceAll(
                        template,
                        searchCtrl.text,
                        replaceCtrl.text,
                        matchCase: matchCase,
                        includeKeys: includeKeys,
                      );
                      setState(() {});
                      Navigator.pop(ctx);
                      _message(count == 0
                          ? 'Nothing to replace.'
                          : 'Replaced $count field(s) across ${template.pages.length} page(s).');
                    },
              icon: const Icon(Icons.done_all, size: 18),
              label: const Text('Replace all'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openInspector() async {
    var issues = StudioDocumentTools.inspect(template);
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.fact_check_outlined, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  issues.isEmpty
                      ? 'Document check — all clear'
                      : 'Document check — ${issues.length} finding(s)',
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 430,
            child: issues.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Text(
                      'No missing keys, clipped elements, broken images or '
                      'invalid date patterns were found.',
                      style: TextStyle(fontSize: 13),
                    ),
                  )
                : ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 380),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final issue in issues)
                          ListTile(
                            dense: true,
                            leading: Icon(
                              switch (issue.level) {
                                DocumentIssueLevel.error => Icons.error,
                                DocumentIssueLevel.warning => Icons.warning_amber,
                                DocumentIssueLevel.info => Icons.info_outline,
                              },
                              size: 18,
                              color: switch (issue.level) {
                                DocumentIssueLevel.error => Colors.red,
                                DocumentIssueLevel.warning => Colors.orange,
                                DocumentIssueLevel.info => Colors.blueGrey,
                              },
                            ),
                            title: Text(issue.title,
                                style: const TextStyle(fontSize: 12.5)),
                            subtitle: Text(issue.detail,
                                style: const TextStyle(fontSize: 11)),
                            onTap: issue.elementId.isEmpty
                                ? null
                                : () {
                                    Navigator.pop(ctx);
                                    _jumpToElement(issue.pageId, issue.elementId);
                                  },
                          ),
                      ],
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
            if (issues.any((i) => i.autoFixable))
              FilledButton.icon(
                onPressed: () {
                  _checkpoint();
                  final fixed = StudioDocumentTools.autoFix(template);
                  setState(() {});
                  setDialogState(() {
                    issues = StudioDocumentTools.inspect(template);
                  });
                  _message(fixed == 0
                      ? 'Nothing could be repaired automatically.'
                      : 'Repaired $fixed element(s).');
                },
                icon: const Icon(Icons.build_circle_outlined, size: 18),
                label: const Text('Fix automatically'),
              ),
          ],
        ),
      ),
    );
  }

  void _jumpToElement(String pageId, String elementId) {
    final index = template.pages.indexWhere((p) => p.id == pageId);
    setState(() {
      if (index >= 0) pageIndex = index;
      selectedId = elementId;
      _extraSelection.clear();
      cleanPreview = false;
    });
  }

  void _zoomTo(double scale) {
    setState(() => zoomMode = true);
    transformation.value = Matrix4.diagonal3Values(scale, scale, 1.0);
  }

  void _zoomToFit() {
    setState(() => zoomMode = false);
    transformation.value = Matrix4.identity();
  }

  Widget build(BuildContext context) {
    final selectedElement = selected;
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) {
          Navigator.pop(context, true);
        }
      },
      child: CallbackShortcuts(
        // Hardware-keyboard shortcuts for the document editor. They only fire
        // while the canvas has focus, so typing inside a text field is never
        // intercepted.
        bindings: <ShortcutActivator, VoidCallback>{
          const SingleActivator(LogicalKeyboardKey.keyZ, control: true): _undo,
          const SingleActivator(LogicalKeyboardKey.keyZ, meta: true): _undo,
          const SingleActivator(LogicalKeyboardKey.keyZ,
              control: true, shift: true): _redo,
          const SingleActivator(LogicalKeyboardKey.keyZ,
              meta: true, shift: true): _redo,
          const SingleActivator(LogicalKeyboardKey.keyY, control: true): _redo,
          const SingleActivator(LogicalKeyboardKey.keyS, control: true):
              () => _save(),
          const SingleActivator(LogicalKeyboardKey.keyA, control: true):
              _selectAllOnPage,
          const SingleActivator(LogicalKeyboardKey.keyD, control: true):
              _duplicateSelection,
          const SingleActivator(LogicalKeyboardKey.delete): _deleteSelected,
          const SingleActivator(LogicalKeyboardKey.backspace): _deleteSelected,
          const SingleActivator(LogicalKeyboardKey.escape): _clearSelection,
          const SingleActivator(LogicalKeyboardKey.arrowLeft):
              _nudgeLeftShortcut,
          const SingleActivator(LogicalKeyboardKey.arrowRight):
              _nudgeRightShortcut,
          const SingleActivator(LogicalKeyboardKey.arrowUp): _nudgeUpShortcut,
          const SingleActivator(LogicalKeyboardKey.arrowDown):
              _nudgeDownShortcut,
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
        appBar: AppBar(
          title: GestureDetector(
            onTap: _editTemplateSettings,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(template.name, overflow: TextOverflow.ellipsis),
                Text(
                  'Page ${pageIndex + 1}/${template.pages.length} • ${page.widthPoints.round()}×${page.heightPoints.round()}pt',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Undo',
              onPressed: undoStack.isEmpty ? null : _undo,
              icon: const Icon(Icons.undo),
            ),
            IconButton(
              tooltip: 'Redo',
              onPressed: redoStack.isEmpty ? null : _redo,
              icon: const Icon(Icons.redo),
            ),
            IconButton(
              tooltip: cleanPreview ? 'Show design guides' : 'Clean preview',
              onPressed: () => setState(() {
                cleanPreview = !cleanPreview;
                if (cleanPreview) selectedId = null;
              }),
              icon: Icon(
                cleanPreview ? Icons.visibility : Icons.visibility_outlined,
              ),
            ),
            IconButton(
              tooltip: 'Save',
              onPressed: busy ? null : _save,
              icon: const Icon(Icons.save_outlined),
            ),
            PopupMenuButton<String>(
              onSelected: (value) {
                switch (value) {
                  case 'gen_single':
                    _saveAndOpenGenerator(initialTab: 0);
                    break;
                  case 'gen_multi':
                    _saveAndOpenGenerator(initialTab: 1);
                    break;
                  case 'csv_template':
                    showCsvTemplateExportSheet(
                      context,
                      SpreadsheetTemplateService.customTemplateSpec(template),
                    );
                    break;
                  case 'preview_pdf':
                    _preview();
                    break;
                  case 'settings':
                    _editTemplateSettings();
                    break;
                  case 'page_size':
                    _showPageSizeDialog();
                    break;
                  case 'smart_editable':
                    _smartMakeEditable();
                    break;
                  case 'page_settings':
                    _showPageSettings();
                    break;
                  case 'hide_bg':
                    _toggleHideBackground();
                    break;
                  case 'hide_text':
                    _toggleHideOriginalText();
                    break;
                  case 'ocr':
                    _runOcr();
                    break;
                  case 'layers':
                    _showLayers();
                    break;
                  case 'find_replace':
                    _openFindReplace();
                    break;
                  case 'inspector':
                    _openInspector();
                    break;
                  case 'select_all':
                    _selectAllOnPage();
                    break;
                  case 'clear_selection':
                    _clearSelection();
                    break;
                  case 'zoom_fit':
                    _zoomToFit();
                    break;
                  case 'zoom_100':
                    _zoomTo(1.0);
                    break;
                  case 'zoom_200':
                    _zoomTo(2.0);
                    break;
                  case 'paste_el':
                    _pasteClipboardElement();
                    break;
                  case 'duplicate_page':
                    _duplicatePage();
                    break;
                  case 'image_page':
                    _addImagePage();
                    break;
                  case 'blank_page':
                    _addBlankPage();
                    break;
                  case 'delete_page':
                    _deletePage();
                    break;
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'gen_single',
                  child: ListTile(
                    leading: Icon(Icons.description_outlined, color: Colors.indigo),
                    title: Text('Generate Single Document', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
                const PopupMenuItem(
                  value: 'gen_multi',
                  child: ListTile(
                    leading: Icon(Icons.dynamic_feed_outlined, color: Colors.deepPurple),
                    title: Text('Multi / Batch Generate', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
                const PopupMenuItem(
                  value: 'csv_template',
                  child: ListTile(
                    leading: Icon(Icons.table_chart_outlined),
                    title: Text('Download CSV / XLSX Data Template'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'preview_pdf',
                  child: ListTile(
                    leading: Icon(Icons.picture_as_pdf_outlined),
                    title: Text('Preview Vector PDF'),
                  ),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'settings',
                  child: ListTile(
                    leading: Icon(Icons.drive_file_rename_outline),
                    title: Text('Template name & grid settings'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'page_size',
                  child: ListTile(
                    leading: Icon(Icons.aspect_ratio),
                    title: Text('Page size & orientation'),
                  ),
                ),
                PopupMenuItem(
                  value: 'page_settings',
                  child: ListTile(
                    leading: const Icon(Icons.palette_outlined),
                    title: Text(
                      'Page background, color & border ${page.hideBackground ? "(BG Hidden)" : ""}',
                    ),
                  ),
                ),
                const PopupMenuItem(
                  value: 'smart_editable',
                  child: ListTile(
                    leading: Icon(Icons.auto_fix_high, color: Colors.deepPurple),
                    title: Text('Perfect Replica Mode'),
                    subtitle: Text(
                      'Extract bilingual text fields & mask original',
                      style: TextStyle(fontSize: 10),
                    ),
                  ),
                ),
                PopupMenuItem(
                  value: 'hide_bg',
                  child: ListTile(
                    leading: Icon(
                      page.hideBackground
                          ? Icons.visibility_off
                          : Icons.visibility,
                      color: page.hideBackground ? Colors.red : null,
                    ),
                    title: Text(
                      page.hideBackground
                          ? 'Show background again'
                          : 'Hide background picture',
                    ),
                  ),
                ),
                PopupMenuItem(
                  value: 'hide_text',
                  child: ListTile(
                    leading: Icon(
                      page.hideOriginalText
                          ? Icons.text_fields
                          : Icons.layers_clear,
                    ),
                    title: Text(
                      page.hideOriginalText
                          ? 'Show original text'
                          : 'Cover original text with white',
                    ),
                  ),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'ocr',
                  child: ListTile(
                    leading: Icon(Icons.document_scanner),
                    title: Text('OCR this page — add as fields'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'layers',
                  child: ListTile(
                    leading: Icon(Icons.layers),
                    title: Text('Layers'),
                  ),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'find_replace',
                  child: ListTile(
                    leading: Icon(Icons.find_replace),
                    title: Text('Find & Replace'),
                    subtitle: Text(
                      'Search across every page and field',
                      style: TextStyle(fontSize: 10),
                    ),
                  ),
                ),
                const PopupMenuItem(
                  value: 'inspector',
                  child: ListTile(
                    leading: Icon(Icons.fact_check_outlined),
                    title: Text('Document check (inspector)'),
                    subtitle: Text(
                      'Missing keys, clipped box, broken image',
                      style: TextStyle(fontSize: 10),
                    ),
                  ),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'select_all',
                  child: ListTile(
                    leading: Icon(Icons.select_all),
                    title: Text('Select all on this page'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'clear_selection',
                  child: ListTile(
                    leading: Icon(Icons.deselect),
                    title: Text('Clear selection'),
                  ),
                ),
                PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'zoom_fit',
                  child: ListTile(
                    leading: Icon(Icons.fit_screen),
                    title: Text('Zoom: fit page'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'zoom_100',
                  child: ListTile(
                    leading: Icon(Icons.zoom_in),
                    title: Text('Zoom: 100%'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'zoom_200',
                  child: ListTile(
                    leading: Icon(Icons.zoom_in_map),
                    title: Text('Zoom: 200%'),
                  ),
                ),
                if (_clipboardElement != null)
                  const PopupMenuItem(
                    value: 'paste_el',
                    child: ListTile(
                      leading: Icon(Icons.content_paste),
                      title: Text('Paste copied element'),
                    ),
                  ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'duplicate_page',
                  child: ListTile(
                    leading: Icon(Icons.copy_all),
                    title: Text('Duplicate current page'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'image_page',
                  child: ListTile(
                    leading: Icon(Icons.add_photo_alternate),
                    title: Text('Add image page'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'blank_page',
                  child: ListTile(
                    leading: Icon(Icons.note_add_outlined),
                    title: Text('Add blank page'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'delete_page',
                  child: ListTile(
                    leading: Icon(Icons.delete_outline),
                    title: Text('Delete current page'),
                  ),
                ),
              ],
            ),
          ],
          bottom: busy
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(2),
                  child: LinearProgressIndicator(minHeight: 2),
                )
              : null,
        ),
        body: Column(
          children: [
            if ((page.elements.isEmpty ||
                    (page.elements.length < 3 &&
                        page.backgroundPath.isNotEmpty)) &&
                page.backgroundType != StudioBackgroundType.blank)
              Material(
                color: Colors.deepPurple.shade50,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.auto_fix_high,
                        color: Colors.deepPurple,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Perfect Replica Mode',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: Colors.deepPurple,
                              ),
                            ),
                            Text(
                              'Auto-extract Bangla + English fields from imported PDF/image',
                              style: TextStyle(fontSize: 10),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: busy ? null : _smartMakeEditable,
                        icon: const Icon(Icons.auto_awesome, size: 16),
                        label: const Text(
                          'Replica',
                          style: TextStyle(fontSize: 11),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.deepPurple,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Material(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: SizedBox(
                height: 44,
                child: Row(
                  children: [
                    IconButton(
                      onPressed: pageIndex == 0
                          ? null
                          : () => setState(() {
                              pageIndex--;
                              selectedId = null;
                            }),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: template.pages.length,
                        itemBuilder: (_, i) => Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 3,
                            vertical: 5,
                          ),
                          child: ChoiceChip(
                            label: Text('P${i + 1}'),
                            selected: i == pageIndex,
                            onSelected: (_) => setState(() {
                              pageIndex = i;
                              selectedId = null;
                            }),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: pageIndex == template.pages.length - 1
                          ? null
                          : () => setState(() {
                              pageIndex++;
                              selectedId = null;
                            }),
                      icon: const Icon(Icons.chevron_right),
                    ),
                    IconButton(
                      tooltip: 'Page Settings',
                      onPressed: _showPageSettings,
                      icon: const Icon(Icons.tune, size: 19),
                    ),
                    IconButton(
                      tooltip: 'Move page left',
                      onPressed: pageIndex == 0 ? null : () => _reorderPage(-1),
                      icon: const Icon(Icons.swap_horiz, size: 19),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(child: _canvas()),
            if (selectedElement != null && !cleanPreview)
              Material(
                elevation: 4,
                color: Theme.of(context).colorScheme.surface,
                child: SizedBox(
                  height: 50,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Quick edit value',
                          onPressed: _quickEditSelected,
                          icon: const Icon(Icons.edit_note),
                        ),
                        IconButton(
                          tooltip: 'All properties',
                          onPressed: () => _openProperties(selectedElement),
                          icon: const Icon(Icons.tune),
                        ),
                        PopupMenuButton<String>(
                          tooltip: selectionCount > 1
                              ? 'Align selection'
                              : 'Align to page',
                          icon: const Icon(Icons.align_horizontal_center),
                          onSelected: selectionCount > 1
                              ? _alignElementSelection
                              : _alignSelected,
                          itemBuilder: (_) => selectionCount > 1
                              ? const [
                                  PopupMenuItem(
                                      value: 'left', child: Text('Align Left Edges')),
                                  PopupMenuItem(
                                      value: 'center',
                                      child: Text('Align Centres')),
                                  PopupMenuItem(
                                      value: 'right', child: Text('Align Right Edges')),
                                  PopupMenuDivider(),
                                  PopupMenuItem(
                                      value: 'top', child: Text('Align Top Edges')),
                                  PopupMenuItem(
                                      value: 'middle',
                                      child: Text('Align Middles')),
                                  PopupMenuItem(
                                      value: 'bottom',
                                      child: Text('Align Bottom Edges')),
                                ]
                              : const [
                                  PopupMenuItem(value: 'left', child: Text('Align Left')),
                                  PopupMenuItem(value: 'center_h', child: Text('Center Horizontally')),
                                  PopupMenuItem(value: 'right', child: Text('Align Right')),
                                  PopupMenuDivider(),
                                  PopupMenuItem(value: 'top', child: Text('Align Top')),
                                  PopupMenuItem(value: 'center_v', child: Text('Center Vertically')),
                                  PopupMenuItem(value: 'bottom', child: Text('Align Bottom')),
                                  PopupMenuDivider(),
                                  PopupMenuItem(value: 'full_w', child: Text('Fit Full Width')),
                                  PopupMenuItem(value: 'square', child: Text('Make Square (1:1)')),
                                ],
                        ),
                        IconButton(
                          tooltip: 'Nudge left',
                          onPressed: () => _nudgeSelected(-0.004, 0),
                          icon: const Icon(Icons.arrow_left),
                        ),
                        IconButton(
                          tooltip: 'Nudge right',
                          onPressed: () => _nudgeSelected(0.004, 0),
                          icon: const Icon(Icons.arrow_right),
                        ),
                        IconButton(
                          tooltip: 'Nudge up',
                          onPressed: () => _nudgeSelected(0, -0.004),
                          icon: const Icon(Icons.arrow_drop_up),
                        ),
                        IconButton(
                          tooltip: 'Nudge down',
                          onPressed: () => _nudgeSelected(0, 0.004),
                          icon: const Icon(Icons.arrow_drop_down),
                        ),
                        IconButton(
                          tooltip: selectionCount > 1
                              ? 'Duplicate selection'
                              : 'Duplicate',
                          onPressed: _duplicateSelection,
                          icon: const Icon(Icons.copy),
                        ),
                        if (selectionCount > 2)
                          PopupMenuButton<bool>(
                            tooltip: 'Distribute evenly',
                            icon: const Icon(Icons.straighten),
                            onSelected: (horizontal) =>
                                _distributeSelection(horizontal: horizontal),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: true,
                                child: Text('Distribute horizontally'),
                              ),
                              PopupMenuItem(
                                value: false,
                                child: Text('Distribute vertically'),
                              ),
                            ],
                          ),
                        IconButton(
                          tooltip: 'Copy element (for pasting on any page)',
                          onPressed: _copyElementToClipboard,
                          icon: const Icon(Icons.content_copy, size: 19),
                        ),
                        IconButton(
                          tooltip: 'Copy style',
                          onPressed: _copyStyleFromSelected,
                          icon: const Icon(Icons.format_paint, size: 19),
                        ),
                        if (_copiedStyle != null)
                          IconButton(
                            tooltip: 'Paste style',
                            onPressed: _pasteStyleToSelected,
                            icon: const Icon(Icons.style, color: Colors.deepPurple),
                          ),
                        IconButton(
                          tooltip: 'Send backward',
                          onPressed: () => _moveLayer(-1),
                          icon: const Icon(Icons.flip_to_back),
                        ),
                        IconButton(
                          tooltip: 'Bring forward',
                          onPressed: () => _moveLayer(1),
                          icon: const Icon(Icons.flip_to_front),
                        ),
                        IconButton(
                          tooltip: selectedElement.locked
                              ? 'Unlock'
                              : (selectionCount > 1
                                  ? 'Lock selection'
                                  : 'Lock'),
                          onPressed: () =>
                              _setSelectionLocked(!selectedElement.locked),
                          icon: Icon(
                            selectedElement.locked
                                ? Icons.lock
                                : Icons.lock_open,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Delete',
                          onPressed: _deleteSelected,
                          icon: const Icon(
                            Icons.delete_outline,
                            color: Colors.red,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Material(
              color: Theme.of(context).colorScheme.surfaceContainer,
              child: SafeArea(
                top: false,
                child: SizedBox(
                  height: 58,
                  child: Row(
                    children: [
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: _addElement,
                        icon: const Icon(Icons.add),
                        label: const Text('Element'),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Layers',
                        onPressed: _showLayers,
                        icon: const Icon(Icons.layers_outlined),
                      ),
                      IconButton(
                        tooltip: 'Find & Replace',
                        onPressed: _openFindReplace,
                        icon: const Icon(Icons.find_replace),
                      ),
                      IconButton(
                        tooltip: 'Document check',
                        onPressed: _openInspector,
                        icon: const Icon(Icons.fact_check_outlined),
                      ),
                      IconButton(
                        tooltip: 'Grid',
                        onPressed: () => setState(() => showGrid = !showGrid),
                        icon: Icon(showGrid ? Icons.grid_on : Icons.grid_off),
                      ),
                      IconButton(
                        tooltip: 'Snap',
                        onPressed: () => setState(
                          () => template.snapToGrid = !template.snapToGrid,
                        ),
                        icon: Icon(
                          template.snapToGrid
                              ? Icons.grid_4x4
                              : Icons.grid_goldenratio,
                        ),
                      ),
                      IconButton(
                        tooltip: zoomMode ? 'Edit mode' : 'Zoom/pan mode',
                        onPressed: () => setState(() {
                          zoomMode = !zoomMode;
                          transformation.value = Matrix4.identity();
                        }),
                        icon: Icon(zoomMode ? Icons.edit : Icons.zoom_in),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'OCR',
                        onPressed: busy ? null : _runOcr,
                        icon: const Icon(Icons.text_snippet_outlined),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilledButton.tonalIcon(
                          onPressed: busy
                              ? null
                              : () => _saveAndOpenGenerator(initialTab: 0),
                          icon: const Icon(Icons.play_arrow, size: 18),
                          label: const Text('Generate'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
        ),
      ),
    );
  }

  Widget _canvas() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = math.min(
          (constraints.maxWidth - 24) / page.widthPoints,
          (constraints.maxHeight - 24) / page.heightPoints,
        );
        final width = page.widthPoints * scale;
        final height = page.heightPoints * scale;
        final canvas = _pageCanvas(width, height);
        if (!zoomMode) {
          return Container(
            color: const Color(0xFFCDD1D6),
            alignment: Alignment.center,
            child: canvas,
          );
        }
        return Container(
          color: const Color(0xFFCDD1D6),
          child: InteractiveViewer(
            transformationController: transformation,
            minScale: 0.5,
            maxScale: 6,
            boundaryMargin: const EdgeInsets.all(500),
            child: Center(child: canvas),
          ),
        );
      },
    );
  }

  Widget _pageCanvas(double width, double height) {
    final preview = page.previewPath.isNotEmpty
        ? template.resolvePath(page.previewPath)
        : (page.backgroundType == StudioBackgroundType.image
            ? template.resolvePath(page.backgroundPath)
            : '');
    final showBg = !page.hideBackground && page.backgroundOpacity > 0.01;
    final canvasScale = width / page.widthPoints;

    return GestureDetector(
      onTap: zoomMode ? null : _clearSelection,
      child: Container(
        width: width,
        height: height,
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: Color(page.backgroundColorArgb),
          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 8)],
        ),
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            if (showBg && preview.isNotEmpty && File(preview).existsSync())
              Positioned.fill(
                child: Opacity(
                  opacity: page.backgroundOpacity.clamp(0.0, 1.0),
                  child: Image.file(
                    File(preview),
                    fit: BoxFit.contain,
                    alignment: Alignment.center,
                  ),
                ),
              ),
            if (showBg &&
                preview.isEmpty &&
                page.backgroundType == StudioBackgroundType.pdf)
              Center(
                child: Opacity(
                  opacity: page.backgroundOpacity.clamp(0.0, 1.0),
                  child: const Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.picture_as_pdf, size: 46, color: Colors.red),
                      Text(
                        'Vector PDF background\nPreview unavailable',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            if (page.showPageBorder && page.pageBorderWidth > 0)
              Positioned.fill(
                child: IgnorePointer(
                  child: Padding(
                    padding: EdgeInsets.all(
                      page.pageBorderMargin.clamp(2.0, 100.0) * canvasScale,
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: Color(page.pageBorderColorArgb),
                          width: math.max(0.5, page.pageBorderWidth * canvasScale),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (showBg && page.hideOriginalText)
              for (final element in page.elements)
                if (element.type.isTextLike)
                  Positioned(
                    left: math.max(0.0, element.x * width - 4.0 * canvasScale),
                    top: math.max(0.0, element.y * height - 4.0 * canvasScale),
                    width: element.width * width + 8.0 * canvasScale,
                    height: element.height * height + 8.0 * canvasScale,
                    child: const ColoredBox(color: Colors.white),
                  ),
            if (showGrid && !cleanPreview)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _GridPainter(
                      step: template.gridStep,
                      highlightCenterH: _snapCenterH,
                      highlightCenterV: _snapCenterV,
                    ),
                  ),
                ),
              ),
            for (final element in page.elements)
              if (!cleanPreview || !element.hidden)
                _elementWidget(element, width, height),
          ],
        ),
      ),
    );
  }

  Widget _elementWidget(
    StudioElement e,
    double canvasWidth,
    double canvasHeight,
  ) {
    final isSelected = !cleanPreview && _isSelected(e.id);
    final isPrimary =
        !cleanPreview && e.id == selectedId && selectionCount <= 1;
    final left = e.x * canvasWidth;
    final top = e.y * canvasHeight;
    final width = e.width * canvasWidth;
    final height = e.height * canvasHeight;
    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: Transform.rotate(
        angle: e.rotation * math.pi / 180,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: zoomMode || cleanPreview
              ? null
              : () {
                  if (_isSelected(e.id) && selectionCount > 1) return;
                  setState(() {
                    selectedId = e.id;
                    _extraSelection.clear();
                  });
                },
          onLongPress: zoomMode || cleanPreview || e.locked
              ? null
              : () => _toggleInSelection(e),
          onDoubleTap:
              zoomMode || cleanPreview ? null : () => _openProperties(e),
          onPanStart: zoomMode || cleanPreview || e.locked
              ? null
              : (_) {
                  _checkpoint();
                  if (!_isSelected(e.id)) {
                    selectedId = e.id;
                    _extraSelection.clear();
                  }
                  _dragAccum = Offset.zero;
                  _dragOrigins
                    ..clear()
                    ..addEntries(
                      selectedElements
                          .where((el) => !el.locked)
                          .map((el) => MapEntry(el.id, Offset(el.x, el.y))),
                    );
                  setState(() {});
                },
          onPanUpdate: zoomMode || cleanPreview || e.locked
              ? null
              : (details) {
                  if (_dragOrigins.isEmpty) {
                    _dragOrigins[e.id] = Offset(e.x, e.y);
                  }
                  _dragAccum += Offset(
                    details.delta.dx / canvasWidth,
                    details.delta.dy / canvasHeight,
                  );
                  var snapH = false;
                  var snapV = false;
                  // Every selected box follows the pointer rigidly, so a
                  // multi-selection keeps its internal spacing while dragging.
                  for (final element in selectedElements) {
                    if (element.locked) continue;
                    final origin =
                        _dragOrigins[element.id] ?? Offset(element.x, element.y);
                    var nx = _snap(origin.dx + _dragAccum.dx);
                    var ny = _snap(origin.dy + _dragAccum.dy);
                    if ((nx + element.width / 2 - 0.5).abs() < 0.012) {
                      nx = 0.5 - element.width / 2;
                      snapH = true;
                    }
                    if ((ny + element.height / 2 - 0.5).abs() < 0.012) {
                      ny = 0.5 - element.height / 2;
                      snapV = true;
                    }
                    element.x =
                        nx.clamp(0.0, 1.0 - element.width).toDouble();
                    element.y =
                        ny.clamp(0.0, 1.0 - element.height).toDouble();
                  }
                  _snapCenterH = snapH;
                  _snapCenterV = snapV;
                  setState(() {});
                },
          onPanEnd: zoomMode || cleanPreview
              ? null
              : (_) {
                  _dragOrigins.clear();
                  _dragAccum = Offset.zero;
                  if (_snapCenterH || _snapCenterV) {
                    setState(() {
                      _snapCenterH = false;
                      _snapCenterV = false;
                    });
                  }
                },
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.blue.withValues(alpha: 0.06)
                        : Colors.transparent,
                    border: Border.all(
                      color: isSelected
                          ? Colors.blue
                          : (!cleanPreview && e.locked
                              ? Colors.orange.withValues(alpha: 0.8)
                              : Colors.transparent),
                      width: isSelected ? 1.5 : 1,
                    ),
                  ),
                  child: Opacity(
                    opacity: e.opacity,
                    child: _elementPreview(e, canvasWidth),
                  ),
                ),
              ),
              if (isPrimary && !e.locked && !zoomMode) ...[
                // Top-left handle
                _resizeHandle(
                  left: -7,
                  top: -7,
                  onUpdate: (dx, dy) {
                    final oldRight = e.x + e.width;
                    final oldBottom = e.y + e.height;
                    final newX = _snap(e.x + dx / canvasWidth)
                        .clamp(0.0, oldRight - 0.02)
                        .toDouble();
                    final newY = _snap(e.y + dy / canvasHeight)
                        .clamp(0.0, oldBottom - 0.01)
                        .toDouble();
                    e.x = newX;
                    e.y = newY;
                    e.width = (oldRight - newX).clamp(0.02, 1.0);
                    e.height = (oldBottom - newY).clamp(0.01, 1.0);
                    setState(() {});
                  },
                ),
                // Top-right handle
                _resizeHandle(
                  right: -7,
                  top: -7,
                  onUpdate: (dx, dy) {
                    final oldBottom = e.y + e.height;
                    final newY = _snap(e.y + dy / canvasHeight)
                        .clamp(0.0, oldBottom - 0.01)
                        .toDouble();
                    e.width = _snap(e.width + dx / canvasWidth)
                        .clamp(0.02, 1.0 - e.x)
                        .toDouble();
                    e.y = newY;
                    e.height = (oldBottom - newY).clamp(0.01, 1.0);
                    setState(() {});
                  },
                ),
                // Bottom-left handle
                _resizeHandle(
                  left: -7,
                  bottom: -7,
                  onUpdate: (dx, dy) {
                    final oldRight = e.x + e.width;
                    final newX = _snap(e.x + dx / canvasWidth)
                        .clamp(0.0, oldRight - 0.02)
                        .toDouble();
                    e.x = newX;
                    e.width = (oldRight - newX).clamp(0.02, 1.0);
                    e.height = _snap(e.height + dy / canvasHeight)
                        .clamp(0.01, 1.0 - e.y)
                        .toDouble();
                    setState(() {});
                  },
                ),
                // Bottom-right handle
                _resizeHandle(
                  right: -7,
                  bottom: -7,
                  onUpdate: (dx, dy) {
                    e.width = _snap(e.width + dx / canvasWidth)
                        .clamp(0.02, 1.0 - e.x)
                        .toDouble();
                    e.height = _snap(e.height + dy / canvasHeight)
                        .clamp(0.01, 1.0 - e.y)
                        .toDouble();
                    setState(() {});
                  },
                ),
              ],
              if (!cleanPreview && e.locked)
                const Positioned(
                  right: 2,
                  top: 2,
                  child: Icon(Icons.lock, size: 12, color: Colors.orange),
                ),
              if (!cleanPreview && e.hidden)
                const Positioned(
                  left: 2,
                  top: 2,
                  child: Icon(
                    Icons.visibility_off,
                    size: 12,
                    color: Colors.red,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _resizeHandle({
    double? left,
    double? right,
    double? top,
    double? bottom,
    required void Function(double dx, double dy) onUpdate,
  }) {
    return Positioned(
      left: left,
      right: right,
      top: top,
      bottom: bottom,
      child: GestureDetector(
        onPanStart: (_) => _checkpoint(),
        onPanUpdate: (d) => onUpdate(d.delta.dx, d.delta.dy),
        child: Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: Colors.blue,
            border: Border.all(color: Colors.white, width: 2),
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }

  String _resolveFontFamily(StudioElement e, String text) {
    final hasBengali = RegExp(r'[\u0980-\u09FF]').hasMatch(text);
    if (hasBengali && e.fontFamily != 'custom') return 'NotoSansBengali';
    if (e.fontFamily == 'custom' && e.fontPath.isNotEmpty) {
      final loaded = _customFontFamilyMap[e.fontPath];
      if (loaded != null) return loaded;
      _loadCustomFont(e);
      if (hasBengali) return 'NotoSansBengali';
      return 'NotoSans';
    }
    return switch (e.fontFamily) {
      'serif' => 'NotoSerif',
      'bengali' => 'NotoSansBengali',
      'calligraphy' => 'RGENCalligraphy',
      _ => 'NotoSans',
    };
  }

  Widget _elementPreview(StudioElement e, double canvasWidth) {
    final scale = canvasWidth / page.widthPoints;
    final boxBorder = e.borderWidth > 0
        ? Border.all(
            color: Color(e.borderColorArgb),
            width: math.max(0.5, e.borderWidth * scale),
          )
        : null;
    final boxRadius = e.borderRadius > 0
        ? BorderRadius.circular(e.borderRadius * scale)
        : null;

    if (e.type.isTextLike) {
      final previewValue = e.resolveValue(
        const {},
        pageNumber: pageIndex + 1,
        pageCount: template.pages.length,
      );
      final displayText = previewValue.isEmpty ? e.label : previewValue;
      final fontFamily = _resolveFontFamily(e, displayText);
      final hAlign = switch (e.alignment) {
        StudioTextAlignment.left => -1.0,
        StudioTextAlignment.center => 0.0,
        StudioTextAlignment.right => 1.0,
        StudioTextAlignment.justify => 0.0,
      };
      final vAlign = switch (e.verticalAlignment) {
        StudioVerticalAlignment.top => -1.0,
        StudioVerticalAlignment.middle => 0.0,
        StudioVerticalAlignment.bottom => 1.0,
      };
      return Container(
        padding: EdgeInsets.all(e.padding * scale),
        decoration: BoxDecoration(
          color: Color(e.fillColorArgb),
          border: boxBorder,
          borderRadius: boxRadius,
        ),
        child: Align(
          alignment: Alignment(hAlign, vAlign),
          child: Text(
            displayText,
            maxLines: e.type == StudioElementType.multilineText ? null : 1,
            overflow: TextOverflow.clip,
            textAlign: switch (e.alignment) {
              StudioTextAlignment.left => TextAlign.left,
              StudioTextAlignment.center => TextAlign.center,
              StudioTextAlignment.right => TextAlign.right,
              StudioTextAlignment.justify => TextAlign.justify,
            },
            style: TextStyle(
              fontFamily: fontFamily,
              color: Color(e.colorArgb),
              fontSize: math.max(4, e.fontSize * scale),
              height: e.lineHeight,
              letterSpacing: e.letterSpacing * scale,
              fontWeight: e.bold ? FontWeight.bold : FontWeight.normal,
              fontStyle: e.italic ? FontStyle.italic : FontStyle.normal,
              decoration: e.underline ? TextDecoration.underline : null,
            ),
          ),
        ),
      );
    }
    if (e.type.isImageLike) {
      final path = e.assetPath.isEmpty ? '' : template.resolvePath(e.assetPath);
      final fit = switch (e.imageFit) {
        StudioImageFit.contain => BoxFit.contain,
        StudioImageFit.cover => BoxFit.cover,
        StudioImageFit.fill => BoxFit.fill,
      };
      Widget content;
      if (path.isNotEmpty && File(path).existsSync()) {
        content = Image.file(
          File(path),
          fit: fit,
          errorBuilder: (_, __, ___) => const Icon(Icons.broken_image),
        );
      } else {
        content = Center(child: Icon(_iconFor(e.type), color: Colors.blueGrey));
      }
      if (e.circularClip) {
        content = ClipOval(child: content);
      } else if (e.borderRadius > 0) {
        content = ClipRRect(
          borderRadius: BorderRadius.circular(e.borderRadius * scale),
          child: content,
        );
      }
      return Container(
        padding: EdgeInsets.all(e.padding * scale),
        decoration: BoxDecoration(
          color: Color(e.fillColorArgb),
          border: boxBorder,
          shape: e.circularClip ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: e.circularClip ? null : boxRadius,
        ),
        child: content,
      );
    }
    if (e.type == StudioElementType.checkbox) {
      final checked = {
        '1',
        'true',
        'yes',
        'x',
      }.contains(e.defaultValue.toLowerCase());
      return Center(
        child: AspectRatio(
          aspectRatio: 1,
          child: Container(
            decoration: BoxDecoration(
              color: Color(e.fillColorArgb),
              border: Border.all(
                color: Color(e.borderColorArgb),
                width: math.max(1, e.borderWidth * scale),
              ),
              borderRadius: boxRadius,
            ),
            child: checked
                ? switch (e.checkboxStyle) {
                    StudioCheckboxStyle.tick =>
                      Icon(Icons.check, color: Color(e.colorArgb), size: 16),
                    StudioCheckboxStyle.cross =>
                      Icon(Icons.close, color: Color(e.colorArgb), size: 16),
                    StudioCheckboxStyle.solid => Container(
                        margin: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: Color(e.colorArgb),
                          borderRadius: e.borderRadius > 0
                              ? BorderRadius.circular(e.borderRadius * scale * 0.5)
                              : null,
                        ),
                      ),
                  }
                : null,
          ),
        ),
      );
    }
    if (e.type == StudioElementType.qrCode ||
        e.type == StudioElementType.barcode) {
      final value = e.resolveValue(
        const {},
        pageNumber: pageIndex + 1,
        pageCount: template.pages.length,
      );
      return CustomPaint(
        painter: _LiveBarcodePainter(
          data: value.isEmpty ? 'RGEN' : value,
          isQr: e.type == StudioElementType.qrCode,
          barcodeType: e.barcodeType,
          showText: e.showBarcodeText,
          color: Color(e.colorArgb),
        ),
        child: const SizedBox.expand(),
      );
    }
    if (e.type == StudioElementType.line) {
      return CustomPaint(
        painter: _DashedShapePainter(
          isLine: true,
          isEllipse: false,
          strokeColor: Color(e.borderColorArgb),
          fillColor: Colors.transparent,
          strokeWidth: math.max(1, e.borderWidth * scale),
          dashed: e.dashed,
          radius: 0,
        ),
        child: const SizedBox.expand(),
      );
    }
    if (e.dashed) {
      return CustomPaint(
        painter: _DashedShapePainter(
          isLine: false,
          isEllipse: e.type == StudioElementType.ellipse,
          strokeColor: Color(e.borderColorArgb),
          fillColor: Color(e.fillColorArgb),
          strokeWidth: math.max(0.5, e.borderWidth * scale),
          dashed: true,
          radius: e.borderRadius * scale,
        ),
        child: const SizedBox.expand(),
      );
    }
    return Container(
      decoration: BoxDecoration(
        shape: e.type == StudioElementType.ellipse
            ? BoxShape.circle
            : BoxShape.rectangle,
        color: Color(e.fillColorArgb),
        border: boxBorder,
        borderRadius: e.type == StudioElementType.ellipse ? null : boxRadius,
      ),
    );
  }
}

class _LiveBarcodePainter extends CustomPainter {
  final String data;
  final bool isQr;
  final StudioBarcodeType barcodeType;
  final bool showText;
  final Color color;

  const _LiveBarcodePainter({
    required this.data,
    required this.isQr,
    required this.barcodeType,
    required this.showText,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 2 || size.height <= 2 || data.trim().isEmpty) return;
    try {
      final bgPaint = Paint()..color = Colors.white;
      canvas.drawRect(Offset.zero & size, bgPaint);

      final textH =
          (!isQr && showText && barcodeType != StudioBarcodeType.dataMatrix)
              ? math.min(14.0, size.height * 0.25)
              : 0.0;
      final codeH = math.max(4.0, size.height - textH);

      final bc = isQr
          ? Barcode.qrCode()
          : CustomPdfService.barcodeFor(barcodeType);
      final recipe = bc.make(
        data,
        width: size.width,
        height: codeH,
      );
      final barPaint = Paint()..color = color;
      for (final op in recipe) {
        if (op is BarcodeBar && op.black) {
          canvas.drawRect(
            Rect.fromLTWH(op.left, op.top, op.width, op.height),
            barPaint,
          );
        }
      }

      if (textH > 0) {
        final tp = TextPainter(
          text: TextSpan(
            text: data,
            style: TextStyle(color: color, fontSize: math.max(6, textH * 0.78)),
          ),
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout(maxWidth: size.width);
        tp.paint(
          canvas,
          Offset((size.width - tp.width) / 2, size.height - textH),
        );
      }
    } catch (_) {
      final errPaint = Paint()
        ..color = Colors.red
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      canvas.drawRect(Offset.zero & size, errPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _LiveBarcodePainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.isQr != isQr ||
      oldDelegate.barcodeType != barcodeType ||
      oldDelegate.showText != showText ||
      oldDelegate.color != color;
}

class _DashedShapePainter extends CustomPainter {
  final bool isLine;
  final bool isEllipse;
  final Color strokeColor;
  final Color fillColor;
  final double strokeWidth;
  final bool dashed;
  final double radius;

  const _DashedShapePainter({
    required this.isLine,
    required this.isEllipse,
    required this.strokeColor,
    required this.fillColor,
    required this.strokeWidth,
    required this.dashed,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (isLine) {
      final paint = Paint()
        ..color = strokeColor
        ..strokeWidth = strokeWidth;
      final y = size.height / 2;
      if (!dashed) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
        return;
      }
      const dash = 6.0;
      const gap = 4.0;
      var x = 0.0;
      while (x < size.width) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + dash, size.width), y),
          paint,
        );
        x += dash + gap;
      }
      return;
    }

    final rect = Offset.zero & size;
    if (fillColor.a > 0) {
      final fillPaint = Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill;
      if (isEllipse) {
        canvas.drawOval(rect, fillPaint);
      } else if (radius > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(radius)),
          fillPaint,
        );
      } else {
        canvas.drawRect(rect, fillPaint);
      }
    }

    if (strokeWidth > 0) {
      final strokePaint = Paint()
        ..color = strokeColor
        ..strokeWidth = strokeWidth
        ..style = PaintingStyle.stroke;
      final path = Path();
      if (isEllipse) {
        path.addOval(rect);
      } else if (radius > 0) {
        path.addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
      } else {
        path.addRect(rect);
      }
      if (!dashed) {
        canvas.drawPath(path, strokePaint);
      } else {
        for (final metric in path.computeMetrics()) {
          var dist = 0.0;
          while (dist < metric.length) {
            final end = math.min(dist + 6.0, metric.length);
            canvas.drawPath(metric.extractPath(dist, end), strokePaint);
            dist += 10.0;
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedShapePainter oldDelegate) => true;
}

class _PickerSelection {
  final StudioElementType? type;
  final String? blockId;

  const _PickerSelection.type(this.type) : blockId = null;
  const _PickerSelection.block(this.blockId) : type = null;
}

class _ElementPicker extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Add Element',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                childAspectRatio: 1.25,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: StudioElementType.values.length,
              itemBuilder: (_, i) {
                final type = StudioElementType.values[i];
                return Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => Navigator.pop(
                      context,
                      _PickerSelection.type(type),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _iconFor(type),
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            type.label,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 14),
            const Text(
              'Ready-Made Layout Blocks',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.view_headline, size: 18),
                  label: const Text('Institute Header + Divider'),
                  onPressed: () => Navigator.pop(
                    context,
                    const _PickerSelection.block('header_block'),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(Icons.draw_outlined, size: 18),
                  label: const Text('Signature + Line + Label'),
                  onPressed: () => Navigator.pop(
                    context,
                    const _PickerSelection.block('signature_block'),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(Icons.portrait_outlined, size: 18),
                  label: const Text('Framed Photo Box'),
                  onPressed: () => Navigator.pop(
                    context,
                    const _PickerSelection.block('photo_frame'),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(Icons.border_outer, size: 18),
                  label: const Text('Add Page Border'),
                  onPressed: () => Navigator.pop(
                    context,
                    const _PickerSelection.block('page_frame'),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(Icons.web_asset, size: 18),
                  label: const Text('Footer + Page Numbers'),
                  onPressed: () => Navigator.pop(
                    context,
                    const _PickerSelection.block('footer_block'),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(Icons.pin_outlined, size: 18),
                  label: const Text('Page Number Only'),
                  onPressed: () => Navigator.pop(
                    context,
                    const _PickerSelection.block('page_number_block'),
                  ),
                ),
                ActionChip(
                  avatar: const Icon(Icons.event_outlined, size: 18),
                  label: const Text('Date Line (auto today)'),
                  onPressed: () => Navigator.pop(
                    context,
                    const _PickerSelection.block('date_line_block'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

IconData _iconFor(StudioElementType type) => switch (type) {
  StudioElementType.text => Icons.text_fields,
  StudioElementType.multilineText => Icons.notes,
  StudioElementType.date => Icons.calendar_today,
  StudioElementType.serial => Icons.numbers,
  StudioElementType.image => Icons.image_outlined,
  StudioElementType.photo => Icons.person_outline,
  StudioElementType.signature => Icons.draw_outlined,
  StudioElementType.checkbox => Icons.check_box_outlined,
  StudioElementType.qrCode => Icons.qr_code_2,
  StudioElementType.barcode => Icons.view_week,
  StudioElementType.line => Icons.horizontal_rule,
  StudioElementType.rectangle => Icons.rectangle_outlined,
  StudioElementType.ellipse => Icons.circle_outlined,
};

class _GridPainter extends CustomPainter {
  final double step;
  final bool highlightCenterH;
  final bool highlightCenterV;

  const _GridPainter({
    required this.step,
    this.highlightCenterH = false,
    this.highlightCenterV = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.blueGrey.withValues(alpha: 0.20)
      ..strokeWidth = 0.5;
    final xStep = math.max(8.0, size.width * step);
    final yStep = math.max(8.0, size.height * step);
    for (double x = xStep; x < size.width; x += xStep) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = yStep; y < size.height; y += yStep) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    final guideH = Paint()
      ..color = highlightCenterH
          ? Colors.pinkAccent
          : Colors.cyan.withValues(alpha: 0.32)
      ..strokeWidth = highlightCenterH ? 1.5 : 0.8;
    final guideV = Paint()
      ..color = highlightCenterV
          ? Colors.pinkAccent
          : Colors.cyan.withValues(alpha: 0.32)
      ..strokeWidth = highlightCenterV ? 1.5 : 0.8;
    canvas.drawLine(
      Offset(size.width / 2, 0),
      Offset(size.width / 2, size.height),
      guideH,
    );
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      guideV,
    );
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) =>
      oldDelegate.step != step ||
      oldDelegate.highlightCenterH != highlightCenterH ||
      oldDelegate.highlightCenterV != highlightCenterV;
}
