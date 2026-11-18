import 'dart:async';

import 'package:quiz_rooms_admin/backend/admin_backend.dart';

/// In-memory [AdminBackend] for widget tests. Records every write.
class FakeBackend implements AdminBackend {
  FakeBackend({
    this.user,
    this.permissions = const [],
    this.isOwner = false,
    Map<String, List<DbRow>>? tables,
  }) : tables = tables ?? {};

  AdminUser? user;
  List<String> permissions;
  bool isOwner;
  final Map<String, List<DbRow>> tables;
  final List<String> writes = [];
  final List<(String, Uri)> sentLinks = [];
  final Map<String, Object? Function(Map<String, Object?>)> functions = {};
  final _users = StreamController<AdminUser?>.broadcast();
  int _ids = 0;

  void signIn(AdminUser u) {
    user = u;
    _users.add(u);
  }

  @override
  String get name => 'Fake';

  @override
  Future<void> init() async {}

  @override
  AdminUser? get currentUser => user;

  @override
  Stream<AdminUser?> get userChanges => _users.stream;

  @override
  Future<void> sendSignInLink(String email, Uri redirectTo) async {
    sentLinks.add((email, redirectTo));
  }

  final List<Uri> googleRedirects = [];

  @override
  Future<void> signInWithGoogle(Uri redirectTo) async {
    googleRedirects.add(redirectTo);
  }

  @override
  Future<void> signOut() async {
    user = null;
    _users.add(null);
  }

  bool _matches(DbRow row, Map<String, Object?> where) =>
      where.entries.every((e) => row[e.key] == e.value);

  @override
  Future<List<DbRow>> fetch(
    String table, {
    String columns = '*',
    Map<String, Object?> where = const {},
    Map<String, String> contains = const {},
    Map<String, List<Object>> inList = const {},
    List<OrderBy> orderBy = const [],
    int? limit,
    int offset = 0,
  }) async {
    final rows = [
      for (final r in tables[table] ?? const <DbRow>[])
        if (_matches(r, where) &&
            inList.entries.every((e) => e.value.contains(r[e.key])) &&
            contains.entries.every(
              (e) =>
                  '${r[e.key]}'.toLowerCase().contains(e.value.toLowerCase()),
            ))
          Map<String, dynamic>.of(r),
    ];
    final paged = rows.skip(offset);
    return (limit == null ? paged : paged.take(limit)).toList();
  }

  final Map<String, List<int>> files = {};

  @override
  Future<String> uploadFile(
    String bucket,
    String path,
    List<int> bytes, {
    required String contentType,
  }) async {
    writes.add('upload $bucket/$path $contentType');
    files['$bucket/$path'] = bytes;
    return fileUrl(bucket, path);
  }

  @override
  String fileUrl(String bucket, String path) =>
      'https://files.test/$bucket/$path';

  @override
  Future<DbRow> insert(String table, DbRow values) async {
    writes.add('insert $table $values');
    final row = {'id': 'id-${_ids++}', ...values};
    (tables[table] ??= []).add(row);
    return row;
  }

  @override
  Future<void> upsert(
    String table,
    List<DbRow> values, {
    required String onConflict,
  }) async {
    writes.add('upsert $table $values');
    final keys = onConflict.split(',');
    final rows = tables[table] ??= [];
    for (final v in values) {
      final i = rows.indexWhere((r) => keys.every((k) => r[k] == v[k]));
      if (i < 0) {
        rows.add(v);
      } else {
        rows[i] = {...rows[i], ...v};
      }
    }
  }

  @override
  Future<void> update(
    String table,
    Map<String, Object?> where,
    DbRow values,
  ) async {
    writes.add('update $table $where $values');
    final rows = tables[table] ?? [];
    for (var i = 0; i < rows.length; i++) {
      if (_matches(rows[i], where)) rows[i] = {...rows[i], ...values};
    }
  }

  @override
  Future<void> remove(String table, Map<String, Object?> where) async {
    writes.add('remove $table $where');
    tables[table]?.removeWhere((r) => _matches(r, where));
  }

  @override
  Future<Object?> callFunction(
    String function, [
    Map<String, Object?> params = const {},
  ]) async {
    switch (function) {
      case 'my_permissions':
        return permissions;
      case 'is_owner':
        return isOwner;
    }
    if (function == 'admin_question_search' &&
        !functions.containsKey(function)) {
      final filters = (params['filters'] as Map? ?? const {})
          .cast<String, Object?>();
      final modes = tables['question_modes'] ?? const <DbRow>[];
      final rows = [
        for (final q in tables['questions'] ?? const <DbRow>[])
          if ((filters['status'] == null || q['status'] == filters['status']) &&
              (filters['category_id'] == null ||
                  q['category_id'] == filters['category_id']) &&
              (filters['format_key'] == null ||
                  q['format_key'] == filters['format_key']) &&
              (filters['level'] == null || q['level'] == filters['level']) &&
              (filters['mode_id'] == null ||
                  modes.any(
                    (m) =>
                        m['question_id'] == q['id'] &&
                        m['mode_id'] == filters['mode_id'],
                  )) &&
              (filters['search'] == null ||
                  '${q['prompt']}'.contains('${filters['search']}')))
            {
              ...q,
              'mode_ids': [
                for (final m in modes)
                  if (m['question_id'] == q['id']) m['mode_id'],
              ],
            },
      ];
      return {'total': rows.length, 'rows': rows};
    }
    final f = functions[function];
    if (f == null) throw BackendFailure('no fake for $function');
    writes.add('call $function $params');
    return f(params);
  }
}
