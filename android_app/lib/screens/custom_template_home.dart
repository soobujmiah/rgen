import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../models/custom_template.dart';
import '../services/custom_template_store.dart';
import 'custom_template_editor.dart';
import 'custom_template_generate.dart';

class CustomTemplateHomeScreen extends StatefulWidget {
  const CustomTemplateHomeScreen({super.key});

  @override
  State<CustomTemplateHomeScreen> createState() =>
      _CustomTemplateHomeScreenState();
}

class _CustomTemplateHomeScreenState extends State<CustomTemplateHomeScreen> {
  final store = CustomTemplateStore();
  List<CustomTemplate> templates = [];
  bool loading = true;
  bool busy = false;
  String status = '';

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() => loading = true);
    try {
      final list = await store.list();
      if (mounted) setState(() => templates = list);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<String?> _askName(String initial, String title) async {
    final controller = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Template name',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  Future<void> _newBlank() async {
    final nameCtrl = TextEditingController(text: 'Custom Document');
    final wCtrl = TextEditingController(text: '595.3');
    final hCtrl = TextEditingController(text: '841.9');
    var selectedPreset = 'A4 Portrait';
    final presets = <String, Size>{
      'A4 Portrait': const Size(595.28, 841.89),
      'A4 Landscape': const Size(841.89, 595.28),
      'A5 Portrait': const Size(419.53, 595.28),
      'ID Card Vertical': const Size(324.0, 504.0),
      'ID Card Horizontal': const Size(504.0, 324.0),
      'US Letter': const Size(612.0, 792.0),
      'Square 1:1': const Size(600.0, 600.0),
    };

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('New Custom Template'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Template Name',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedPreset,
                  decoration: const InputDecoration(
                    labelText: 'Page Size',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    for (final k in presets.keys)
                      DropdownMenuItem(value: k, child: Text(k)),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    final sz = presets[v]!;
                    setDialog(() {
                      selectedPreset = v;
                      wCtrl.text = sz.width.toStringAsFixed(1);
                      hCtrl.text = sz.height.toStringAsFixed(1);
                    });
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: wCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Width (pt)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: hCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Height (pt)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create & Edit'),
            ),
          ],
        ),
      ),
    );

    if (ok != true || nameCtrl.text.trim().isEmpty) {
      nameCtrl.dispose();
      wCtrl.dispose();
      hCtrl.dispose();
      return;
    }

    final width = (double.tryParse(wCtrl.text.trim()) ?? 595.28).clamp(72.0, 2000.0);
    final height = (double.tryParse(hCtrl.text.trim()) ?? 841.89).clamp(72.0, 2000.0);
    final t = await store.createBlank(
      name: nameCtrl.text.trim(),
      widthPoints: width,
      heightPoints: height,
    );
    nameCtrl.dispose();
    wCtrl.dispose();
    hCtrl.dispose();
    await _openEditor(t);
  }

  Future<void> _importPdf() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        withData: true,
      );
      if (result == null) return;

      String? path = result.files.single.path;
      if (path == null && result.files.single.bytes != null) {
        final tempDir = await getTemporaryDirectory();
        path =
            '${tempDir.path}/picked_${DateTime.now().millisecondsSinceEpoch}_${result.files.single.name}';
        await File(path).writeAsBytes(result.files.single.bytes!);
      }
      if (path == null) {
        _message('Could not access PDF file. Try picking from Downloads.');
        return;
      }

      final fallback = result.files.single.name.replaceAll(
        RegExp(r'\.pdf$', caseSensitive: false),
        '',
      );
      if (!mounted) return;
      final name = await _askName(fallback, 'Import PDF Template');
      if (name == null || name.isEmpty) return;

      setState(() {
        busy = true;
        status = 'Importing PDF & rendering preview...';
      });
      final created = await store.createFromPdf(path, name: name);
      if (!mounted) return;
      await _openEditor(created);
    } catch (error) {
      _message('PDF import failed: $error');
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          status = '';
        });
      }
    }
  }

  Future<void> _importImage() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'bmp'],
        withData: true,
      );
      if (result == null) return;

      String? path = result.files.single.path;
      if (path == null && result.files.single.bytes != null) {
        final tempDir = await getTemporaryDirectory();
        path =
            '${tempDir.path}/picked_${DateTime.now().millisecondsSinceEpoch}_${result.files.single.name}';
        await File(path).writeAsBytes(result.files.single.bytes!);
      }
      if (path == null) {
        _message('Could not access image file. Try picking from Downloads.');
        return;
      }

      final bytes = await File(path).readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        _message('Unsupported image file. Choose PNG, JPG, or WEBP.');
        return;
      }
      final fallback = result.files.single.name.replaceAll(
        RegExp(r'\.[^.]+$'),
        '',
      );
      if (!mounted) return;
      final name = await _askName(fallback, 'Import Image Template');
      if (name == null || name.isEmpty) return;

      setState(() {
        busy = true;
        status = 'Importing image...';
      });
      final created = await store.createFromImage(path, name: name);
      if (!mounted) return;
      await _openEditor(created);
    } catch (error) {
      _message('Image import failed: $error');
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          status = '';
        });
      }
    }
  }

  Future<void> _importRgenZip() async {
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.any);
      final path = result?.files.single.path;
      if (path == null) return;
      setState(() {
        busy = true;
        status = 'Importing .rgen template package...';
      });
      final imported = await store.importRgen(path);
      await _reload();
      _message('Imported "${imported.name}".');
    } catch (error) {
      _message('Package import failed: $error');
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          status = '';
        });
      }
    }
  }

  Future<void> _openStarterPreset(_StarterPreset preset) async {
    setState(() {
      busy = true;
      status = 'Creating ${preset.title} template…';
    });
    try {
      final t = await store.createBlank(
        name: preset.title,
        widthPoints: preset.widthPoints,
        heightPoints: preset.heightPoints,
      );
      t.description = preset.subtitle;
      t.pages.first.elements.addAll(preset.buildElements());
      await store.save(t);
      if (!mounted) return;
      await _openEditor(t);
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          status = '';
        });
      }
    }
  }

  Future<void> _openEditor(CustomTemplate template) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomTemplateEditorScreen(template: template),
      ),
    );
    await _reload();
  }

  Future<void> _openGenerate(CustomTemplate template, {int tab = 0}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomTemplateGenerateScreen(
          template: template,
          initialTabIndex: tab,
        ),
      ),
    );
    await _reload();
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Custom Template Studio'),
        actions: [
          IconButton(
            tooltip: 'Import .rgen package',
            onPressed: busy ? null : _importRgenZip,
            icon: const Icon(Icons.folder_zip_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          if (busy) const LinearProgressIndicator(minHeight: 3),
          if (status.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(status, style: const TextStyle(fontSize: 12)),
            ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _reload,
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        _createCard(context),
                        const SizedBox(height: 16),
                        const Text(
                          'Starter Presets (Tap to customize & generate)',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 112,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _starterPresets.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 10),
                            itemBuilder: (_, i) {
                              final p = _starterPresets[i];
                              return SizedBox(
                                width: 175,
                                child: Card(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: busy
                                        ? null
                                        : () => _openStarterPreset(p),
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Icon(
                                            p.icon,
                                            color: p.accent,
                                            size: 24,
                                          ),
                                          const Spacer(),
                                          Text(
                                            p.title,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          Text(
                                            p.subtitle,
                                            style: const TextStyle(
                                              fontSize: 10,
                                              color: Colors.grey,
                                            ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Text(
                              'Saved Templates (${templates.length})',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const Spacer(),
                            IconButton(
                              onPressed: _reload,
                              icon: const Icon(Icons.refresh),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        if (templates.isEmpty)
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.design_services_outlined,
                                    size: 46,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  ),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'No custom templates yet. Pick a starter preset, import any PDF/image, or create a blank template.',
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        for (final t in templates) _templateTile(t),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _createCard(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Create or Import Any Template',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            const Text(
              'Build ID cards, certificates, forms or receipts from PDF/images or blank pages, then generate Single or Multi (Bulk) documents directly.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: busy ? null : _importPdf,
                    icon: const Icon(Icons.picture_as_pdf_outlined),
                    label: const Text('PDF'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: busy ? null : _importImage,
                    icon: const Icon(Icons.image_outlined),
                    label: const Text('Image'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : _newBlank,
                    icon: const Icon(Icons.note_add_outlined),
                    label: const Text('Blank'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _templateTile(CustomTemplate t) {
    final preview = t.pages.isEmpty ? '' : t.pages.first.previewPath;
    final previewFile = preview.isEmpty ? null : File(t.resolvePath(preview));
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            ListTile(
              leading: previewFile != null && previewFile.existsSync()
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.file(
                        previewFile,
                        width: 48,
                        height: 62,
                        fit: BoxFit.cover,
                      ),
                    )
                  : const CircleAvatar(
                      child: Icon(Icons.description_outlined),
                    ),
              title: Text(
                t.name,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                '${t.pages.length} page(s) • ${t.dataFields.length} dynamic field(s)',
              ),
              trailing: PopupMenuButton<String>(
                onSelected: (action) async {
                  if (action == 'edit') {
                    await _openEditor(t);
                  } else if (action == 'single') {
                    await _openGenerate(t, tab: 0);
                  } else if (action == 'multi') {
                    await _openGenerate(t, tab: 1);
                  } else if (action == 'duplicate') {
                    await store.duplicate(t);
                    await _reload();
                  } else if (action == 'export') {
                    final out = await store.exportRgen(t);
                    _message('Saved .rgen package: ${out.path}');
                  } else if (action == 'delete') {
                    await store.delete(t);
                    await _reload();
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit layout')),
                  PopupMenuItem(value: 'single', child: Text('Generate Single')),
                  PopupMenuItem(value: 'multi', child: Text('Multi / Batch Generate')),
                  PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                  PopupMenuItem(value: 'export', child: Text('Export .rgen package')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
              onTap: () => _openEditor(t),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _openEditor(t),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Edit', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () => _openGenerate(t, tab: 0),
                      icon: const Icon(Icons.description_outlined, size: 16),
                      label: const Text('Single', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _openGenerate(t, tab: 1),
                      icon: const Icon(Icons.dynamic_feed_outlined, size: 16),
                      label: const Text('Multi', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StarterPreset {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final double widthPoints;
  final double heightPoints;
  final List<StudioElement> Function() buildElements;

  const _StarterPreset({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.widthPoints,
    required this.heightPoints,
    required this.buildElements,
  });
}

final List<_StarterPreset> _starterPresets = [
  _StarterPreset(
    title: 'Student ID Card',
    subtitle: 'Portrait badge with photo, QR & serial',
    icon: Icons.badge_outlined,
    accent: Colors.indigo,
    widthPoints: 324.0,
    heightPoints: 504.0,
    buildElements: () {
      final now = DateTime.now().microsecondsSinceEpoch;
      return [
        StudioElement(
          id: '${now}_bg',
          type: StudioElementType.rectangle,
          keyName: 'header_band',
          label: 'Header Band',
          x: 0.0,
          y: 0.0,
          width: 1.0,
          height: 0.22,
          fillColorArgb: 0xFF1E3A8A,
          borderColorArgb: 0xFF1E3A8A,
          borderWidth: 0,
        ),
        StudioElement(
          id: '${now}_inst',
          type: StudioElementType.text,
          keyName: 'institution',
          label: 'Institution',
          defaultValue: 'INSTITUTE OF TECHNOLOGY',
          x: 0.06,
          y: 0.06,
          width: 0.88,
          height: 0.10,
          colorArgb: 0xFFFFFFFF,
          fontSize: 13,
          bold: true,
          alignment: StudioTextAlignment.center,
        ),
        StudioElement(
          id: '${now}_photo',
          type: StudioElementType.photo,
          keyName: 'photo',
          label: 'Student Photo',
          x: 0.30,
          y: 0.25,
          width: 0.40,
          height: 0.24,
          circularClip: true,
          borderWidth: 2,
          borderColorArgb: 0xFF1E3A8A,
        ),
        StudioElement(
          id: '${now}_name',
          type: StudioElementType.text,
          keyName: 'student_name',
          label: 'Student Name',
          defaultValue: 'Ahsan Habib',
          x: 0.08,
          y: 0.52,
          width: 0.84,
          height: 0.07,
          fontSize: 15,
          bold: true,
          colorArgb: 0xFF111827,
          alignment: StudioTextAlignment.center,
        ),
        StudioElement(
          id: '${now}_dept',
          type: StudioElementType.text,
          keyName: 'department',
          label: 'Department',
          defaultValue: 'Computer Technology',
          x: 0.08,
          y: 0.59,
          width: 0.84,
          height: 0.05,
          fontSize: 11,
          colorArgb: 0xFF475569,
          alignment: StudioTextAlignment.center,
        ),
        StudioElement(
          id: '${now}_id',
          type: StudioElementType.serial,
          keyName: 'id_number',
          label: 'ID Number',
          serialPrefix: 'ID-',
          serialDigits: 5,
          serialStart: 20261,
          x: 0.12,
          y: 0.67,
          width: 0.76,
          height: 0.055,
          fontSize: 12,
          bold: true,
          colorArgb: 0xFF1E3A8A,
          alignment: StudioTextAlignment.center,
        ),
        StudioElement(
          id: '${now}_qr',
          type: StudioElementType.qrCode,
          keyName: 'verify_qr',
          label: 'Verification QR',
          pattern: 'ID:{id_number} | {student_name}',
          x: 0.36,
          y: 0.76,
          width: 0.28,
          height: 0.17,
        ),
      ];
    },
  ),
  _StarterPreset(
    title: 'Award Certificate',
    subtitle: 'Landscape A4 framed award',
    icon: Icons.workspace_premium_outlined,
    accent: Colors.amber.shade800,
    widthPoints: 841.89,
    heightPoints: 595.28,
    buildElements: () {
      final now = DateTime.now().microsecondsSinceEpoch;
      return [
        StudioElement(
          id: '${now}_border',
          type: StudioElementType.rectangle,
          keyName: 'outer_frame',
          label: 'Outer Frame',
          x: 0.04,
          y: 0.05,
          width: 0.92,
          height: 0.90,
          borderColorArgb: 0xFFD4AF37,
          borderWidth: 3.0,
          borderRadius: 8,
        ),
        StudioElement(
          id: '${now}_title',
          type: StudioElementType.text,
          keyName: 'title',
          label: 'Certificate Title',
          defaultValue: 'CERTIFICATE OF ACHIEVEMENT',
          x: 0.10,
          y: 0.13,
          width: 0.80,
          height: 0.10,
          fontFamily: 'serif',
          fontSize: 28,
          bold: true,
          colorArgb: 0xFF1E3A8A,
          alignment: StudioTextAlignment.center,
        ),
        StudioElement(
          id: '${now}_recipient',
          type: StudioElementType.text,
          keyName: 'recipient_name',
          label: 'Recipient Name',
          defaultValue: 'Md. Tariqul Islam',
          x: 0.14,
          y: 0.36,
          width: 0.72,
          height: 0.11,
          fontFamily: 'calligraphy',
          fontSize: 32,
          bold: true,
          colorArgb: 0xFF0F172A,
          alignment: StudioTextAlignment.center,
        ),
        StudioElement(
          id: '${now}_body',
          type: StudioElementType.multilineText,
          keyName: 'citation',
          label: 'Award Description',
          defaultValue:
              'For outstanding dedication, skill, and excellence demonstrated throughout the academic session.',
          x: 0.16,
          y: 0.50,
          width: 0.68,
          height: 0.14,
          fontFamily: 'serif',
          fontSize: 15,
          colorArgb: 0xFF334155,
          alignment: StudioTextAlignment.center,
        ),
        StudioElement(
          id: '${now}_date',
          type: StudioElementType.date,
          keyName: 'issue_date',
          label: 'Issue Date',
          x: 0.12,
          y: 0.78,
          width: 0.24,
          height: 0.06,
          fontSize: 13,
          alignment: StudioTextAlignment.center,
        ),
        StudioElement(
          id: '${now}_sig',
          type: StudioElementType.signature,
          keyName: 'authority_signature',
          label: 'Authority Signature',
          x: 0.64,
          y: 0.72,
          width: 0.24,
          height: 0.12,
        ),
      ];
    },
  ),
  _StarterPreset(
    title: 'Exam Admit Card',
    subtitle: 'A5 card with barcode, roll & seat',
    icon: Icons.assignment_ind_outlined,
    accent: Colors.teal,
    widthPoints: 595.28,
    heightPoints: 419.53,
    buildElements: () {
      final now = DateTime.now().microsecondsSinceEpoch;
      return [
        StudioElement(
          id: '${now}_hdr',
          type: StudioElementType.text,
          keyName: 'exam_title',
          label: 'Exam Header',
          defaultValue: 'BOARD EXAMINATION ADMIT CARD',
          x: 0.06,
          y: 0.08,
          width: 0.88,
          height: 0.10,
          fontSize: 18,
          bold: true,
          colorArgb: 0xFF00695C,
          alignment: StudioTextAlignment.center,
        ),
        StudioElement(
          id: '${now}_cand',
          type: StudioElementType.text,
          keyName: 'candidate_name',
          label: 'Candidate Name',
          defaultValue: 'Nusrat Jahan',
          x: 0.08,
          y: 0.26,
          width: 0.60,
          height: 0.08,
          fontSize: 14,
          bold: true,
          alignment: StudioTextAlignment.left,
        ),
        StudioElement(
          id: '${now}_roll',
          type: StudioElementType.serial,
          keyName: 'roll_no',
          label: 'Roll Number',
          serialPrefix: 'ROLL: ',
          serialDigits: 6,
          serialStart: 100101,
          x: 0.08,
          y: 0.37,
          width: 0.55,
          height: 0.07,
          fontSize: 13,
          bold: true,
          alignment: StudioTextAlignment.left,
        ),
        StudioElement(
          id: '${now}_bar',
          type: StudioElementType.barcode,
          keyName: 'roll_barcode',
          label: 'Roll Barcode',
          pattern: '{roll_no}',
          showBarcodeText: true,
          x: 0.08,
          y: 0.72,
          width: 0.45,
          height: 0.16,
        ),
        StudioElement(
          id: '${now}_photo',
          type: StudioElementType.photo,
          keyName: 'candidate_photo',
          label: 'Photo',
          x: 0.72,
          y: 0.24,
          width: 0.20,
          height: 0.36,
          borderWidth: 1.5,
          borderColorArgb: 0xFF00695C,
        ),
      ];
    },
  ),
];
