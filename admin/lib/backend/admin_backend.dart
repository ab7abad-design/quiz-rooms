/// The only door between the dashboard and the server.
///
/// Screens talk to [AdminBackend], never to Supabase directly. The data
/// methods are named after our own tables and server functions (which are
/// plain PostgreSQL and move with the database), so moving to another host
/// means writing one new implementation of this class.
library;

typedef DbRow = Map<String, dynamic>;

/// The signed-in dashboard user.
class AdminUser {
  const AdminUser({required this.id, this.email});

  final String id;
  final String? email;
}

class OrderBy {
  const OrderBy(this.column, {this.ascending = true});

  final String column;
  final bool ascending;
}

/// A server error in host-neutral form. [code] is the PostgreSQL error code
/// when there is one (e.g. 42501 = not allowed, 23505 = duplicate).
class BackendFailure implements Exception {
  const BackendFailure(this.message, {this.code});

  final String message;
  final String? code;

  bool get notAllowed => code == '42501';
  bool get duplicate => code == '23505';

  @override
  String toString() => code == null ? message : '$message ($code)';
}

abstract class AdminBackend {
  /// Human-readable host name, e.g. "Supabase".
  String get name;

  /// Connects to the server. Called once at start.
  Future<void> init();

  AdminUser? get currentUser;

  /// Emits whenever the user signs in or out.
  Stream<AdminUser?> get userChanges;

  /// Emails a one-time sign-in link that returns to [redirectTo].
  Future<void> sendSignInLink(String email, Uri redirectTo);

  /// Leaves the page for Google's sign-in and comes back to [redirectTo]
  /// signed in (the session then arrives through [userChanges]).
  Future<void> signInWithGoogle(Uri redirectTo);

  Future<void> signOut();

  /// Rows of [table] whose columns equal every value in [where]
  /// (a null value matches SQL NULL) and contain every text in [contains]
  /// (case-insensitive). [offset] + [limit] page through results.
  Future<List<DbRow>> fetch(
    String table, {
    String columns = '*',
    Map<String, Object?> where = const {},
    Map<String, String> contains = const {},
    Map<String, List<Object>> inList = const {},
    List<OrderBy> orderBy = const [],
    int? limit,
    int offset = 0,
  });

  /// Stores a file and returns its public address.
  Future<String> uploadFile(
    String bucket,
    String path,
    List<int> bytes, {
    required String contentType,
  });

  /// Public address of a stored file.
  String fileUrl(String bucket, String path);

  /// Inserts one row and returns it as stored.
  Future<DbRow> insert(String table, DbRow values);

  /// Inserts or replaces rows matched on [onConflict] (comma-separated key columns).
  Future<void> upsert(
    String table,
    List<DbRow> values, {
    required String onConflict,
  });

  Future<void> update(String table, Map<String, Object?> where, DbRow values);

  Future<void> remove(String table, Map<String, Object?> where);

  /// Calls a server function and returns its decoded result.
  Future<Object?> callFunction(
    String function, [
    Map<String, Object?> params = const {},
  ]);
}
