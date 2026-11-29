import 'package:flutter/material.dart';

/// Opens a color picker dialog supporting curated presets, transparent option,
/// RGB channel sliders, and direct `#RRGGBB` / `#AARRGGBB` hex input.
Future<int?> showColorPickerDialog(
  BuildContext context, {
  required int initialArgb,
  bool allowTransparent = false,
  String title = 'Choose color',
}) {
  return showDialog<int>(
    context: context,
    builder: (_) => _ColorPickerDialog(
      initialArgb: initialArgb,
      allowTransparent: allowTransparent,
      title: title,
    ),
  );
}

class _ColorPickerDialog extends StatefulWidget {
  final int initialArgb;
  final bool allowTransparent;
  final String title;

  const _ColorPickerDialog({
    required this.initialArgb,
    required this.allowTransparent,
    required this.title,
  });

  @override
  State<_ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<_ColorPickerDialog> {
  static const List<int> _swatches = [
    0xFF000000,
    0xFF333333,
    0xFF64748B,
    0xFFFFFFFF,
    0xFFB00020,
    0xFFDC2626,
    0xFFEA580C,
    0xFFD4AF37,
    0xFF15803D,
    0xFF0D9488,
    0xFF0070C0,
    0xFF1D4ED8,
    0xFF4527A0,
    0xFF7E22CE,
    0xFF8B5A2B,
    0xFFBE185D,
  ];

  late int _a;
  late int _r;
  late int _g;
  late int _b;
  late final TextEditingController _hexController;

  int get _argb => ((_a & 0xFF) << 24) | ((_r & 0xFF) << 16) | ((_g & 0xFF) << 8) | (_b & 0xFF);

  @override
  void initState() {
    super.initState();
    _setFromArgb(widget.initialArgb);
    _hexController = TextEditingController(text: _formatHex(_argb));
  }

  void _setFromArgb(int argb) {
    _a = (argb >> 24) & 0xFF;
    _r = (argb >> 16) & 0xFF;
    _g = (argb >> 8) & 0xFF;
    _b = argb & 0xFF;
    if (!widget.allowTransparent && _a == 0) _a = 255;
  }

  String _formatHex(int argb) {
    final rgb = (argb & 0x00FFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
    return '#$rgb';
  }

  void _syncHex() {
    _hexController.text = _formatHex(_argb);
  }

  void _parseHex(String raw) {
    final clean = raw.trim().replaceFirst('#', '');
    if (clean.length == 6) {
      final v = int.tryParse(clean, radix: 16);
      if (v != null) {
        setState(() {
          _a = 255;
          _r = (v >> 16) & 0xFF;
          _g = (v >> 8) & 0xFF;
          _b = v & 0xFF;
        });
      }
    } else if (clean.length == 8) {
      final v = int.tryParse(clean, radix: 16);
      if (v != null) {
        setState(() => _setFromArgb(v));
      }
    }
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: _a == 0 ? Colors.grey.shade200 : Color(_argb),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.grey.shade400),
                  ),
                  child: _a == 0
                      ? const Icon(Icons.block, color: Colors.red)
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _hexController,
                    decoration: const InputDecoration(
                      labelText: 'Hex (#RRGGBB)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: _parseHex,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (widget.allowTransparent)
                  InkWell(
                    onTap: () {
                      setState(() {
                        _a = 0;
                        _r = 255;
                        _g = 255;
                        _b = 255;
                        _hexController.text = '#00FFFFFF';
                      });
                    },
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: _a == 0
                              ? Theme.of(context).colorScheme.primary
                              : Colors.grey.shade400,
                          width: _a == 0 ? 2.5 : 1,
                        ),
                      ),
                      child: const Icon(Icons.format_color_reset, size: 16),
                    ),
                  ),
                for (final c in _swatches)
                  InkWell(
                    onTap: () {
                      setState(() {
                        _setFromArgb(c);
                        _syncHex();
                      });
                    },
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Color(c),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: _argb == c
                              ? Theme.of(context).colorScheme.primary
                              : Colors.grey.shade400,
                          width: _argb == c ? 2.5 : 1,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            _channelSlider('R', _r, Colors.red, (v) => _r = v),
            _channelSlider('G', _g, Colors.green, (v) => _g = v),
            _channelSlider('B', _b, Colors.blue, (v) => _b = v),
            if (widget.allowTransparent)
              _channelSlider('A', _a, Colors.blueGrey, (v) => _a = v),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _argb),
          child: const Text('Select'),
        ),
      ],
    );
  }

  Widget _channelSlider(
    String label,
    int value,
    Color activeColor,
    ValueChanged<int> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 20,
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.toDouble(),
            min: 0,
            max: 255,
            activeColor: activeColor,
            onChanged: (v) {
              setState(() {
                onChanged(v.round());
                if (label != 'A' && _a == 0) _a = 255;
                _syncHex();
              });
            },
          ),
        ),
        SizedBox(
          width: 30,
          child: Text(
            value.toString(),
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 11),
          ),
        ),
      ],
    );
  }
}
