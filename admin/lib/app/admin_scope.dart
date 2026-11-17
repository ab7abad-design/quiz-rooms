import 'package:material_ui/material_ui.dart';

import '../backend/admin_backend.dart';

/// What every dashboard page needs: the backend and what the signed-in
/// user is allowed to do. Permissions only decide what the UI shows; the
/// database enforces them again on every request.
class AdminScope extends InheritedWidget {
  const AdminScope({
    super.key,
    required this.backend,
    required this.user,
    required this.permissions,
    required this.isOwner,
    required super.child,
  });

  final AdminBackend backend;
  final AdminUser user;
  final Set<String> permissions;
  final bool isOwner;

  bool can(String permission) => isOwner || permissions.contains(permission);

  static AdminScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AdminScope>();
    assert(scope != null, 'AdminScope missing above this widget');
    return scope!;
  }

  @override
  bool updateShouldNotify(AdminScope old) =>
      user.id != old.user.id ||
      isOwner != old.isOwner ||
      permissions.length != old.permissions.length ||
      !permissions.containsAll(old.permissions);
}

extension AdminScopeX on BuildContext {
  AdminScope get scope => AdminScope.of(this);
  AdminBackend get backend => AdminScope.of(this).backend;
}
