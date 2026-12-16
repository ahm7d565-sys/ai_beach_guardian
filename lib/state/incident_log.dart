import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/incident.dart';

/// The saved incidents, newest first: a JSON file plus one PNG per thumbnail.
class IncidentLog extends ChangeNotifier {
  IncidentLog({Future<Directory> Function()? directory})
    : _directoryProvider = directory ?? _appDirectory {
    _enqueue(_load);
  }

  /// Older entries are dropped, to bound storage.
  static const int maxEntries = 200;

  final Future<Directory> Function() _directoryProvider;
  Directory? _directory;
  List<Incident> _entries = const [];

  /// Serializes file access. Loading is always first.
  Future<void> _pending = Future.value();

  List<Incident> get entries => _entries;

  /// The signed-in account, stamped on new entries; null for a guest.
  String? ownerUid;

  /// Completes when everything requested so far has reached the disk.
  Future<void> get settled => _pending;

  /// The saved frame of [incident], or null.
  File? thumbnailFile(Incident incident) {
    final directory = _directory;
    final name = incident.thumbnail;
    return directory == null || name == null
        ? null
        : File('${directory.path}/$name');
  }

  /// Adds [incident] with its captured frame, if there is one. The entry is
  /// saved even when the picture cannot be.
  Future<void> add(Incident incident, {Future<Uint8List?>? thumbnail}) {
    // It may fail while earlier writes are still queued; handled below.
    thumbnail?.ignore();
    final owner = ownerUid;
    return _enqueue(() async {
      // Listed first, so it shows even if storage fails.
      _setEntries([incident.copyWith(ownerUid: owner), ..._entries]);
      final directory = _directory;
      if (directory == null) return;
      await _save();
      try {
        final png = await thumbnail;
        if (png == null) return;
        final name = '${incident.id}.png';
        await File('${directory.path}/$name').writeAsBytes(png, flush: true);
        _setEntries([
          for (final e in _entries)
            e.id == incident.id ? e.withThumbnail(name) : e,
        ]);
        await _save();
      } catch (error) {
        debugPrint('Could not save the incident picture: $error');
      }
    });
  }

  /// Marks the alarm as acknowledged. Only a change is sent to the cloud again.
  Future<void> resolve(String id) => _change(
    id,
    (e) => e.status == IncidentStatus.resolved
        ? e
        : e.copyWith(status: IncidentStatus.resolved, synced: false),
  );

  /// The cloud has [sent]. Ignored when the entry has changed since.
  Future<void> markSynced(Incident sent) => _change(
    sent.id,
    (e) => e.status == sent.status && !e.synced ? e.copyWith(synced: true) : e,
  );

  Future<void> _change(String id, Incident Function(Incident) change) =>
      _enqueue(() async {
        final next = [for (final e in _entries) e.id == id ? change(e) : e];
        if (listEquals(next, _entries)) return;
        _setEntries(next);
        await _save();
      });

  /// Deletes the entries that pass [where], or all of them.
  Future<void> clear({bool Function(Incident)? where}) => _enqueue(() async {
    final removed = [..._entries.where(where ?? (_) => true)];
    _setEntries([
      for (final e in _entries)
        if (!removed.contains(e)) e,
    ]);
    await _save();
    for (final incident in removed) {
      await _delete(incident);
    }
  });

  Future<void> _enqueue(Future<void> Function() action) =>
      _pending = _pending.then((_) async {
        try {
          await action();
        } catch (error) {
          // The log must never take monitoring down with it.
          debugPrint('Incident log failed: $error');
        }
      });

  void _setEntries(List<Incident> entries) {
    _entries = List.unmodifiable(entries.take(maxEntries));
    notifyListeners();
    for (final dropped in entries.skip(maxEntries)) {
      _delete(dropped);
    }
  }

  Future<void> _load() async {
    final directory = await _directoryProvider();
    await directory.create(recursive: true);
    _directory = directory;
    final file = _indexFile(directory);
    if (!await file.exists()) return;
    final entries = <Incident>[];
    try {
      for (final item in jsonDecode(await file.readAsString()) as List) {
        try {
          entries.add(Incident.fromJson((item as Map).cast<String, Object?>()));
        } catch (error) {
          debugPrint('Skipped an unreadable incident: $error');
        }
      }
    } catch (error) {
      // Kept aside rather than overwritten by the next incident.
      debugPrint('Incident log is unreadable: $error');
      await file.rename('${file.path}.bad');
    }
    _setEntries(entries);
  }

  Future<void> _save() async {
    final directory = _directory;
    if (directory == null) return;
    final file = _indexFile(directory);
    // Written aside and renamed, so a crash cannot truncate the log.
    final next = File('${file.path}.tmp');
    await next.writeAsString(
      jsonEncode([for (final e in _entries) e.toJson()]),
      flush: true,
    );
    await next.rename(file.path);
  }

  Future<void> _delete(Incident incident) async {
    try {
      await thumbnailFile(incident)?.delete();
    } on FileSystemException {
      // Already gone.
    }
  }

  static File _indexFile(Directory directory) =>
      File('${directory.path}/incidents.json');

  static Future<Directory> _appDirectory() async =>
      Directory('${(await getApplicationDocumentsDirectory()).path}/incidents');
}
