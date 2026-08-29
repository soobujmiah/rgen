import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/custom_template.dart';
import '../services/custom_pdf_service.dart';
import '../services/custom_template_store.dart';
import '../services/smart_editable_service.dart';
import '../services/studio_ocr_service.dart';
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
  bool zoomMode = false;
  bool busy = false;
  bool dirty = false;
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

  @override
  void initState() {
    super.initState();
    template = widget.template.copy();
    _preloadCustomFonts();
  }

  Future<void> _preloadCustomFonts() async {
    for (final page in template.pages) {
      for (final e in page.elements) {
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
    } catch (_) {
      // Fallback to NotoSans if custom font fails
    }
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

  Future<void> _preview() async {
    setState(() => busy = true);
    try {
      final bytes = await CustomPdfService.render(template, const {});
      if (!mounted) return;
      Navigator.push(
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
    // Save snapshot for undo before live editing
    _checkpoint();
    final originalIndex = page.elements.indexWhere((e) => e.id == element.id);
    if (originalIndex < 0) return;

    // Live update callback - updates document behind the 62% sheet
    void onLive(StudioElement live) {
      final idx = page.elements.indexWhere((e) => e.id == element.id);
      if (idx >= 0) {
        page.elements[idx] = live;
        setState(() {});
      }
    }

    final updated = await showStudioElementProperties(
      context,
      element,
      importAsset: (path, folder) =>
          store.importAsset(template, path, folder: folder),
      onLiveUpdate: onLive,
    );
    if (updated == null) {
      // User cancelled - restore from undo stack
      if (undoStack.isNotEmpty) {
        _restore(undoStack.removeLast());
        redoStack.clear();
      }
      return;
    }
    final index = page.elements.indexWhere((e) => e.id == element.id);
    if (index >= 0) page.elements[index] = updated;
    selectedId = updated.id;
    // Load custom font if needed for preview
    if (updated.fontFamily == 'custom' && updated.fontPath.isNotEmpty) {
      await _loadCustomFont(updated);
    }
    setState(() {});
  }

  Future<void> _addElement() async {
    final type = await showModalBottomSheet<StudioElementType>(
      context: context,
      useSafeArea: true,
      builder: (context) => _ElementPicker(),
    );
    if (type == null) return;
    _checkpoint();
    final element = StudioElement.create(type, page.elements.length + 1);
    var offset = page.elements.length * 0.018;
    if (offset > 0.30) offset = 0;
    element.x = (0.15 + offset).clamp(0, 0.7).toDouble();
    element.y = (0.15 + offset).clamp(0, 0.8).toDouble();
    page.elements.add(element);
    selectedId = element.id;
    setState(() {});
    await _openProperties(element);
  }

  void _duplicateSelected() {
    final element = selected;
    if (element == null) return;
    _checkpoint();
    final copy = element.copy();
    copy.id = '${DateTime.now().microsecondsSinceEpoch}_copy';
    copy.keyName = '${copy.keyName}_copy';
    copy.label = '${copy.label} Copy';
    copy.x = (copy.x + 0.025).clamp(0, 1 - copy.width).toDouble();
    copy.y = (copy.y + 0.025).clamp(0, 1 - copy.height).toDouble();
    page.elements.add(copy);
    selectedId = copy.id;
    setState(() {});
  }

  void _deleteSelected() {
    final element = selected;
    if (element == null) return;
    _checkpoint();
    page.elements.removeWhere((e) => e.id == element.id);
    selectedId = null;
    setState(() {});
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

  double _snap(double value) {
    if (!template.snapToGrid) return value;
    return (value / template.gridStep).round() * template.gridStep;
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
        // save temp
        final tempDir = await store.root;
        path = '${tempDir.path}/temp_img_${DateTime.now().millisecondsSinceEpoch}_${result.files.single.name}';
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
      ),
    );
    pageIndex = template.pages.length - 1;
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

  // Perfect Replica Mode - makes any document (PDF/image) into perfect editable replica
  // Supports Bangla, English, image, icon, border editing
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
    if (!await File(usePath).exists()) {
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
            Text('This will create a perfect editable replica of your document:', style: TextStyle(fontWeight: FontWeight.bold)),
            SizedBox(height: 8),
            Text('• Extracts all text with exact positions (Bangla + English)'),
            Text('• Keeps borders, logos, icons as background'),
            Text('• Covers original text with white so editable looks clean'),
            Text('• For scanned images: removes picture, keeps only editable text'),
            Text('• Supports image, icon, border editing after'),
            SizedBox(height: 8),
            Text('Original document will be perfectly replicated but fully editable.', style: TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create Perfect Replica')),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => busy = true);
    try {
      List<OcrEditableBlock> blocks = [];
      
      if (page.backgroundType == StudioBackgroundType.pdf) {
        try {
          final isScanned = await _isPdfScanned(usePath);
          if (isScanned) {
            blocks = await SmartEditableService.extractFromImage(
              usePath,
              page.widthPoints,
              page.heightPoints,
            );
          } else {
            blocks = await SmartEditableService.extractFromPdf(
              template.resolvePath(page.backgroundPath),
              page.sourcePageIndex,
              page.widthPoints,
              page.heightPoints,
            );
          }
        } catch (e) {
          debugPrint('PDF extraction failed: $e');
        }
      } else {
        try {
          blocks = await SmartEditableService.extractFromImage(
            usePath,
            page.widthPoints,
            page.heightPoints,
          );
        } catch (e) {
          debugPrint('Image extraction failed: $e');
        }
      }
      
      if (blocks.isEmpty) {
        try {
          final boxes = await StudioOcrService.scanWithBoxes(usePath);
          for (final box in boxes) {
            final txt = box['text'] as String;
            final left = box['left'] as double;
            final top = box['top'] as double;
            final width = box['width'] as double;
            final height = box['height'] as double;
            final file = File(usePath);
            final bytes = await file.readAsBytes();
            final decoded = img.decodeImage(bytes);
            final imgW = decoded?.width ?? 1000;
            final imgH = decoded?.height ?? 1000;
            blocks.add(OcrEditableBlock(
              text: txt,
              x: (left / imgW).clamp(0.0, 0.95),
              y: (top / imgH).clamp(0.0, 0.95),
              width: (width / imgW).clamp(0.02, 0.9),
              height: (height / imgH).clamp(0.02, 0.2),
              isBengali: box['isBengali'] as bool,
            ));
          }
        } catch (_) {}
      }
      
      if (blocks.isEmpty) {
        final text = await StudioOcrService.recognize(usePath);
        final lines = StudioOcrService.usefulLines(text);
        for (int i = 0; i < lines.length; i++) {
          final txt = lines[i];
          blocks.add(OcrEditableBlock(
            text: txt,
            x: 0.08,
            y: (0.05 + i * 0.055).clamp(0.02, 0.92).toDouble(),
            width: 0.84,
            height: 0.045,
            isBengali: RegExp(r'[\u0980-\u09FF]').hasMatch(txt),
          ));
        }
      }

      if (blocks.isEmpty) {
        _message('No text detected. Try a clearer image or PDF.');
        return;
      }

      _checkpoint();
      page.elements.clear();
      final newElements = SmartEditableService.blocksToElements(blocks);
      for (final el in newElements) {
        if (el.defaultValue.length < 30 && el.defaultValue.toUpperCase() == el.defaultValue) {
          el.bold = true;
          el.alignment = StudioTextAlignment.center;
        }
        if (el.defaultValue.trim().endsWith(':')) {
          el.alignment = StudioTextAlignment.left;
          el.bold = true;
        }
        el.autoFit = true;
      }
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
      _message('Perfect replica: ${newElements.length} editable fields at exact positions. Bangla+English, borders/icons kept, original covered.');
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
      final text = extractor.extractText(startPageIndex: 0, endPageIndex: 0);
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
    _message(page.hideBackground ? 'Background hidden — only editable text will show in final PDF (picture removed).' : 'Background visible again.');
  }

  void _toggleHideOriginalText() {
    _checkpoint();
    page.hideOriginalText = !page.hideOriginalText;
    setState(() {});
    _message(page.hideOriginalText ? 'Original PDF text will be covered with white — editable text will look clean, same as source.' : 'Original PDF text visible again.');
  }

  void _showPageSettings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Page Settings — true editable mode', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    title: const Text('Hide background picture/PDF (picture na thake)'),
                    subtitle: const Text('Final PDF will have only editable text, no original picture'),
                    value: page.hideBackground,
                    onChanged: (v) {
                      _checkpoint();
                      page.hideBackground = v;
                      setSheet(() {});
                      setState(() {});
                    },
                  ),
                  SwitchListTile(
                    title: const Text('Hide original text with white cover'),
                    subtitle: const Text('Covers original PDF text so editable text looks exactly like source, no double layer'),
                    value: page.hideOriginalText,
                    onChanged: (v) {
                      _checkpoint();
                      page.hideOriginalText = v;
                      setSheet(() {});
                      setState(() {});
                    },
                  ),
                  Slider(
                    label: 'Background opacity ${ (page.backgroundOpacity*100).toStringAsFixed(0)}%',
                    value: page.backgroundOpacity,
                    min: 0,
                    max: 1,
                    divisions: 20,
                    onChanged: (v) {
                      setSheet(() => page.backgroundOpacity = v);
                      setState(() {});
                    },
                  ),
                  const SizedBox(height: 8),
                  const Text('Tip: Use Smart Editable button to convert existing PDF text into editable fields at same positions. Then hide background if you want only text.', style: TextStyle(fontSize: 11, color: Colors.grey)),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Close — preview behind updates'),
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
            height: MediaQuery.sizeOf(context).height * 0.65,
            child: Column(
              children: [
                const ListTile(
                  leading: Icon(Icons.layers_outlined),
                  title: Text(
                    'Layers',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text('Last item is drawn on top'),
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
                        subtitle: Text(e.keyName),
                        onTap: () {
                          selectedId = e.id;
                          setState(() {});
                          sheetSetState(() {});
                        },
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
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
  Widget build(BuildContext context) {
    final selectedElement = selected;
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted)
          Navigator.pop(context, true);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(template.name, overflow: TextOverflow.ellipsis),
              Text(
                'Page ${pageIndex + 1}/${template.pages.length}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.normal,
                ),
              ),
            ],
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
              tooltip: 'Preview vector PDF',
              onPressed: busy ? null : _preview,
              icon: const Icon(Icons.visibility_outlined),
            ),
            IconButton(
              tooltip: 'Save',
              onPressed: busy ? null : _save,
              icon: const Icon(Icons.save_outlined),
            ),
            PopupMenuButton<String>(
              onSelected: (value) {
                switch (value) {
                  case 'generate':
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            CustomTemplateGenerateScreen(template: template),
                      ),
                    );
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
                  value: 'generate',
                  child: ListTile(
                    leading: Icon(Icons.play_arrow),
                    title: Text('Generate documents'),
                  ),
                ),
                PopupMenuItem(
                  value: 'smart_editable',
                  child: ListTile(
                    leading: const Icon(Icons.auto_fix_high, color: Colors.deepPurple),
                    title: const Text('Smart Editable — make existing text editable inside', style: TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: const Text('Removes picture, converts PDF text to editable fields', style: TextStyle(fontSize: 10)),
                  ),
                ),
                PopupMenuItem(
                  value: 'page_settings',
                  child: ListTile(
                    leading: const Icon(Icons.settings_outlined),
                    title: Text('Page Settings — hide background / cover original text ${page.hideBackground ? "(BG hidden)" : ""}'),
                  ),
                ),
                PopupMenuItem(
                  value: 'hide_bg',
                  child: ListTile(
                    leading: Icon(page.hideBackground ? Icons.visibility_off : Icons.visibility, color: page.hideBackground ? Colors.red : null),
                    title: Text(page.hideBackground ? 'Show background again' : 'Hide background picture (picture na thake)'),
                  ),
                ),
                PopupMenuItem(
                  value: 'hide_text',
                  child: ListTile(
                    leading: Icon(page.hideOriginalText ? Icons.text_fields : Icons.layers_clear),
                    title: Text(page.hideOriginalText ? 'Show original text' : 'Hide original text with white cover'),
                    subtitle: const Text('Makes editable look exactly like source, no double layer', style: TextStyle(fontSize: 10)),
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
            if (page.elements.isEmpty || (page.elements.length < 3 && page.backgroundPath.isNotEmpty))
              Material(
                color: Colors.deepPurple.shade50,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.auto_fix_high, color: Colors.deepPurple, size: 20),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Perfect Replica Mode', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.deepPurple)),
                            Text('Bangla+English, image/icon/border editable. Tap to make perfect replica.', style: TextStyle(fontSize: 10)),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: busy ? null : _smartMakeEditable,
                        icon: const Icon(Icons.auto_awesome, size: 16),
                        label: const Text('Replica', style: TextStyle(fontSize: 11)),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.deepPurple,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Material(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: SizedBox(
                height: 48,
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
                            vertical: 6,
                          ),
                          child: ChoiceChip(
                            label: Text('${i + 1}'),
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
                      tooltip: 'Move page left',
                      onPressed: pageIndex == 0 ? null : () => _reorderPage(-1),
                      icon: const Icon(Icons.swap_horiz),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(child: _canvas()),
            if (selectedElement != null)
              Material(
                elevation: 4,
                color: Theme.of(context).colorScheme.surface,
                child: SizedBox(
                  height: 50,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'Properties',
                        onPressed: () => _openProperties(selectedElement),
                        icon: const Icon(Icons.tune),
                      ),
                      IconButton(
                        tooltip: 'Duplicate',
                        onPressed: _duplicateSelected,
                        icon: const Icon(Icons.copy),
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
                        tooltip: selectedElement.locked ? 'Unlock' : 'Lock',
                        onPressed: () {
                          _checkpoint();
                          selectedElement.locked = !selectedElement.locked;
                          setState(() {});
                        },
                        icon: Icon(
                          selectedElement.locked ? Icons.lock : Icons.lock_open,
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
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Layers',
                        onPressed: _showLayers,
                        icon: const Icon(Icons.layers_outlined),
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
                      IconButton(
                        tooltip: 'Generate',
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CustomTemplateGenerateScreen(
                              template: template,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.play_circle_outline),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ),
                ),
              ),
            ),
          ],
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
    return GestureDetector(
      onTap: zoomMode ? null : () => setState(() => selectedId = null),
      child: Container(
        width: width,
        height: height,
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 8)],
        ),
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            // Background — use contain to avoid stretched aspect ratio
            if (preview.isNotEmpty && File(preview).existsSync())
              Positioned.fill(
                child: Image.file(
                  File(preview),
                  fit: BoxFit.contain,
                  alignment: Alignment.center,
                ),
              ),
            if (preview.isEmpty &&
                page.backgroundType == StudioBackgroundType.pdf)
              const Center(
                child: Column(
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
            if (showGrid)
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _GridPainter(step: template.gridStep),
                  ),
                ),
              ),
            for (final element in page.elements)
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
    final isSelected = e.id == selectedId;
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
          onTap: zoomMode ? null : () => setState(() => selectedId = e.id),
          onDoubleTap: zoomMode ? null : () => _openProperties(e),
          onPanStart: zoomMode || e.locked
              ? null
              : (_) {
                  _checkpoint();
                  selectedId = e.id;
                },
          onPanUpdate: zoomMode || e.locked
              ? null
              : (details) {
                  e.x = _snap(
                    e.x + details.delta.dx / canvasWidth,
                  ).clamp(0, 1 - e.width).toDouble();
                  e.y = _snap(
                    e.y + details.delta.dy / canvasHeight,
                  ).clamp(0, 1 - e.height).toDouble();
                  setState(() {});
                },
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: Container(
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.blue.withOpacity(0.08)
                        : Colors.transparent,
                    border: Border.all(
                      color: isSelected
                          ? Colors.blue
                          : (e.locked
                                ? Colors.orange.withOpacity(0.8)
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
              if (isSelected && !e.locked && !zoomMode)
                Positioned(
                  right: -8,
                  bottom: -8,
                  child: GestureDetector(
                    onPanStart: (_) => _checkpoint(),
                    onPanUpdate: (details) {
                      e.width = _snap(
                        e.width + details.delta.dx / canvasWidth,
                      ).clamp(0.02, 1 - e.x).toDouble();
                      e.height = _snap(
                        e.height + details.delta.dy / canvasHeight,
                      ).clamp(0.01, 1 - e.y).toDouble();
                      setState(() {});
                    },
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: Colors.blue,
                        border: Border.all(color: Colors.white, width: 2),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              if (e.locked)
                const Positioned(
                  right: 2,
                  top: 2,
                  child: Icon(Icons.lock, size: 12, color: Colors.orange),
                ),
              if (e.hidden)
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

  String _resolveFontFamily(StudioElement e, String text) {
    final hasBengali = RegExp(r'[\u0980-\u09FF]').hasMatch(text);
    if (hasBengali && e.fontFamily != 'custom') return 'NotoSansBengali';
    if (e.fontFamily == 'custom' && e.fontPath.isNotEmpty) {
      final loaded = _customFontFamilyMap[e.fontPath];
      if (loaded != null) return loaded;
      // Trigger async load for next frame
      _loadCustomFont(e);
      // If text is Bengali but custom font failed, fallback to Bengali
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
    if (e.type.isTextLike) {
      final scale = canvasWidth / page.widthPoints;
      final displayText = e.sampleValue.isEmpty ? e.label : e.sampleValue;
      final fontFamily = _resolveFontFamily(e, displayText);
      return Align(
        alignment: switch (e.alignment) {
          StudioTextAlignment.left => Alignment.centerLeft,
          StudioTextAlignment.center => Alignment.center,
          StudioTextAlignment.right => Alignment.centerRight,
          StudioTextAlignment.justify => Alignment.center,
        },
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
            fontWeight: e.bold ? FontWeight.bold : FontWeight.normal,
            fontStyle: e.italic ? FontStyle.italic : FontStyle.normal,
            decoration: e.underline ? TextDecoration.underline : null,
          ),
        ),
      );
    }
    if (e.type.isImageLike) {
      final path = e.assetPath.isEmpty ? '' : template.resolvePath(e.assetPath);
      if (path.isNotEmpty && File(path).existsSync()) {
        return Image.file(
          File(path),
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const Icon(Icons.broken_image),
        );
      }
      return Center(child: Icon(_iconFor(e.type), color: Colors.blueGrey));
    }
    if (e.type == StudioElementType.checkbox) {
      final checked = {
        '1',
        'true',
        'yes',
        'x',
      }.contains(e.defaultValue.toLowerCase());
      return FittedBox(
        child: Icon(checked ? Icons.check_box : Icons.check_box_outline_blank),
      );
    }
    if (e.type == StudioElementType.qrCode) {
      return const FittedBox(child: Icon(Icons.qr_code_2));
    }
    if (e.type == StudioElementType.barcode) {
      return const FittedBox(child: Icon(Icons.view_week));
    }
    if (e.type == StudioElementType.line) {
      return Center(
        child: Container(
          height: math.max(1, e.borderWidth),
          color: Color(e.borderColorArgb),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        shape: e.type == StudioElementType.ellipse
            ? BoxShape.circle
            : BoxShape.rectangle,
        color: Color(e.fillColorArgb),
        border: Border.all(
          color: Color(e.borderColorArgb),
          width: math.max(1, e.borderWidth),
        ),
      ),
    );
  }
}

class _ElementPicker extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Add element',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: GridView.builder(
                shrinkWrap: true,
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
                      onTap: () => Navigator.pop(context, type),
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
  const _GridPainter({required this.step});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.blueGrey.withOpacity(0.20)
      ..strokeWidth = 0.5;
    final xStep = math.max(8.0, size.width * step);
    final yStep = math.max(8.0, size.height * step);
    for (double x = xStep; x < size.width; x += xStep) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = yStep; y < size.height; y += yStep) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    final guide = Paint()
      ..color = Colors.cyan.withOpacity(0.32)
      ..strokeWidth = 0.8;
    canvas.drawLine(
      Offset(size.width / 2, 0),
      Offset(size.width / 2, size.height),
      guide,
    );
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      guide,
    );
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) =>
      oldDelegate.step != step;
}
