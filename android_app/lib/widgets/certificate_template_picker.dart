import 'package:flutter/material.dart';

import '../models/certificate_model.dart';

/// Template choice plus the seal / signature switches, shared by the single
/// and bulk certificate screens. The switches only appear for the scan
/// template; the classic template always carries both.
class CertificateTemplatePicker extends StatelessWidget {
  final String template;
  final bool includeSeal;
  final bool includeSignature;
  final bool includeSerial;
  final bool includeDate;
  final bool enabled;
  final ValueChanged<String> onTemplateChanged;
  final ValueChanged<bool> onSealChanged;
  final ValueChanged<bool> onSignatureChanged;
  final ValueChanged<bool> onSerialChanged;
  final ValueChanged<bool> onDateChanged;

  const CertificateTemplatePicker({
    super.key,
    required this.template,
    required this.includeSeal,
    required this.includeSignature,
    required this.includeSerial,
    required this.includeDate,
    required this.onTemplateChanged,
    required this.onSealChanged,
    required this.onSignatureChanged,
    required this.onSerialChanged,
    required this.onDateChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final bool scan = template == CertificateTemplates.scanUhfpo;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Template', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final id in const [
                  CertificateTemplates.classic,
                  CertificateTemplates.scanUhfpo,
                ])
                  ChoiceChip(
                    label: Text(CertificateTemplates.label(id)),
                    selected: template == id,
                    onSelected: enabled ? (_) => onTemplateChanged(id) : null,
                  ),
              ],
            ),
            if (scan) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Include seal'),
                subtitle: const Text('Off: space left for a wet seal'),
                value: includeSeal,
                onChanged: enabled ? onSealChanged : null,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Include signature'),
                subtitle: const Text('Off: space left for a hand signature'),
                value: includeSignature,
                onChanged: enabled ? onSignatureChanged : null,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Print serial number'),
                subtitle: const Text('Off: "SL. No:" is left blank to fill by hand'),
                value: includeSerial,
                onChanged: enabled ? onSerialChanged : null,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Print date'),
                subtitle: const Text('Off: the dotted line is left blank to fill by hand'),
                value: includeDate,
                onChanged: enabled ? onDateChanged : null,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
