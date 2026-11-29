import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

import '../models/routine_model.dart';
import '../services/routine_pdf.dart';
import '../services/routine_store.dart';
import '../services/spreadsheet_template_service.dart';
import '../services/studio_data_service.dart';
import '../widgets/color_picker_dialog.dart';
import '../widgets/csv_template_sheet.dart';
import '../widgets/signature_pad_dialog.dart';
import 'preview_screen.dart';

class RoutineFormScreen extends StatefulWidget {
  const RoutineFormScreen({super.key});

  @override
  State<RoutineFormScreen> createState() => _RoutineFormScreenState();
}

class _RoutineFormScreenState extends State<RoutineFormScreen> {
  final _store = RoutineStore();
  late RoutineModel _routine;
  late TextEditingController _publishingDateController;
  late TextEditingController _instituteController;
  late TextEditingController _locationController;
  late TextEditingController _titleController;
  late TextEditingController _courseController;
  late TextEditingController _noticeController;
  late TextEditingController _leftSignerController;
  late TextEditingController _rightSignerController;

  bool _isLoading = true;
  bool _isGenerating = false;
  bool _headerExpanded = false;
  bool _footerExpanded = false;

  @override
  void initState() {
    super.initState();
    _routine = RoutineModel.defaultTemplate();
    _initControllers();
    _loadSavedDraft();
  }

  void _initControllers() {
    _publishingDateController =
        TextEditingController(text: _routine.publishingDate);
    _instituteController =
        TextEditingController(text: _routine.instituteName);
    _locationController =
        TextEditingController(text: _routine.instituteLocation);
    _titleController = TextEditingController(text: _routine.routineTitle);
    _courseController = TextEditingController(text: _routine.courseTitle);
    _noticeController = TextEditingController(text: _routine.noticeText);
    _leftSignerController =
        TextEditingController(text: _routine.leftSignerTitle);
    _rightSignerController =
        TextEditingController(text: _routine.rightSignerTitle);
  }

  void _syncControllersFromModel() {
    _publishingDateController.text = _routine.publishingDate;
    _instituteController.text = _routine.instituteName;
    _locationController.text = _routine.instituteLocation;
    _titleController.text = _routine.routineTitle;
    _courseController.text = _routine.courseTitle;
    _noticeController.text = _routine.noticeText;
    _leftSignerController.text = _routine.leftSignerTitle;
    _rightSignerController.text = _routine.rightSignerTitle;
  }

  void _syncModelFromControllers() {
    _routine.publishingDate = _publishingDateController.text.trim();
    _routine.instituteName = _instituteController.text.trim();
    _routine.instituteLocation = _locationController.text.trim();
    _routine.routineTitle = _titleController.text.trim();
    _routine.courseTitle = _courseController.text.trim();
    _routine.noticeText = _noticeController.text.trim();
    _routine.leftSignerTitle = _leftSignerController.text.trim();
    _routine.rightSignerTitle = _rightSignerController.text.trim();
    _routine.syncRowCells();
  }

  Future<void> _loadSavedDraft() async {
    final active = await _store.loadActive();
    if (!mounted) return;
    if (active != null) {
      setState(() {
        _routine = active;
        _syncControllersFromModel();
        _isLoading = false;
      });
    } else {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _persistDraft() async {
    _syncModelFromControllers();
    await _store.saveActive(_routine);
  }

  @override
  void dispose() {
    _publishingDateController.dispose();
    _instituteController.dispose();
    _locationController.dispose();
    _titleController.dispose();
    _courseController.dispose();
    _noticeController.dispose();
    _leftSignerController.dispose();
    _rightSignerController.dispose();
    super.dispose();
  }

  Future<void> _pickPublishingDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2038),
    );
    if (picked != null) {
      setState(() {
        _publishingDateController.text =
            DateFormat('dd/MM/yyyy').format(picked);
      });
      await _persistDraft();
    }
  }

  Future<void> _editDayAndDate(int rowIndex) async {
    final row = _routine.rows[rowIndex];
    final dayCtrl = TextEditingController(text: row.dayName);
    final dateCtrl = TextEditingController(text: row.classDate);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Day & Class Date'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final d in const [
                  'Saturday',
                  'Sunday',
                  'Monday',
                  'Tuesday',
                  'Wednesday',
                  'Thursday',
                  'Friday',
                ])
                  ActionChip(
                    label: Text(d, style: const TextStyle(fontSize: 11)),
                    onPressed: () => dayCtrl.text = d,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: dayCtrl,
              decoration: const InputDecoration(
                labelText: 'Day Name (e.g. Friday)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: dateCtrl,
              decoration: InputDecoration(
                labelText: 'Class Date (optional, e.g. 04/12/2026)',
                border: const OutlineInputBorder(),
                isDense: true,
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Clear date',
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () => dateCtrl.clear(),
                    ),
                    IconButton(
                      tooltip: 'Pick date',
                      icon: const Icon(Icons.calendar_month, size: 18),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: DateTime.now(),
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2038),
                        );
                        if (picked != null) {
                          dateCtrl.text =
                              DateFormat('dd/MM/yyyy').format(picked);
                          if (dayCtrl.text.trim().isEmpty) {
                            dayCtrl.text = DateFormat('EEEE').format(picked);
                          }
                        }
                      },
                    ),
                  ],
                ),
              ),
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
    );
    if (ok == true) {
      setState(() {
        row.dayName = dayCtrl.text.trim();
        row.classDate = dateCtrl.text.trim();
      });
      await _persistDraft();
    }
    dayCtrl.dispose();
    dateCtrl.dispose();
  }

  Future<void> _editClassSlot(int rowIndex, int colIndex) async {
    final row = _routine.rows[rowIndex];
    final col = _routine.columns[colIndex];
    final cell = row.cells[colIndex];

    final timeCtrl = TextEditingController(text: cell.timeText);
    final bodyCtrl = TextEditingController(text: cell.bodyLines.join('\n'));
    final statusCtrl = TextEditingController(text: cell.statusText);
    var statusColor = cell.statusColorArgb;
    var highlightBg = cell.highlightBgArgb;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      col.isBreak ? Icons.coffee_outlined : Icons.schedule,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${row.dayName}${row.classDate.isNotEmpty ? " (${row.classDate})" : ""} — ${col.header} ${colIndex + 1}',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (!cell.isEmpty)
                      TextButton.icon(
                        onPressed: () {
                          timeCtrl.clear();
                          bodyCtrl.clear();
                          statusCtrl.clear();
                          highlightBg = 0x00FFFFFF;
                          setSheet(() {});
                        },
                        icon: const Icon(Icons.delete_sweep, size: 18, color: Colors.red),
                        label: const Text('Clear', style: TextStyle(color: Colors.red)),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final preset in const [
                      '09.00 am - 10.00 am',
                      '10.00 am - 11.00 am',
                      '11.00 am - 12.00 pm',
                      '12.00 pm - 12.30 pm',
                      '12.30 pm - 01.30 pm',
                      '02.00 pm - 03.00 pm',
                    ])
                      ActionChip(
                        label: Text(preset, style: const TextStyle(fontSize: 11)),
                        onPressed: () => setSheet(() => timeCtrl.text = preset),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: timeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Time Range',
                    hintText: 'e.g. 10.00 am - 11.00 am',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: bodyCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Class / Session / Subject (one per line)',
                    hintText: 'Session 2024/2025\nSession 2025-2026',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final badge in const [
                      'Class',
                      'Practical',
                      'Exam',
                      'Viva',
                      'Break',
                      'Holiday',
                    ])
                      ChoiceChip(
                        label: Text(badge, style: const TextStyle(fontSize: 11)),
                        selected: statusCtrl.text.trim() == badge,
                        onSelected: (sel) => setSheet(() {
                          statusCtrl.text = sel ? badge : '';
                          if (badge == 'Practical') statusColor = 0xFF15803D;
                          if (badge == 'Exam' || badge == 'Viva') statusColor = 0xFF1D4ED8;
                          if (badge == 'Class' || badge == 'Holiday') statusColor = 0xFFFF0000;
                          if (badge == 'Break') statusColor = 0xFFEA580C;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: statusCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Status / Badge Text',
                          hintText: 'e.g. Class (optional)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: () async {
                        final picked = await showColorPickerDialog(
                          ctx,
                          initialArgb: statusColor,
                          title: 'Status Text Color',
                        );
                        if (picked != null) setSheet(() => statusColor = picked);
                      },
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Color(statusColor),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey.shade400),
                        ),
                        child: const Icon(Icons.colorize, color: Colors.white, size: 18),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Text('Cell tint:', style: TextStyle(fontSize: 12)),
                    const SizedBox(width: 8),
                    for (final bg in const [
                      0x00FFFFFF,
                      0xFFFFF7ED,
                      0xFFEFF6FF,
                      0xFFF0FDF4,
                      0xFFFEF2F2,
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: InkWell(
                          onTap: () => setSheet(() => highlightBg = bg),
                          child: Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: bg == 0x00FFFFFF ? Colors.white : Color(bg),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: highlightBg == bg
                                    ? Theme.of(context).colorScheme.primary
                                    : Colors.grey.shade400,
                                width: highlightBg == bg ? 2.5 : 1,
                              ),
                            ),
                            child: bg == 0x00FFFFFF
                                ? const Icon(Icons.block, size: 14, color: Colors.grey)
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(ctx, true),
                    icon: const Icon(Icons.check),
                    label: const Text('Save Slot'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (saved == true) {
      setState(() {
        cell.timeText = timeCtrl.text.trim();
        cell.bodyLines = bodyCtrl.text
            .split('\n')
            .map((l) => l.trim())
            .where((l) => l.isNotEmpty)
            .toList();
        cell.statusText = statusCtrl.text.trim();
        cell.statusColorArgb = statusColor;
        cell.highlightBgArgb = highlightBg;
      });
      await _persistDraft();
    }

    timeCtrl.dispose();
    bodyCtrl.dispose();
    statusCtrl.dispose();
  }

  Future<void> _addDayRow() async {
    _routine.rows.add(
      RoutineRow(
        id: 'row_${DateTime.now().microsecondsSinceEpoch}',
        dayName: 'Sunday',
        classDate: DateFormat('dd/MM/yyyy').format(DateTime.now()),
        cells: List.generate(_routine.columns.length, (_) => RoutineCell()),
      ),
    );
    setState(() {});
    await _persistDraft();
    if (!mounted) return;
    await _editDayAndDate(_routine.rows.length - 1);
  }

  void _duplicateDayRow(int index) {
    final copy = _routine.rows[index].copy()
      ..id = 'row_${DateTime.now().microsecondsSinceEpoch}';
    setState(() {
      _routine.rows.insert(index + 1, copy);
    });
    _persistDraft();
  }

  void _deleteDayRow(int index) {
    if (_routine.rows.length <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Routine must keep at least one day row.')),
      );
      return;
    }
    setState(() {
      _routine.rows.removeAt(index);
    });
    _persistDraft();
  }

  Future<void> _autoGenerateDatedRows() async {
    var startDate = DateTime.now();
    var weeks = 2;
    final selectedWeekdays = <int>{DateTime.friday, DateTime.saturday};
    var copyTemplateRow = true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          title: const Text('Generate Dated Class Rows'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Automatically fills class days & dates while cloning your existing slot timings.',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Start date', style: TextStyle(fontSize: 13)),
                subtitle: Text(DateFormat('dd/MM/yyyy (EEE)').format(startDate)),
                trailing: const Icon(Icons.calendar_month),
                onTap: () async {
                  final p = await showDatePicker(
                    context: ctx,
                    initialDate: startDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2038),
                  );
                  if (p != null) setDialog(() => startDate = p);
                },
              ),
              Row(
                children: [
                  const Text('Weeks:', style: TextStyle(fontSize: 13)),
                  Expanded(
                    child: Slider(
                      value: weeks.toDouble(),
                      min: 1,
                      max: 6,
                      divisions: 5,
                      label: '$weeks week(s)',
                      onChanged: (v) => setDialog(() => weeks = v.round()),
                    ),
                  ),
                  Text('$weeks wk'),
                ],
              ),
              const Text('Class days:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  for (final entry in const {
                    DateTime.saturday: 'Sat',
                    DateTime.sunday: 'Sun',
                    DateTime.monday: 'Mon',
                    DateTime.tuesday: 'Tue',
                    DateTime.wednesday: 'Wed',
                    DateTime.thursday: 'Thu',
                    DateTime.friday: 'Fri',
                  }.entries)
                    FilterChip(
                      label: Text(entry.value, style: const TextStyle(fontSize: 11)),
                      selected: selectedWeekdays.contains(entry.key),
                      onSelected: (sel) => setDialog(() {
                        if (sel) {
                          selectedWeekdays.add(entry.key);
                        } else if (selectedWeekdays.length > 1) {
                          selectedWeekdays.remove(entry.key);
                        }
                      }),
                    ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Copy current classes into matching days', style: TextStyle(fontSize: 12)),
                value: copyTemplateRow,
                onChanged: (v) => setDialog(() => copyTemplateRow = v),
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
              child: const Text('Generate'),
            ),
          ],
        ),
      ),
    );

    if (ok != true) return;

    final existingByDay = <String, RoutineRow>{
      for (final r in _routine.rows) r.dayName.trim().toLowerCase(): r,
    };
    final templateFallback = _routine.rows.isNotEmpty
        ? _routine.rows.first
        : RoutineRow(id: 't', dayName: '', cells: []);

    final generated = <RoutineRow>[];
    final totalDays = weeks * 7;
    for (var offset = 0; offset < totalDays; offset++) {
      final d = startDate.add(Duration(days: offset));
      if (!selectedWeekdays.contains(d.weekday)) continue;
      final dayName = DateFormat('EEEE').format(d);
      final dateStr = DateFormat('dd/MM/yyyy').format(d);
      final source = existingByDay[dayName.toLowerCase()] ?? templateFallback;
      final cells = copyTemplateRow
          ? source.cells.map((c) => c.copy()).toList()
          : List.generate(_routine.columns.length, (_) => RoutineCell());
      generated.add(
        RoutineRow(
          id: 'auto_${d.millisecondsSinceEpoch}',
          dayName: dayName,
          classDate: dateStr,
          cells: cells,
        ),
      );
    }

    if (generated.isNotEmpty) {
      setState(() {
        _routine.rows = generated;
        _routine.syncRowCells();
      });
      await _persistDraft();
    }
  }

  Future<void> _manageColumns() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Schedule Columns (Time & Break)',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      setState(() {
                        _routine.columns.add(
                          RoutineColumn(
                            id: 'time_${DateTime.now().microsecondsSinceEpoch}',
                            header: 'Time',
                            weight: 1.5,
                          ),
                        );
                        _routine.syncRowCells();
                      });
                      setSheet(() {});
                      _persistDraft();
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Time'),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton.icon(
                    onPressed: () {
                      setState(() {
                        _routine.columns.add(
                          RoutineColumn(
                            id: 'break_${DateTime.now().microsecondsSinceEpoch}',
                            header: 'Break',
                            isBreak: true,
                            weight: 0.75,
                          ),
                        );
                        _routine.syncRowCells();
                      });
                      setSheet(() {});
                      _persistDraft();
                    },
                    icon: const Icon(Icons.coffee, size: 16),
                    label: const Text('Break'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _routine.columns.length,
                  itemBuilder: (_, idx) {
                    final col = _routine.columns[idx];
                    return ListTile(
                      dense: true,
                      leading: Icon(col.isBreak ? Icons.coffee : Icons.schedule),
                      title: Text('${idx + 1}. ${col.header}'),
                      subtitle: Text(
                        col.isBreak ? 'Break column' : 'Class Time slot',
                        style: const TextStyle(fontSize: 11),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Rename',
                            icon: const Icon(Icons.edit, size: 18),
                            onPressed: () async {
                              final ctrl = TextEditingController(text: col.header);
                              final renamed = await showDialog<String>(
                                context: ctx,
                                builder: (dCtx) => AlertDialog(
                                  title: const Text('Column Header'),
                                  content: TextField(
                                    controller: ctrl,
                                    decoration: const InputDecoration(
                                      border: OutlineInputBorder(),
                                    ),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(dCtx),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      onPressed: () => Navigator.pop(dCtx, ctrl.text.trim()),
                                      child: const Text('Save'),
                                    ),
                                  ],
                                ),
                              );
                              ctrl.dispose();
                              if (renamed != null && renamed.isNotEmpty) {
                                setState(() => col.header = renamed);
                                setSheet(() {});
                                await _persistDraft();
                              }
                            },
                          ),
                          if (_routine.columns.length > 1)
                            IconButton(
                              tooltip: 'Remove column',
                              icon: const Icon(Icons.delete_outline, color: Colors.red, size: 18),
                              onPressed: () {
                                setState(() {
                                  _routine.columns.removeAt(idx);
                                  for (final r in _routine.rows) {
                                    if (idx < r.cells.length) r.cells.removeAt(idx);
                                  }
                                });
                                setSheet(() {});
                                _persistDraft();
                              },
                            ),
                        ],
                      ),
                    );
                  },
                ),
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
    );
  }

  Future<void> _pickOrDrawSignature({required bool isLeft}) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.draw_outlined),
              title: const Text('Draw signature on pad'),
              onTap: () => Navigator.pop(ctx, 'draw'),
            ),
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: const Text('Pick PNG / JPG image'),
              onTap: () => Navigator.pop(ctx, 'pick'),
            ),
            ListTile(
              leading: const Icon(Icons.restore),
              title: const Text('Use official default signature'),
              onTap: () => Navigator.pop(ctx, 'default'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;

    if (choice == 'default') {
      setState(() {
        if (isLeft) {
          _routine.leftSignaturePath = '';
        } else {
          _routine.rightSignaturePath = '';
        }
      });
      await _persistDraft();
      return;
    }

    String? savedPath;
    if (choice == 'draw') {
      final png = await showSignaturePadDialog(
        context,
        title: isLeft ? 'Admin Coordinator Signature' : 'Coordinator Signature',
      );
      if (png == null) return;
      final appDir = await getApplicationDocumentsDirectory();
      final sigDir = Directory('${appDir.path}/rgen_pro/routine_sigs');
      await sigDir.create(recursive: true);
      final file = File(
        '${sigDir.path}/${isLeft ? 'left' : 'right'}_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(png, flush: true);
      savedPath = file.path;
    } else if (choice == 'pick') {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp'],
      );
      savedPath = res?.files.single.path;
    }

    if (savedPath != null && mounted) {
      setState(() {
        if (isLeft) {
          _routine.leftSignaturePath = savedPath!;
        } else {
          _routine.rightSignaturePath = savedPath!;
        }
      });
      await _persistDraft();
    }
  }

  void _exportCsvTemplate() {
    _syncModelFromControllers();
    final spec = CsvTemplateSpec(
      title: 'Class Routine CSV / Excel Template',
      description:
          'Edit days, class dates, slot times, details (separate multi-lines with | ), and status badges, then import back into Class Routine.',
      baseFilename: 'class_routine',
      subfolder: 'templates',
      headers: _routine.csvHeaders,
      sampleRows: _routine.toCsvRows(),
      columnHints: const {
        'day_name': 'Weekday name (e.g. Friday, Saturday)',
        'class_date': 'Class date (optional, e.g. 04/12/2026)',
        'slot_1_time': 'Time range for slot 1 (e.g. 10.00 am - 11.00 am)',
        'slot_1_details': 'Subjects/sessions separated by |',
        'slot_1_status': 'Badge label (Class, Practical, Exam, etc.)',
      },
    );
    showCsvTemplateExportSheet(context, spec);
  }

  Future<void> _importCsvSchedule() async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv', 'xlsx'],
      );
      final path = res?.files.single.path;
      if (path == null) return;
      final rows = await StudioDataService.readRows(path);
      if (rows.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No rows found in selected file.')),
        );
        return;
      }
      setState(() {
        _routine.applyImportedRows(rows);
      });
      await _persistDraft();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Imported ${_routine.rows.length} class day(s).')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Import failed: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _managePresets() async {
    final presets = await _store.listPresets();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Saved Routine Presets',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        final nameCtrl = TextEditingController(
                          text: 'Routine ${DateFormat('dd MMM').format(DateTime.now())}',
                        );
                        final name = await showDialog<String>(
                          context: ctx,
                          builder: (dCtx) => AlertDialog(
                            title: const Text('Save Routine Preset'),
                            content: TextField(
                              controller: nameCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Preset name',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dCtx),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(dCtx, nameCtrl.text.trim()),
                                child: const Text('Save'),
                              ),
                            ],
                          ),
                        );
                        nameCtrl.dispose();
                        if (name != null && name.isNotEmpty) {
                          _syncModelFromControllers();
                          final copy = _routine.copy()
                            ..id = DateTime.now().millisecondsSinceEpoch.toString()
                            ..presetName = name;
                          await _store.savePreset(copy);
                          presets.clear();
                          presets.addAll(await _store.listPresets());
                          setSheet(() {});
                        }
                      },
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: const Text('Save Current'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      setState(() {
                        _routine = RoutineModel.defaultTemplate(
                          publishingDate: _publishingDateController.text.trim(),
                        );
                        _syncControllersFromModel();
                      });
                      await _persistDraft();
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.restore),
                    label: const Text('Reset Default'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (presets.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No saved presets yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: presets.length,
                    itemBuilder: (_, i) {
                      final p = presets[i];
                      return ListTile(
                        leading: const Icon(Icons.calendar_view_week),
                        title: Text(p.presetName),
                        subtitle: Text('${p.rows.length} days • Pub: ${p.publishingDate}'),
                        onTap: () async {
                          setState(() {
                            _routine = p.copy();
                            _syncControllersFromModel();
                          });
                          await _persistDraft();
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          onPressed: () async {
                            await _store.deletePreset(p.id);
                            presets.removeAt(i);
                            setSheet(() {});
                          },
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _generate() async {
    _syncModelFromControllers();
    final dateStr = _routine.publishingDate.trim();
    if (dateStr.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a publishing date')),
      );
      return;
    }

    setState(() => _isGenerating = true);
    try {
      await _persistDraft();
      final bytes = await RoutinePdfService.generateFromModel(_routine);
      final safeDate = dateStr.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '-');
      final filename = 'Class_Routine_$safeDate.pdf';

      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => PreviewScreen(
            pdfBytes: bytes,
            title: 'Class Routine ($dateStr)',
            filename: filename,
            subfolder: 'routines',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error generating routine: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Class Routine Designer'),
        actions: [
          IconButton(
            tooltip: 'Saved Presets',
            icon: const Icon(Icons.bookmarks_outlined),
            onPressed: _isLoading ? null : _managePresets,
          ),
          IconButton(
            tooltip: 'Export CSV / Excel Template',
            icon: const Icon(Icons.download_for_offline_outlined),
            onPressed: _isLoading ? null : _exportCsvTemplate,
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'import_csv') _importCsvSchedule();
              if (v == 'export_csv') _exportCsvTemplate();
              if (v == 'columns') _manageColumns();
              if (v == 'auto_dates') _autoGenerateDatedRows();
              if (v == 'presets') _managePresets();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'auto_dates',
                child: ListTile(
                  leading: Icon(Icons.date_range),
                  title: Text('Auto-fill class dates'),
                ),
              ),
              PopupMenuItem(
                value: 'columns',
                child: ListTile(
                  leading: Icon(Icons.view_column_outlined),
                  title: Text('Manage time & break columns'),
                ),
              ),
              PopupMenuItem(
                value: 'import_csv',
                child: ListTile(
                  leading: Icon(Icons.upload_file),
                  title: Text('Import schedule CSV / XLSX'),
                ),
              ),
              PopupMenuItem(
                value: 'export_csv',
                child: ListTile(
                  leading: Icon(Icons.table_chart_outlined),
                  title: Text('Export CSV / XLSX template'),
                ),
              ),
              PopupMenuItem(
                value: 'presets',
                child: ListTile(
                  leading: Icon(Icons.bookmarks_outlined),
                  title: Text('Saved presets & reset'),
                ),
              ),
            ],
          ),
        ],
      ),
      body: _isLoading || _isGenerating
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  Text(_isGenerating ? 'Rendering Class Routine PDF...' : 'Loading...'),
                ],
              ),
            )
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    children: [
                      // Publishing Date + Collapsible Header Details
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.school_outlined, color: theme.colorScheme.primary),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _instituteController.text,
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                        ),
                                        Text(
                                          _courseController.text,
                                          style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  TextButton.icon(
                                    onPressed: () => setState(() => _headerExpanded = !_headerExpanded),
                                    icon: Icon(_headerExpanded ? Icons.expand_less : Icons.edit_outlined, size: 18),
                                    label: Text(_headerExpanded ? 'Hide' : 'Edit'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: (_routine.matchesOfficialHeaderAndFooter &&
                                          _routine.matchesOfficialTable)
                                      ? Colors.green.shade50
                                      : Colors.amber.shade50,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: (_routine.matchesOfficialHeaderAndFooter &&
                                            _routine.matchesOfficialTable)
                                        ? Colors.green.shade300
                                        : Colors.amber.shade300,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      (_routine.matchesOfficialHeaderAndFooter &&
                                              _routine.matchesOfficialTable)
                                          ? Icons.verified
                                          : Icons.tune,
                                      size: 16,
                                      color: (_routine.matchesOfficialHeaderAndFooter &&
                                              _routine.matchesOfficialTable)
                                          ? Colors.green.shade800
                                          : Colors.amber.shade900,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        (_routine.matchesOfficialHeaderAndFooter &&
                                                _routine.matchesOfficialTable)
                                            ? 'Exact Official Template Design Active (overlays onto official PDF)'
                                            : 'Custom Schedule Layout Active',
                                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                    if (!(_routine.matchesOfficialHeaderAndFooter &&
                                        _routine.matchesOfficialTable))
                                      TextButton(
                                        style: TextButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(horizontal: 6),
                                          minimumSize: Size.zero,
                                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        onPressed: () async {
                                          setState(() {
                                            _routine = RoutineModel.defaultTemplate(
                                              publishingDate:
                                                  _publishingDateController.text.trim(),
                                            );
                                            _syncControllersFromModel();
                                          });
                                          await _persistDraft();
                                        },
                                        child: const Text('Reset Official', style: TextStyle(fontSize: 11)),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _publishingDateController,
                                onChanged: (_) => _persistDraft(),
                                decoration: InputDecoration(
                                  labelText: 'Publishing Date (DD/MM/YYYY)',
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                  suffixIcon: IconButton(
                                    icon: const Icon(Icons.calendar_month),
                                    onPressed: _pickPublishingDate,
                                  ),
                                ),
                              ),
                              if (_headerExpanded) ...[
                                const SizedBox(height: 10),
                                TextField(
                                  controller: _instituteController,
                                  onChanged: (_) {
                                    setState(() {});
                                    _persistDraft();
                                  },
                                  decoration: const InputDecoration(
                                    labelText: 'Institute Name',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: _locationController,
                                        onChanged: (_) => _persistDraft(),
                                        decoration: const InputDecoration(
                                          labelText: 'Location',
                                          border: OutlineInputBorder(),
                                          isDense: true,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextField(
                                        controller: _titleController,
                                        onChanged: (_) => _persistDraft(),
                                        decoration: const InputDecoration(
                                          labelText: 'Document Title',
                                          border: OutlineInputBorder(),
                                          isDense: true,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: _courseController,
                                  onChanged: (_) {
                                    setState(() {});
                                    _persistDraft();
                                  },
                                  decoration: const InputDecoration(
                                    labelText: 'Course Line',
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Schedule Actions Bar
                      Row(
                        children: [
                          Text(
                            'Class Dates & Schedule (${_routine.rows.length})',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: _manageColumns,
                            icon: const Icon(Icons.view_column, size: 17),
                            label: const Text('Columns', style: TextStyle(fontSize: 12)),
                          ),
                          TextButton.icon(
                            onPressed: _autoGenerateDatedRows,
                            icon: const Icon(Icons.date_range, size: 17),
                            label: const Text('Auto Dates', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),

                      // Editable Day & Class Cards
                      for (var rIdx = 0; rIdx < _routine.rows.length; rIdx++)
                        _buildDayCard(rIdx, theme),

                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _addDayRow,
                              icon: const Icon(Icons.add),
                              label: const Text('Add Class Day / Date'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: _importCsvSchedule,
                            icon: const Icon(Icons.upload_file),
                            label: const Text('Import CSV'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Notice & Signatures Section
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              InkWell(
                                onTap: () => setState(() => _footerExpanded = !_footerExpanded),
                                child: Row(
                                  children: [
                                    const Icon(Icons.draw_outlined, size: 20),
                                    const SizedBox(width: 8),
                                    const Expanded(
                                      child: Text(
                                        'Notice & Signatures (বাংলা + Custom)',
                                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                      ),
                                    ),
                                    Icon(_footerExpanded ? Icons.expand_less : Icons.expand_more),
                                  ],
                                ),
                              ),
                              if (_footerExpanded) ...[
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: _noticeController,
                                        onChanged: (_) => _persistDraft(),
                                        maxLines: 2,
                                        decoration: const InputDecoration(
                                          labelText: 'Notice Text (বাংলা / English)',
                                          border: OutlineInputBorder(),
                                          isDense: true,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    InkWell(
                                      onTap: () async {
                                        final c = await showColorPickerDialog(
                                          context,
                                          initialArgb: _routine.noticeColorArgb,
                                          title: 'Notice Text Color',
                                        );
                                        if (c != null) {
                                          setState(() => _routine.noticeColorArgb = c);
                                          await _persistDraft();
                                        }
                                      },
                                      child: Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          color: Color(_routine.noticeColorArgb),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: const Icon(Icons.palette, color: Colors.white, size: 20),
                                      ),
                                    ),
                                  ],
                                ),
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('Include authority signatures', style: TextStyle(fontSize: 13)),
                                  value: _routine.includeSignatures,
                                  onChanged: (v) {
                                    setState(() => _routine.includeSignatures = v);
                                    _persistDraft();
                                  },
                                ),
                                if (_routine.includeSignatures) ...[
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: _leftSignerController,
                                          onChanged: (_) => _persistDraft(),
                                          decoration: const InputDecoration(
                                            labelText: 'Left Signer Title',
                                            border: OutlineInputBorder(),
                                            isDense: true,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      OutlinedButton(
                                        onPressed: () => _pickOrDrawSignature(isLeft: true),
                                        child: Text(_routine.leftSignaturePath.isEmpty ? 'Default Sig' : 'Custom Sig'),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: _rightSignerController,
                                          onChanged: (_) => _persistDraft(),
                                          decoration: const InputDecoration(
                                            labelText: 'Right Signer Title',
                                            border: OutlineInputBorder(),
                                            isDense: true,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      OutlinedButton(
                                        onPressed: () => _pickOrDrawSignature(isLeft: false),
                                        child: Text(_routine.rightSignaturePath.isEmpty ? 'Default Sig' : 'Custom Sig'),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _generate,
                        icon: const Icon(Icons.picture_as_pdf),
                        label: const Text('Generate & Preview Class Routine', style: TextStyle(fontSize: 15)),
                        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 15)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildDayCard(int rIdx, ThemeData theme) {
    final row = _routine.rows[rIdx];
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _editDayAndDate(rIdx),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.today, size: 16, color: theme.colorScheme.primary),
                        const SizedBox(width: 6),
                        Text(
                          row.dayName.isEmpty ? 'Set Day' : row.dayName,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                        if (row.classDate.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surface,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              row.classDate,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: 4),
                        Icon(Icons.edit, size: 13, color: theme.colorScheme.primary),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Duplicate day row',
                  onPressed: () => _duplicateDayRow(rIdx),
                  icon: const Icon(Icons.copy, size: 18),
                ),
                IconButton(
                  tooltip: 'Delete day row',
                  onPressed: () => _deleteDayRow(rIdx),
                  icon: const Icon(Icons.delete_outline, color: Colors.red, size: 19),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var cIdx = 0; cIdx < _routine.columns.length; cIdx++)
                    _buildSlotChip(rIdx, cIdx, theme),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSlotChip(int rIdx, int cIdx, ThemeData theme) {
    final col = _routine.columns[cIdx];
    final cell = _routine.rows[rIdx].cells[cIdx];
    final empty = cell.isEmpty;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _editClassSlot(rIdx, cIdx),
        child: Container(
          width: col.isBreak ? 115 : 155,
          height: 100,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: empty
                ? theme.colorScheme.surfaceContainerLowest
                : (cell.highlightBgArgb != 0x00FFFFFF
                    ? Color(cell.highlightBgArgb)
                    : theme.colorScheme.surfaceContainerLow),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: empty
                  ? theme.colorScheme.outlineVariant
                  : theme.colorScheme.primary.withValues(alpha: 0.45),
            ),
          ),
          child: empty
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      col.isBreak ? Icons.coffee_outlined : Icons.add_circle_outline,
                      size: 20,
                      color: Colors.grey,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${col.header} ${cIdx + 1}',
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                      textAlign: TextAlign.center,
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (cell.timeText.isNotEmpty)
                      Text(
                        cell.timeText,
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    for (final line in cell.bodyLines.take(2))
                      Text(
                        line,
                        style: const TextStyle(fontSize: 10.5),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    if (cell.bodyLines.length > 2)
                      Text(
                        '+${cell.bodyLines.length - 2} more',
                        style: const TextStyle(fontSize: 9, color: Colors.grey),
                      ),
                    if (cell.statusText.isNotEmpty)
                      Text(
                        cell.statusText,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: Color(cell.statusColorArgb),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
