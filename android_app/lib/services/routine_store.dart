import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/routine_model.dart';

/// Offline JSON persistence for saved Class Routine drafts and presets.
class RoutineStore {
  Future<Directory> get _dir async {
    final appDir = await getApplicationDocumentsDirectory();
    final dir = Directory('${appDir.path}/rgen_pro/routines');
    await dir.create(recursive: true);
    return dir;
  }

  Future<File> get _activeFile async {
    final dir = await _dir;
    return File('${dir.path}/active_routine.json');
  }

  Future<RoutineModel?> loadActive() async {
    try {
      final file = await _activeFile;
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      return RoutineModel.fromJson(Map<String, dynamic>.from(decoded as Map));
    } catch (_) {
      return null;
    }
  }

  Future<void> saveActive(RoutineModel routine) async {
    final file = await _activeFile;
    await file.writeAsString(routine.toPrettyJson(), flush: true);
  }

  Future<List<RoutineModel>> listPresets() async {
    final dir = await _dir;
    final list = <RoutineModel>[];
    await for (final entity in dir.list()) {
      if (entity is! File) continue;
      if (!entity.path.endsWith('.json') ||
          entity.uri.pathSegments.last == 'active_routine.json') {
        continue;
      }
      try {
        final decoded = jsonDecode(await entity.readAsString());
        list.add(
          RoutineModel.fromJson(Map<String, dynamic>.from(decoded as Map)),
        );
      } catch (_) {}
    }
    list.sort((a, b) => a.presetName.compareTo(b.presetName));
    return list;
  }

  Future<void> savePreset(RoutineModel routine) async {
    final dir = await _dir;
    final cleanId = routine.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final file = File('${dir.path}/preset_$cleanId.json');
    await file.writeAsString(routine.toPrettyJson(), flush: true);
  }

  Future<void> deletePreset(String id) async {
    final dir = await _dir;
    final cleanId = id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final file = File('${dir.path}/preset_$cleanId.json');
    if (await file.exists()) await file.delete();
  }
}
