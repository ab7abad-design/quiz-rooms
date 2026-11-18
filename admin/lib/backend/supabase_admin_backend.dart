import 'dart:async';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_backend.dart';
import 'backend_config.dart';

/// [AdminBackend] on Supabase. All Supabase-specific dashboard code lives here.
class SupabaseAdminBackend implements AdminBackend {
  SupabaseAdminBackend(this._config);

  final BackendConfig _config;

  SupabaseClient get _db => Supabase.instance.client;

  @override
  String get name => 'Supabase';

  @override
  Future<void> init() async {
    await Supabase.initialize(
      url: _config.url,
      publishableKey: _config.publicKey,
    );
  }

  @override
  AdminUser? get currentUser => _toUser(_db.auth.currentUser);

  @override
  Stream<AdminUser?> get userChanges =>
      _db.auth.onAuthStateChange.map((s) => _toUser(s.session?.user));

  AdminUser? _toUser(User? u) =>
      u == null ? null : AdminUser(id: u.id, email: u.email);

  @override
  Future<void> sendSignInLink(String email, Uri redirectTo) => _guard(
    () => _db.auth.signInWithOtp(
      email: email,
      emailRedirectTo: redirectTo.toString(),
    ),
  );

  @override
  Future<void> signInWithGoogle(Uri redirectTo) => _guard(
    () => _db.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: redirectTo.toString(),
      // Same tab: the dashboard reloads signed in.
      authScreenLaunchMode: LaunchMode.platformDefault,
    ),
  );

  @override
  Future<void> signOut() => _guard(() => _db.auth.signOut());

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
  }) => _guard(() async {
    var filtered = _filter(
      _db.from(table).select(columns),
      where,
      required: false,
    );
    for (final e in contains.entries) {
      // Escape LIKE wildcards so the text is matched literally.
      final text = e.value.replaceAllMapped(
        RegExp(r'[%_\\]'),
        (m) => '\\${m[0]}',
      );
      filtered = filtered.ilike(e.key, '%$text%');
    }
    for (final e in inList.entries) {
      filtered = filtered.inFilter(e.key, e.value);
    }
    PostgrestTransformBuilder<List<DbRow>> q = filtered;
    for (final o in orderBy) {
      q = q.order(o.column, ascending: o.ascending);
    }
    if (limit != null) q = q.range(offset, offset + limit - 1);
    return await q;
  });

  @override
  Future<String> uploadFile(
    String bucket,
    String path,
    List<int> bytes, {
    required String contentType,
  }) => _guard(() async {
    await _db.storage
        .from(bucket)
        .uploadBinary(
          path,
          Uint8List.fromList(bytes),
          fileOptions: FileOptions(contentType: contentType, upsert: false),
        );
    return fileUrl(bucket, path);
  });

  @override
  String fileUrl(String bucket, String path) =>
      _db.storage.from(bucket).getPublicUrl(path);

  @override
  Future<DbRow> insert(String table, DbRow values) =>
      _guard(() => _db.from(table).insert(values).select().single());

  @override
  Future<void> upsert(
    String table,
    List<DbRow> values, {
    required String onConflict,
  }) => _guard(() => _db.from(table).upsert(values, onConflict: onConflict));

  @override
  Future<void> update(String table, Map<String, Object?> where, DbRow values) =>
      _guard(() => _filter(_db.from(table).update(values), where));

  @override
  Future<void> remove(String table, Map<String, Object?> where) =>
      _guard(() => _filter(_db.from(table).delete(), where));

  @override
  Future<Object?> callFunction(
    String function, [
    Map<String, Object?> params = const {},
  ]) => _guard(() async => await _db.rpc(function, params: params));

  /// Applies equality filters. Updates and deletes must name at least one
  /// column so a missing filter can never touch a whole table.
  PostgrestFilterBuilder<T> _filter<T>(
    PostgrestFilterBuilder<T> q,
    Map<String, Object?> where, {
    bool required = true,
  }) {
    if (required && where.isEmpty) {
      throw ArgumentError('refusing to update or delete without a filter');
    }
    for (final e in where.entries) {
      q = e.value == null ? q.isFilter(e.key, null) : q.eq(e.key, e.value!);
    }
    return q;
  }

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on PostgrestException catch (e) {
      throw BackendFailure(e.message, code: e.code);
    } on AuthException catch (e) {
      throw BackendFailure(e.message, code: e.statusCode);
    } on StorageException catch (e) {
      // Storage refuses with 403 when RLS blocks an upload.
      throw BackendFailure(
        e.message,
        code: e.statusCode == '403' ? '42501' : e.statusCode,
      );
    }
  }
}
