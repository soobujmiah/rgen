import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Opens a smooth vector signature drawing pad and returns a transparent PNG
/// ready to embed in Custom Studio templates or Class Routines.
Future<Uint8List?> showSignaturePadDialog(
  BuildContext context, {
  String title = 'Draw Signature / Stamp',
}) {
  return showDialog<Uint8List>(
    context: context,
    builder: (_) => _SignaturePadDialog(title: title),
  );
}

class _Stroke {
  final List<Offset> points;
  final Color color;
  final double width;

  _Stroke({
    required this.points,
    required this.color,
    required this.width,
  });
}

class _SignaturePadDialog extends StatefulWidget {
  final String title;

  const _SignaturePadDialog({required this.title});

  @override
  State<_SignaturePadDialog> createState() => _SignaturePadDialogState();
}

class _SignaturePadDialogState extends State<_SignaturePadDialog> {
  final List<_Stroke> _strokes = [];
  Color _penColor = const Color(0xFF111827);
  double _strokeWidth = 3.2;
  Size _canvasSize = const Size(320, 180);
  bool _exporting = false;

  void _startStroke(Offset localPosition) {
    setState(() {
      _strokes.add(
        _Stroke(
          points: [localPosition],
          color: _penColor,
          width: _strokeWidth,
        ),
      );
    });
  }

  void _appendStroke(Offset localPosition) {
    if (_strokes.isEmpty) return;
    setState(() {
      _strokes.last.points.add(localPosition);
    });
  }

  Future<void> _exportPng() async {
    if (_strokes.isEmpty) return;
    setState(() => _exporting = true);
    try {
      const exportScale = 3.0;
      final outW = (_canvasSize.width * exportScale).round().clamp(200, 2000);
      final outH = (_canvasSize.height * exportScale).round().clamp(120, 1200);
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.scale(exportScale, exportScale);

      for (final stroke in _strokes) {
        final paint = ui.Paint()
          ..color = stroke.color
          ..strokeWidth = stroke.width
          ..strokeCap = ui.StrokeCap.round
          ..strokeJoin = ui.StrokeJoin.round
          ..style = ui.PaintingStyle.stroke
          ..isAntiAlias = true;
        if (stroke.points.length == 1) {
          canvas.drawPoints(
            ui.PointMode.points,
            stroke.points,
            paint..strokeWidth = stroke.width * 1.2,
          );
        } else {
          final path = ui.Path()
            ..moveTo(stroke.points.first.dx, stroke.points.first.dy);
          for (var i = 1; i < stroke.points.length; i++) {
            final p0 = stroke.points[i - 1];
            final p1 = stroke.points[i];
            final mid = Offset((p0.dx + p1.dx) / 2, (p0.dy + p1.dy) / 2);
            path.quadraticBezierTo(p0.dx, p0.dy, mid.dx, mid.dy);
          }
          path.lineTo(stroke.points.last.dx, stroke.points.last.dy);
          canvas.drawPath(path, paint);
        }
      }

      final picture = recorder.endRecording();
      final image = await picture.toImage(outW, outH);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      if (!mounted) return;
      Navigator.pop(context, byteData?.buffer.asUint8List());
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Text('Ink:', style: TextStyle(fontSize: 12)),
                const SizedBox(width: 8),
                for (final c in const [
                  Color(0xFF111827),
                  Color(0xFF1E3A8A),
                  Color(0xFF1D4ED8),
                  Color(0xFF7F1D1D),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      onTap: () => setState(() => _penColor = c),
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: c,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _penColor == c
                                ? Theme.of(context).colorScheme.primary
                                : Colors.grey.shade400,
                            width: _penColor == c ? 2.5 : 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                const Spacer(),
                IconButton(
                  tooltip: 'Undo stroke',
                  onPressed: _strokes.isEmpty
                      ? null
                      : () => setState(() => _strokes.removeLast()),
                  icon: const Icon(Icons.undo, size: 20),
                ),
                IconButton(
                  tooltip: 'Clear',
                  onPressed: _strokes.isEmpty
                      ? null
                      : () => setState(() => _strokes.clear()),
                  icon: const Icon(Icons.delete_outline, size: 20),
                ),
              ],
            ),
            Row(
              children: [
                const Text('Thickness', style: TextStyle(fontSize: 11)),
                Expanded(
                  child: Slider(
                    value: _strokeWidth,
                    min: 1.5,
                    max: 7.0,
                    divisions: 11,
                    onChanged: (v) => setState(() => _strokeWidth = v),
                  ),
                ),
              ],
            ),
            Container(
              height: 185,
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade400),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  _canvasSize = Size(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  return GestureDetector(
                    onPanStart: (d) => _startStroke(d.localPosition),
                    onPanUpdate: (d) => _appendStroke(d.localPosition),
                    child: CustomPaint(
                      painter: _SignaturePainter(strokes: _strokes),
                      child: _strokes.isEmpty
                          ? const Center(
                              child: Text(
                                'Sign here with finger or stylus',
                                style: TextStyle(
                                  color: Colors.black38,
                                  fontSize: 12,
                                ),
                              ),
                            )
                          : null,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _exporting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _strokes.isEmpty || _exporting ? null : _exportPng,
          icon: const Icon(Icons.check),
          label: const Text('Use Signature'),
        ),
      ],
    );
  }
}

class _SignaturePainter extends CustomPainter {
  final List<_Stroke> strokes;

  const _SignaturePainter({required this.strokes});

  @override
  void paint(Canvas canvas, Size size) {
    final baselinePaint = Paint()
      ..color = Colors.grey.shade300
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(20, size.height * 0.78),
      Offset(size.width - 20, size.height * 0.78),
      baselinePaint,
    );

    for (final stroke in strokes) {
      final paint = Paint()
        ..color = stroke.color
        ..strokeWidth = stroke.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (stroke.points.length == 1) {
        canvas.drawPoints(
          ui.PointMode.points,
          stroke.points,
          paint..strokeWidth = stroke.width * 1.2,
        );
      } else {
        final path = Path()
          ..moveTo(stroke.points.first.dx, stroke.points.first.dy);
        for (var i = 1; i < stroke.points.length; i++) {
          final p0 = stroke.points[i - 1];
          final p1 = stroke.points[i];
          final mid = Offset((p0.dx + p1.dx) / 2, (p0.dy + p1.dy) / 2);
          path.quadraticBezierTo(p0.dx, p0.dy, mid.dx, mid.dy);
        }
        path.lineTo(stroke.points.last.dx, stroke.points.last.dy);
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}
