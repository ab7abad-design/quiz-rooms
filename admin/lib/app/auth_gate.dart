import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../backend/admin_backend.dart';
import '../features/auth/login_screen.dart';
import '../features/auth/no_access_screen.dart';
import '../ui/common.dart';
import 'admin_scope.dart';
import 'admin_shell.dart';

/// Shows the login page, a "no access" page, or the dashboard, depending on
/// who is signed in and what they may do.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.backend});

  final AdminBackend backend;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _Access {
  const _Access(this.permissions, this.isOwner);

  final Set<String> permissions;
  final bool isOwner;
}

class _AuthGateState extends State<AuthGate> {
  late AdminUser? _user = widget.backend.currentUser;
  StreamSubscription<AdminUser?>? _sub;
  Future<_Access>? _access;

  @override
  void initState() {
    super.initState();
    _sub = widget.backend.userChanges.listen((u) {
      if (u?.id != _user?.id) setState(() => _setUser(u));
    });
    _setUser(_user);
  }

  void _setUser(AdminUser? u) {
    _user = u;
    _access = u == null ? null : _loadAccess();
  }

  Future<_Access> _loadAccess() async {
    final perms = await widget.backend.callFunction('my_permissions');
    final owner = await widget.backend.callFunction('is_owner');
    return _Access({
      for (final p in (perms as List? ?? const [])) p as String,
    }, owner == true);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    if (user == null) return LoginScreen(backend: widget.backend);
    return FutureBuilder<_Access>(
      future: _access,
      builder: (context, snap) {
        if (snap.hasError) {
          return Scaffold(
            body: ErrorState(
              error: snap.error!,
              onRetry: () => setState(() => _access = _loadAccess()),
            ),
          );
        }
        if (!snap.hasData) {
          return const Scaffold(body: LoadingSkeleton());
        }
        final access = snap.data!;
        if (!access.isOwner && access.permissions.isEmpty) {
          return NoAccessScreen(backend: widget.backend, user: user);
        }
        return AdminScope(
          backend: widget.backend,
          user: user,
          permissions: access.permissions,
          isOwner: access.isOwner,
          child: const AdminShell(),
        );
      },
    );
  }
}
