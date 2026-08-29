import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_better_scanner/flutter_better_scanner.dart';

import '../models/custom_template.dart';
import '../services/custom_template_store.dart';
import '../services/storage_service.dart';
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
  String status = '';

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() => loading = true);
    try {
      templates = await store.listTemplates();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<String?> _askName([String initial = 'My Custom Template']) async {
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Template name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Name',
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
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result == null || result.isEmpty ? null : result;
  }

  Future<void> _importBackground() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'webp'],
        allowMultiple: true,
        withData: false,
      );
      if (result == null) return;
      // Handle both path and bytes cases (Android 13+ may give null path but bytes)
      final paths = <String>[];
      for (final file in result.files) {
        if (file.path != null && file.path!.isNotEmpty) {
          paths.add(file.path!);
        } else if (file.bytes != null) {
          // Save bytes to temp file for import
          final tempDir = await store.root;
          final tempPath = '${tempDir.path}/temp_${DateTime.now().millisecondsSinceEpoch}_${file.name}';
          await File(tempPath).writeAsBytes(file.bytes!);
          paths.add(tempPath);
        }
      }
      if (paths.isEmpty) {
        _message('No files selected or could not read files. Try again.');
        return;
      }
      // Validate: don't mix PDF and images
      final pdfCount = paths.where((p) => p.toLowerCase().endsWith('.pdf')).length;
      if (pdfCount > 0 && pdfCount != paths.length) {
        _message('Please import either one PDF or one/more images — not both together. Select again.');
        return;
      }
      if (pdfCount > 1) {
        _message('Please import only one PDF at a time. For multiple pages, use a multi-page PDF or import images.');
        return;
      }
      final name = await _askName();
      if (name == null) return;
      await _create(() => store.createFromPaths(name, paths));
    } catch (e) {
      _message('Import failed: $e');
    }
  }

  Future<void> _scan() async {
    try {
      final result = await BetterScanner.openScanner(
        context,
        config: const ScannerConfig(
          captureMode: CaptureMode.multiple,
          shutterMode: ShutterMode.auto,
          autoCrop: true,
          autoEnhance: true,
          exportFormat: ExportFormat.png,
        ),
      );
      final paths = result?.imagePaths ?? const <String>[];
      if (paths.isEmpty || !mounted) return;
      final name = await _askName('Scanned Document');
      if (name == null) return;
      await _create(() => store.createFromPaths(name, paths));
    } catch (error) {
      _message('Scanner failed: $error');
    }
  }

  Future<void> _blank() async {
    final name = await _askName('Blank A4 Template');
    if (name == null) return;
    if (!mounted) return;
    final orientation = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Page orientation'),
        content: const Text('You can add image pages later from the editor.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(context, 'landscape'),
            icon: const Icon(Icons.stay_current_landscape),
            label: const Text('Landscape'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, 'portrait'),
            icon: const Icon(Icons.stay_current_portrait),
            label: const Text('Portrait'),
          ),
        ],
      ),
    );
    if (orientation == null) return;
    await _create(
      () => orientation == 'landscape'
          ? store.createBlank(name, width: 841.89, height: 595.28)
          : store.createBlank(name),
    );
  }

  Future<void> _create(Future<CustomTemplate> Function() creator) async {
    setState(() {
      loading = true;
      status = 'Preparing full-quality template…';
    });
    try {
      final template = await creator();
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => CustomTemplateEditorScreen(template: template),
        ),
      );
      await _reload();
    } catch (error) {
      _message('Could not create template: $error');
    } finally {
      if (mounted)
        setState(() {
          loading = false;
          status = '';
        });
    }
  }

  Future<void> _importPackage() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['rgen', 'zip'],
    );
    final path = result?.files.single.path;
    if (path == null) return;
    setState(() => loading = true);
    try {
      final bytes = await File(path).readAsBytes();
      String? password;
      if (store.isEncrypted(bytes)) {
        password = await _passwordDialog(
          title: 'Protected RGEN template',
          helper: 'Enter the export password to decrypt this package.',
          allowEmpty: false,
        );
        if (password == null) return;
      }
      await store.importBytes(bytes, password: password);
      await _reload();
      _message('Template imported successfully.');
    } catch (error) {
      _message('Import failed: $error');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<String?> _passwordDialog({
    required String title,
    required String helper,
    required bool allowEmpty,
  }) async {
    final controller = TextEditingController();
    var obscure = true;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            obscureText: obscure,
            decoration: InputDecoration(
              labelText: allowEmpty ? 'Password (optional)' : 'Password',
              helperText: helper,
              helperMaxLines: 3,
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                onPressed: () => setDialogState(() => obscure = !obscure),
                icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (!allowEmpty && controller.text.isEmpty) return;
                Navigator.pop(context, controller.text);
              },
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _export(CustomTemplate template) async {
    final password = await _passwordDialog(
      title: 'Export reusable template',
      helper:
          'Leave blank for a normal package, or enter a password for AES-256-GCM encryption.',
      allowEmpty: true,
    );
    if (password == null) return;
    setState(() => loading = true);
    try {
      final bytes = await store.exportBytes(
        template,
        password: password.isEmpty ? null : password,
      );
      final filename =
          '${_safe(template.name)}${password.isEmpty ? '' : '_protected'}.rgen';
      final path = await StorageService.saveBytes(
        bytes: bytes,
        filename: filename,
        subfolder: 'templates',
      );
      if (path == null)
        throw const FileSystemException('Could not save package.');
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Template exported'),
          content: Text(
            '${password.isEmpty ? "Portable ZIP package" : "AES-256 encrypted package"}\n\n$path',
          ),
          actions: [
            TextButton.icon(
              onPressed: () => StorageService.shareFile(path, filename),
              icon: const Icon(Icons.share),
              label: const Text('Share'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } catch (error) {
      _message('Export failed: $error');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _delete(CustomTemplate template) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete template?'),
        content: Text(
          '“${template.name}” and its local assets will be removed. Export a backup first if needed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await store.delete(template);
    await _reload();
  }

  Future<void> _duplicate(CustomTemplate template) async {
    setState(() => loading = true);
    try {
      await store.duplicate(template);
      await _reload();
    } catch (error) {
      _message('Duplicate failed: $error');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _edit(CustomTemplate template) async {
    final fresh = await store.load(template.id);
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CustomTemplateEditorScreen(template: fresh),
      ),
    );
    await _reload();
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 6)),
    );
  }

  String _safe(String value) => value
      .replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '')
      .trim()
      .replaceAll(RegExp(r'\s+'), '_');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Custom Template Studio'),
            Text(
              'RGEN Pro • Offline designer',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.normal),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Import .rgen package',
            onPressed: loading ? null : _importPackage,
            icon: const Icon(Icons.file_download_outlined),
          ),
          PopupMenuButton<String>(
            enabled: !loading,
            onSelected: (value) {
              if (value == 'import') _importBackground();
              if (value == 'scan') _scan();
              if (value == 'blank') _blank();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'import',
                child: ListTile(
                  leading: Icon(Icons.upload_file),
                  title: Text('Import PDF / images'),
                ),
              ),
              PopupMenuItem(
                value: 'scan',
                child: ListTile(
                  leading: Icon(Icons.document_scanner),
                  title: Text('Scan with camera'),
                ),
              ),
              PopupMenuItem(
                value: 'blank',
                child: ListTile(
                  leading: Icon(Icons.note_add_outlined),
                  title: Text('Blank A4 template'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _reload,
            child: templates.isEmpty && !loading
                ? ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      const SizedBox(height: 50),
                      Icon(
                        Icons.dashboard_customize_outlined,
                        size: 78,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Create your first professional template',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Import a vector PDF, use scanned pages, or start blank. Add text, serials, photos, signatures, QR/barcodes and spreadsheet fields.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.grey.shade700,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        onPressed: _importBackground,
                        icon: const Icon(Icons.upload_file),
                        label: const Padding(
                          padding: EdgeInsets.all(13),
                          child: Text('Import PDF / images'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _scan,
                        icon: const Icon(Icons.document_scanner),
                        label: const Padding(
                          padding: EdgeInsets.all(13),
                          child: Text('Scan document'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _blank,
                        icon: const Icon(Icons.note_add_outlined),
                        label: const Padding(
                          padding: EdgeInsets.all(13),
                          child: Text('Start blank'),
                        ),
                      ),
                    ],
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 100),
                    children: [
                      _proBanner(),
                      const SizedBox(height: 14),
                      Text(
                        'Saved templates (${templates.length})',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final template in templates) _templateCard(template),
                    ],
                  ),
          ),
          if (loading)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withOpacity(0.16),
                child: Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          if (status.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(status),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: loading ? null : _importBackground,
        icon: const Icon(Icons.add),
        label: const Text('New template'),
      ),
    );
  }

  Widget _proBanner() {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF311B92), Color(0xFF00695C)],
          ),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, color: Colors.amber),
                SizedBox(width: 8),
                Text(
                  'RGEN Pro Designer',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            SizedBox(height: 8),
            Text(
              'Vector PDF preservation • Multi-page • Camera scan • English + বাংলা OCR • CSV/XLSX • AES-256 templates',
              style: TextStyle(color: Colors.white70, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }

  Widget _templateCard(CustomTemplate template) {
    String preview = '';
    if (template.pages.isNotEmpty) {
      final page = template.pages.first;
      final relative = page.previewPath.isNotEmpty
          ? page.previewPath
          : page.backgroundPath;
      preview = template.resolvePath(relative);
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _edit(template),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 64,
                height: 78,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: preview.isNotEmpty && File(preview).existsSync()
                    ? Image.file(File(preview), fit: BoxFit.cover)
                    : const Icon(
                        Icons.picture_as_pdf_outlined,
                        color: Colors.red,
                        size: 34,
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      template.name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${template.pages.length} pages • ${template.dataFields.length} fields',
                      style: TextStyle(color: Colors.grey.shade700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Updated ${template.updatedAt.toLocal().toString().substring(0, 16)}',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'edit') _edit(template);
                  if (value == 'generate')
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            CustomTemplateGenerateScreen(template: template),
                      ),
                    );
                  if (value == 'export') _export(template);
                  if (value == 'duplicate') _duplicate(template);
                  if (value == 'delete') _delete(template);
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Edit design'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'generate',
                    child: ListTile(
                      leading: Icon(Icons.play_arrow),
                      title: Text('Generate'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'export',
                    child: ListTile(
                      leading: Icon(Icons.ios_share),
                      title: Text('Export / encrypt'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'duplicate',
                    child: ListTile(
                      leading: Icon(Icons.copy),
                      title: Text('Duplicate'),
                    ),
                  ),
                  PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'delete',
                    child: ListTile(
                      leading: Icon(Icons.delete_outline, color: Colors.red),
                      title: Text('Delete'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
