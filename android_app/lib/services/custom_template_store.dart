import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/custom_template.dart';

/// Persistent, offline storage for RGEN Pro custom templates.
///
/// A template directory is deliberately self-contained: JSON, backgrounds,
/// previews, custom fonts, images and signatures. That makes lossless export
/// to a portable `.rgen` package straightforward and keeps source documents
/// untouched.
class CustomTemplateStore {
  static const _manifestName = 'template.json';
  static const _encryptedMagic = 'RGENPRO2';
  static final _random = Random.secure();

  Future<Directory> get root async {
    final app = await getApplicationDocumentsDirectory();
    final dir = Directory('${app.path}/rgen_pro/templates');
    await dir.create(recursive: true);
    return dir;
  }

  String _id() =>
      '${DateTime.now().millisecondsSinceEpoch}_'
      '${_random.nextInt(0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  String _safeName(String value) {
    final cleaned = value.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return cleaned.isEmpty ? 'asset' : cleaned;
  }

  Future<List<CustomTemplate>> listTemplates() async {
    final dir = await root;
    final templates = <CustomTemplate>[];
    await for (final entity in dir.list()) {
      if (entity is! Directory) continue;
      final manifest = File('${entity.path}/$_manifestName');
      if (!await manifest.exists()) continue;
      try {
        final decoded = jsonDecode(await manifest.readAsString());
        final template = CustomTemplate.fromJson(
          Map<String, dynamic>.from(decoded as Map),
        );
        template.basePath = entity.path;
        templates.add(template);
      } catch (_) {
        // One damaged package must never hide the user's other templates.
      }
    }
    templates.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return templates;
  }

  Future<CustomTemplate> load(String id) async {
    final dir = await root;
    final base = '${dir.path}/$id';
    final decoded = jsonDecode(
      await File('$base/$_manifestName').readAsString(),
    );
    final template = CustomTemplate.fromJson(
      Map<String, dynamic>.from(decoded as Map),
    );
    template.basePath = base;
    return template;
  }

  Future<void> save(CustomTemplate template) async {
    final dir = await root;
    final base = template.basePath.isEmpty
        ? '${dir.path}/${template.id}'
        : template.basePath;
    await Directory(base).create(recursive: true);
    template.basePath = base;
    template.updatedAt = DateTime.now();
    const encoder = JsonEncoder.withIndent('  ');
    await File(
      '$base/$_manifestName',
    ).writeAsString(encoder.convert(template.toJson()));
  }

  Future<CustomTemplate> createBlank(
    String name, {
    double width = 595.28,
    double height = 841.89,
  }) async {
    final now = DateTime.now();
    final template = CustomTemplate(
      id: _id(),
      name: name.trim().isEmpty ? 'Blank template' : name.trim(),
      createdAt: now,
      updatedAt: now,
      pages: [
        StudioPage(
          id: 'page_1',
          backgroundType: StudioBackgroundType.blank,
          widthPoints: width,
          heightPoints: height,
        ),
      ],
    );
    await save(template);
    return template;
  }

  Future<CustomTemplate> createFromPaths(
    String name,
    List<String> paths,
  ) async {
    if (paths.isEmpty)
      throw ArgumentError('At least one PDF or image is required.');
    final pdfs = paths.where((p) => p.toLowerCase().endsWith('.pdf')).toList();
    if (pdfs.isNotEmpty && paths.length != 1) {
      throw ArgumentError(
        'Import one multi-page PDF, or one/more images—not both together.',
      );
    }

    final now = DateTime.now();
    final template = CustomTemplate(
      id: _id(),
      name: name.trim().isEmpty ? 'Imported template' : name.trim(),
      createdAt: now,
      updatedAt: now,
      pages: [],
    );
    final dir = await root;
    template.basePath = '${dir.path}/${template.id}';
    await Directory(template.basePath).create(recursive: true);

    if (pdfs.isNotEmpty) {
      await _importPdf(template, pdfs.single);
    } else {
      await _importImages(template, paths);
    }
    await save(template);
    return template;
  }

  Future<void> _importPdf(CustomTemplate template, String sourcePath) async {
    final bytes = await File(sourcePath).readAsBytes();
    const relative = 'background/source.pdf';
    final target = File('${template.basePath}/$relative');
    await target.parent.create(recursive: true);
    await target.writeAsBytes(bytes, flush: true);

    final source = PdfDocument(inputBytes: bytes);
    final previewNames = <int, String>{};
    try {
      var index = 0;
      await for (final raster in Printing.raster(bytes, dpi: 110)) {
        final png = await raster.toPng();
        final preview = 'previews/page_${index + 1}.png';
        final file = File('${template.basePath}/$preview');
        await file.parent.create(recursive: true);
        await file.writeAsBytes(png, flush: true);
        previewNames[index] = preview;
        index++;
      }
    } catch (_) {
      // The vector background is still valid. A preview can be regenerated
      // on a device even when a host test runner has no native PDF rasterizer.
    }

    for (var i = 0; i < source.pages.count; i++) {
      final page = source.pages[i];
      template.pages.add(
        StudioPage(
          id: 'page_${i + 1}',
          backgroundType: StudioBackgroundType.pdf,
          backgroundPath: relative,
          previewPath: previewNames[i] ?? '',
          sourcePageIndex: i,
          widthPoints: page.size.width,
          heightPoints: page.size.height,
        ),
      );
    }
    source.dispose();
  }

  Future<void> _importImages(
    CustomTemplate template,
    List<String> paths,
  ) async {
    for (var i = 0; i < paths.length; i++) {
      final source = File(paths[i]);
      final bytes = await source.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null)
        throw FormatException('Unsupported image: ${source.path}');
      final ext = source.path.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
      final relative = 'background/page_${i + 1}.$ext';
      final target = File('${template.basePath}/$relative');
      await target.parent.create(recursive: true);
      await target.writeAsBytes(bytes, flush: true);

      // FIX: Keep all image pages as standard A4 (595.28x841.89 portrait)
      // to avoid odd aspect ratio jumps when navigating pages.
      // Image itself is drawn with contain (centered, aspect preserved)
      // in both editor preview and final PDF, so no stretch.
      // Previously we set page size to match image aspect using longEdge,
      // which caused canvas size to jump between portrait/landscape images.
      const width = 595.28;
      const height = 841.89;
      template.pages.add(
        StudioPage(
          id: 'page_${i + 1}',
          backgroundType: StudioBackgroundType.image,
          backgroundPath: relative,
          previewPath: relative,
          sourcePageIndex: 0,
          widthPoints: width,
          heightPoints: height,
        ),
      );
    }
  }

  /// Copies an image/signature/font into the template and returns its
  /// template-relative path.
  Future<String> importAsset(
    CustomTemplate template,
    String sourcePath, {
    String folder = 'assets',
  }) async {
    final source = File(sourcePath);
    if (!await source.exists())
      throw FileSystemException('Asset not found', sourcePath);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final relative =
        '$folder/${stamp}_${_safeName(source.uri.pathSegments.last)}';
    final target = File('${template.basePath}/$relative');
    await target.parent.create(recursive: true);
    await source.copy(target.path);
    return relative;
  }

  Future<void> delete(CustomTemplate template) async {
    final dir = Directory(template.basePath);
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Future<CustomTemplate> duplicate(CustomTemplate template) async {
    final bytes = await exportBytes(template);
    final copy = await importBytes(
      bytes,
      nameOverride: '${template.name} Copy',
    );
    return copy;
  }

  Future<Uint8List> exportBytes(
    CustomTemplate template, {
    String? password,
  }) async {
    await save(template);
    final archive = Archive();
    final rootDir = Directory(template.basePath);
    await for (final entity in rootDir.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File) continue;
      final relative = entity.path
          .substring(rootDir.path.length + 1)
          .replaceAll('\\', '/');
      final data = await entity.readAsBytes();
      archive.addFile(ArchiveFile(relative, data.length, data));
    }
    final encoded = ZipEncoder().encode(archive);
    if (encoded == null) throw StateError('Could not encode template package.');
    final zip = Uint8List.fromList(encoded);
    if (password == null || password.isEmpty) return zip;
    return _encrypt(zip, password);
  }

  bool isEncrypted(Uint8List bytes) {
    if (bytes.length < _encryptedMagic.length) return false;
    return utf8.decode(
          bytes.sublist(0, _encryptedMagic.length),
          allowMalformed: true,
        ) ==
        _encryptedMagic;
  }

  Future<CustomTemplate> importBytes(
    Uint8List packageBytes, {
    String? password,
    String? nameOverride,
  }) async {
    var bytes = packageBytes;
    if (isEncrypted(bytes)) {
      if (password == null || password.isEmpty) {
        throw const FormatException('This RGEN package requires a password.');
      }
      bytes = await _decrypt(bytes, password);
    }

    final decoded = ZipDecoder().decodeBytes(bytes, verify: true);
    final id = _id();
    final dir = await root;
    final base = '${dir.path}/$id';
    await Directory(base).create(recursive: true);
    try {
      for (final entry in decoded) {
        if (!entry.isFile) continue;
        final name = entry.name.replaceAll('\\', '/');
        if (name.startsWith('/') || name.split('/').contains('..')) {
          throw const FormatException('Unsafe path inside template package.');
        }
        final target = File('$base/$name');
        await target.parent.create(recursive: true);
        await target.writeAsBytes(entry.content as List<int>, flush: true);
      }
      final manifest = File('$base/$_manifestName');
      if (!await manifest.exists()) {
        throw const FormatException('Not an RGEN Pro template package.');
      }
      final json = jsonDecode(await manifest.readAsString());
      final template = CustomTemplate.fromJson(
        Map<String, dynamic>.from(json as Map),
      );
      template.id = id;
      template.name = nameOverride ?? template.name;
      template.createdAt = DateTime.now();
      template.updatedAt = DateTime.now();
      template.basePath = base;
      await save(template);
      return template;
    } catch (_) {
      await Directory(base).delete(recursive: true);
      rethrow;
    }
  }

  Future<Uint8List> _encrypt(Uint8List clearText, String password) async {
    final salt = Uint8List.fromList(
      List.generate(16, (_) => _random.nextInt(256)),
    );
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 210000,
      bits: 256,
    );
    final key = await pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    final aes = AesGcm.with256bits();
    final box = await aes.encrypt(clearText, secretKey: key);
    return Uint8List.fromList([
      ...utf8.encode(_encryptedMagic),
      ...salt,
      ...box.concatenation(),
    ]);
  }

  Future<Uint8List> _decrypt(Uint8List payload, String password) async {
    final offset = _encryptedMagic.length;
    if (payload.length < offset + 16 + 28)
      throw const FormatException('Damaged package.');
    final salt = payload.sublist(offset, offset + 16);
    final encrypted = payload.sublist(offset + 16);
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 210000,
      bits: 256,
    );
    final key = await pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );
    final aes = AesGcm.with256bits();
    final box = SecretBox.fromConcatenation(
      encrypted,
      nonceLength: aes.nonceLength,
      macLength: aes.macAlgorithm.macLength,
    );
    try {
      return Uint8List.fromList(await aes.decrypt(box, secretKey: key));
    } catch (_) {
      throw const FormatException('Incorrect password or damaged package.');
    }
  }
}
