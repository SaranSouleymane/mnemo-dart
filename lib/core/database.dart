import 'package:sembast/sembast.dart';

import 'db_factory.dart';

/// Petite couche au-dessus de Sembast.
///
/// Pourquoi Sembast : base NoSQL en pur Dart, sans dépendance native, qui
/// fonctionne sur Android ET dans le navigateur (utile pour prévisualiser).
/// Les documents sont de simples maps JSON, donc l'export JSON est direct.
class AppDatabase {
  Database? _database;

  final StoreRef<String, Map<String, Object?>> sources = StoreRef('sources');
  final StoreRef<String, Map<String, Object?>> sets = StoreRef('study_sets');
  final StoreRef<String, Map<String, Object?>> tasks = StoreRef('plan_tasks');
  final StoreRef<String, Map<String, Object?>> exams = StoreRef('exams');
  final StoreRef<String, Map<String, Object?>> logs = StoreRef('logs');
  final StoreRef<String, Map<String, Object?>> sessions = StoreRef(
    'session_progress',
  );
  final StoreRef<String, Map<String, Object?>> sourceParts = StoreRef(
    'source_parts',
  );
  final StoreRef<String, Map<String, Object?>> readingProgress = StoreRef(
    'reading_progress',
  );

  bool get isOpen => _database != null;

  Future<void> open() async {
    _database ??= await openAppDatabase();
  }

  Future<List<Map<String, Object?>>> readAll(
    StoreRef<String, Map<String, Object?>> store,
  ) async {
    final records = await store.find(_database!);
    return records
        .map((record) => Map<String, Object?>.from(record.value))
        .toList();
  }

  Future<void> put(
    StoreRef<String, Map<String, Object?>> store,
    String id,
    Map<String, Object?> value,
  ) async {
    await store.record(id).put(_database!, value);
  }

  Future<void> remove(
    StoreRef<String, Map<String, Object?>> store,
    String id,
  ) async {
    await store.record(id).delete(_database!);
  }

  Future<List<Map<String, Object?>>> readByField(
    StoreRef<String, Map<String, Object?>> store,
    String field,
    Object? value,
  ) async {
    final records = await store.find(
      _database!,
      finder: Finder(filter: Filter.equals(field, value)),
    );
    return records
        .map((record) => Map<String, Object?>.from(record.value))
        .toList();
  }

  Future<void> removeByField(
    StoreRef<String, Map<String, Object?>> store,
    String field,
    Object? value,
  ) async {
    await store.delete(
      _database!,
      finder: Finder(filter: Filter.equals(field, value)),
    );
  }

  Future<void> replaceAll(
    StoreRef<String, Map<String, Object?>> store,
    List<Map<String, Object?>> values,
  ) async {
    await _database!.transaction((transaction) async {
      await store.delete(transaction);
      for (final value in values) {
        final id = (value['id'] ?? '').toString();
        if (id.isNotEmpty) {
          await store.record(id).put(transaction, value);
        }
      }
    });
  }

  Future<void> clearAll() async {
    for (final store in [
      sources,
      sets,
      tasks,
      exams,
      logs,
      sessions,
      sourceParts,
      readingProgress,
    ]) {
      await store.delete(_database!);
    }
  }
}
