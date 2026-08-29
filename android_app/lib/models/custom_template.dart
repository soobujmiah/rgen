import 'dart:math' as math;

/// Element types supported by the RGEN Pro template canvas.
enum StudioElementType {
  text,
  multilineText,
  date,
  serial,
  image,
  photo,
  signature,
  checkbox,
  qrCode,
  barcode,
  line,
  rectangle,
  ellipse,
}

enum StudioBackgroundType { pdf, image, blank }

enum StudioTextAlignment { left, center, right, justify }

extension StudioElementTypeUi on StudioElementType {
  String get label => switch (this) {
    StudioElementType.text => 'Text',
    StudioElementType.multilineText => 'Multi-line text',
    StudioElementType.date => 'Date',
    StudioElementType.serial => 'Serial number',
    StudioElementType.image => 'Image / logo',
    StudioElementType.photo => 'Photo',
    StudioElementType.signature => 'Signature / stamp',
    StudioElementType.checkbox => 'Checkbox',
    StudioElementType.qrCode => 'QR code',
    StudioElementType.barcode => 'Barcode',
    StudioElementType.line => 'Line',
    StudioElementType.rectangle => 'Rectangle',
    StudioElementType.ellipse => 'Ellipse',
  };

  bool get acceptsData => !{
    StudioElementType.line,
    StudioElementType.rectangle,
    StudioElementType.ellipse,
  }.contains(this);

  bool get isTextLike => {
    StudioElementType.text,
    StudioElementType.multilineText,
    StudioElementType.date,
    StudioElementType.serial,
  }.contains(this);

  bool get isImageLike => {
    StudioElementType.image,
    StudioElementType.photo,
    StudioElementType.signature,
  }.contains(this);
}

/// One draggable, styleable object on a custom template page.
///
/// Geometry is stored as fractions of the page (0..1), so a design remains
/// stable across the editor preview, a 300/600 DPI image and vector PDF output.
class StudioElement {
  String id;
  StudioElementType type;
  String keyName;
  String label;
  String defaultValue;
  String pattern;
  double x;
  double y;
  double width;
  double height;
  double rotation;
  bool locked;
  bool hidden;
  bool required;

  String fontFamily;
  String fontPath;
  double fontSize;
  double minFontSize;
  int colorArgb;
  double opacity;
  bool bold;
  bool italic;
  bool underline;
  bool autoFit;
  StudioTextAlignment alignment;

  int borderColorArgb;
  int fillColorArgb;
  double borderWidth;

  String assetPath;
  String serialPrefix;
  String serialSuffix;
  int serialDigits;
  int serialStart;
  int serialIncrement;

  StudioElement({
    required this.id,
    required this.type,
    required this.keyName,
    required this.label,
    this.defaultValue = '',
    this.pattern = '',
    this.x = 0.20,
    this.y = 0.20,
    this.width = 0.40,
    this.height = 0.07,
    this.rotation = 0,
    this.locked = false,
    this.hidden = false,
    this.required = false,
    this.fontFamily = 'sans',
    this.fontPath = '',
    this.fontSize = 14,
    this.minFontSize = 7,
    this.colorArgb = 0xFF000000,
    this.opacity = 1,
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.autoFit = true,
    this.alignment = StudioTextAlignment.left,
    this.borderColorArgb = 0xFF000000,
    this.fillColorArgb = 0x00FFFFFF,
    this.borderWidth = 1,
    this.assetPath = '',
    this.serialPrefix = 'SL- ',
    this.serialSuffix = '',
    this.serialDigits = 4,
    this.serialStart = 1,
    this.serialIncrement = 1,
  });

  factory StudioElement.create(StudioElementType type, int sequence) {
    final key = switch (type) {
      StudioElementType.multilineText => 'paragraph_$sequence',
      StudioElementType.date => 'date_$sequence',
      StudioElementType.serial => 'serial_$sequence',
      StudioElementType.image => 'image_$sequence',
      StudioElementType.photo => 'photo_$sequence',
      StudioElementType.signature => 'signature_$sequence',
      StudioElementType.checkbox => 'checkbox_$sequence',
      StudioElementType.qrCode => 'qr_$sequence',
      StudioElementType.barcode => 'barcode_$sequence',
      StudioElementType.line => 'line_$sequence',
      StudioElementType.rectangle => 'rectangle_$sequence',
      StudioElementType.ellipse => 'ellipse_$sequence',
      StudioElementType.text => 'text_$sequence',
    };
    final isImage =
        type.isImageLike ||
        type == StudioElementType.qrCode ||
        type == StudioElementType.checkbox;
    return StudioElement(
      id: '${DateTime.now().microsecondsSinceEpoch}_$sequence',
      type: type,
      keyName: key,
      label: type.label,
      defaultValue: switch (type) {
        StudioElementType.text => 'Sample text',
        StudioElementType.multilineText => 'Enter a paragraph or address',
        StudioElementType.date => '',
        StudioElementType.qrCode => 'https://example.com',
        StudioElementType.barcode => '000000000001',
        StudioElementType.checkbox => 'false',
        _ => '',
      },
      x: 0.20,
      y: 0.20,
      width: switch (type) {
        StudioElementType.line => 0.50,
        StudioElementType.rectangle => 0.30,
        StudioElementType.ellipse => 0.25,
        StudioElementType.barcode => 0.35,
        _ => isImage ? 0.20 : 0.55,
      },
      height: switch (type) {
        StudioElementType.multilineText => 0.15,
        StudioElementType.line => 0.01,
        StudioElementType.rectangle => 0.16,
        StudioElementType.ellipse => 0.16,
        StudioElementType.barcode => 0.10,
        _ => isImage ? 0.16 : 0.065,
      },
      alignment: type == StudioElementType.serial
          ? StudioTextAlignment.left
          : StudioTextAlignment.center,
    );
  }

  StudioElement copy() => StudioElement.fromJson(toJson());

  String resolveValue(Map<String, String> data, {int batchIndex = 0}) {
    String value = (data[keyName] ?? '').trim();
    if (type == StudioElementType.serial) {
      if (value.isEmpty) {
        value = (serialStart + batchIndex * serialIncrement).toString();
      }
      final numeric = int.tryParse(value);
      if (numeric != null)
        value = numeric.toString().padLeft(serialDigits, '0');
      return '$serialPrefix$value$serialSuffix';
    }
    if (type == StudioElementType.date && value.isEmpty) {
      final now = DateTime.now();
      value =
          '${now.day.toString().padLeft(2, '0')}/'
          '${now.month.toString().padLeft(2, '0')}/${now.year}';
    }
    value = value.isEmpty ? defaultValue : value;
    if (pattern.isNotEmpty) {
      final scope = <String, String>{...data, keyName: value};
      return interpolate(pattern, scope);
    }
    return value;
  }

  String get sampleValue => resolveValue(const {}, batchIndex: 0);

  static String interpolate(String source, Map<String, String> data) {
    return source.replaceAllMapped(RegExp(r'\{([A-Za-z0-9_]+)\}'), (match) {
      return data[match.group(1)] ?? match.group(0)!;
    });
  }

  void clampGeometry() {
    width = width.clamp(0.01, 1.0).toDouble();
    height = height.clamp(0.005, 1.0).toDouble();
    x = x.clamp(0.0, math.max(0.0, 1.0 - width)).toDouble();
    y = y.clamp(0.0, math.max(0.0, 1.0 - height)).toDouble();
    opacity = opacity.clamp(0.0, 1.0).toDouble();
    fontSize = fontSize.clamp(4.0, 200.0).toDouble();
    minFontSize = minFontSize.clamp(4.0, fontSize).toDouble();
    serialDigits = serialDigits.clamp(1, 12).toInt();
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'keyName': keyName,
    'label': label,
    'defaultValue': defaultValue,
    'pattern': pattern,
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    'rotation': rotation,
    'locked': locked,
    'hidden': hidden,
    'required': required,
    'fontFamily': fontFamily,
    'fontPath': fontPath,
    'fontSize': fontSize,
    'minFontSize': minFontSize,
    'colorArgb': colorArgb,
    'opacity': opacity,
    'bold': bold,
    'italic': italic,
    'underline': underline,
    'autoFit': autoFit,
    'alignment': alignment.name,
    'borderColorArgb': borderColorArgb,
    'fillColorArgb': fillColorArgb,
    'borderWidth': borderWidth,
    'assetPath': assetPath,
    'serialPrefix': serialPrefix,
    'serialSuffix': serialSuffix,
    'serialDigits': serialDigits,
    'serialStart': serialStart,
    'serialIncrement': serialIncrement,
  };

  factory StudioElement.fromJson(Map<String, dynamic> json) {
    T enumValue<T extends Enum>(List<T> values, Object? raw, T fallback) {
      final name = raw?.toString();
      for (final value in values) {
        if (value.name == name) return value;
      }
      return fallback;
    }

    double d(String key, double fallback) =>
        (json[key] as num?)?.toDouble() ?? fallback;
    int i(String key, int fallback) => (json[key] as num?)?.toInt() ?? fallback;
    bool b(String key, bool fallback) => json[key] as bool? ?? fallback;
    String s(String key, String fallback) => json[key]?.toString() ?? fallback;

    final element = StudioElement(
      id: s('id', DateTime.now().microsecondsSinceEpoch.toString()),
      type: enumValue(
        StudioElementType.values,
        json['type'],
        StudioElementType.text,
      ),
      keyName: s('keyName', 'field'),
      label: s('label', 'Field'),
      defaultValue: s('defaultValue', ''),
      pattern: s('pattern', ''),
      x: d('x', 0.2),
      y: d('y', 0.2),
      width: d('width', 0.4),
      height: d('height', 0.07),
      rotation: d('rotation', 0),
      locked: b('locked', false),
      hidden: b('hidden', false),
      required: b('required', false),
      fontFamily: s('fontFamily', 'sans'),
      fontPath: s('fontPath', ''),
      fontSize: d('fontSize', 14),
      minFontSize: d('minFontSize', 7),
      colorArgb: i('colorArgb', 0xFF000000),
      opacity: d('opacity', 1),
      bold: b('bold', false),
      italic: b('italic', false),
      underline: b('underline', false),
      autoFit: b('autoFit', true),
      alignment: enumValue(
        StudioTextAlignment.values,
        json['alignment'],
        StudioTextAlignment.left,
      ),
      borderColorArgb: i('borderColorArgb', 0xFF000000),
      fillColorArgb: i('fillColorArgb', 0x00FFFFFF),
      borderWidth: d('borderWidth', 1),
      assetPath: s('assetPath', ''),
      serialPrefix: s('serialPrefix', 'SL- '),
      serialSuffix: s('serialSuffix', ''),
      serialDigits: i('serialDigits', 4),
      serialStart: i('serialStart', 1),
      serialIncrement: i('serialIncrement', 1),
    );
    element.clampGeometry();
    return element;
  }
}

class StudioPage {
  String id;
  StudioBackgroundType backgroundType;
  String backgroundPath;
  String previewPath;
  int sourcePageIndex;
  double widthPoints;
  double heightPoints;
  List<StudioElement> elements;
  bool hideBackground;
  bool hideOriginalText;
  double backgroundOpacity;

  StudioPage({
    required this.id,
    required this.backgroundType,
    this.backgroundPath = '',
    this.previewPath = '',
    this.sourcePageIndex = 0,
    this.widthPoints = 595.28,
    this.heightPoints = 841.89,
    List<StudioElement>? elements,
    this.hideBackground = false,
    this.hideOriginalText = false,
    this.backgroundOpacity = 1.0,
  }) : elements = elements ?? [];

  StudioPage copy() => StudioPage.fromJson(toJson());

  Map<String, dynamic> toJson() => {
    'id': id,
    'backgroundType': backgroundType.name,
    'backgroundPath': backgroundPath,
    'previewPath': previewPath,
    'sourcePageIndex': sourcePageIndex,
    'widthPoints': widthPoints,
    'heightPoints': heightPoints,
    'elements': elements.map((e) => e.toJson()).toList(),
    'hideBackground': hideBackground,
    'hideOriginalText': hideOriginalText,
    'backgroundOpacity': backgroundOpacity,
  };

  factory StudioPage.fromJson(Map<String, dynamic> json) {
    var backgroundType = StudioBackgroundType.blank;
    for (final value in StudioBackgroundType.values) {
      if (value.name == json['backgroundType']) backgroundType = value;
    }
    return StudioPage(
      id:
          json['id']?.toString() ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      backgroundType: backgroundType,
      backgroundPath: json['backgroundPath']?.toString() ?? '',
      previewPath: json['previewPath']?.toString() ?? '',
      sourcePageIndex: (json['sourcePageIndex'] as num?)?.toInt() ?? 0,
      widthPoints: (json['widthPoints'] as num?)?.toDouble() ?? 595.28,
      heightPoints: (json['heightPoints'] as num?)?.toDouble() ?? 841.89,
      elements: ((json['elements'] as List?) ?? const [])
          .map(
            (e) => StudioElement.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList(),
      hideBackground: json['hideBackground'] as bool? ?? false,
      hideOriginalText: json['hideOriginalText'] as bool? ?? false,
      backgroundOpacity: (json['backgroundOpacity'] as num?)?.toDouble() ?? 1.0,
    );
  }
}

class CustomTemplate {
  static const int schemaVersion = 2;

  String id;
  String name;
  String description;
  DateTime createdAt;
  DateTime updatedAt;
  List<StudioPage> pages;
  double gridStep;
  bool snapToGrid;

  /// Runtime-only directory containing template.json and all assets.
  String basePath;

  CustomTemplate({
    required this.id,
    required this.name,
    this.description = '',
    required this.createdAt,
    required this.updatedAt,
    required this.pages,
    this.gridStep = 0.025,
    this.snapToGrid = true,
    this.basePath = '',
  });

  String resolvePath(String relativeOrAbsolute) {
    if (relativeOrAbsolute.isEmpty || relativeOrAbsolute.startsWith('/')) {
      return relativeOrAbsolute;
    }
    return '$basePath/$relativeOrAbsolute';
  }

  Iterable<StudioElement> get allElements sync* {
    for (final page in pages) {
      yield* page.elements;
    }
  }

  List<StudioElement> get dataFields {
    final seen = <String>{};
    return allElements
        .where(
          (e) =>
              e.type.acceptsData && e.keyName.isNotEmpty && seen.add(e.keyName),
        )
        .toList();
  }

  CustomTemplate copy() {
    final copied = CustomTemplate.fromJson(toJson());
    copied.basePath = basePath;
    return copied;
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'id': id,
    'name': name,
    'description': description,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'gridStep': gridStep,
    'snapToGrid': snapToGrid,
    'pages': pages.map((p) => p.toJson()).toList(),
  };

  factory CustomTemplate.fromJson(Map<String, dynamic> json) => CustomTemplate(
    id:
        json['id']?.toString() ??
        DateTime.now().millisecondsSinceEpoch.toString(),
    name: json['name']?.toString() ?? 'Custom Template',
    description: json['description']?.toString() ?? '',
    createdAt:
        DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
        DateTime.now(),
    updatedAt:
        DateTime.tryParse(json['updatedAt']?.toString() ?? '') ??
        DateTime.now(),
    gridStep: (json['gridStep'] as num?)?.toDouble() ?? 0.025,
    snapToGrid: json['snapToGrid'] as bool? ?? true,
    pages: ((json['pages'] as List?) ?? const [])
        .map((p) => StudioPage.fromJson(Map<String, dynamic>.from(p as Map)))
        .toList(),
  );
}
