import 'dart:async';

import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../backend/admin_backend.dart';
import 'common.dart';

/// "email (name)" labels for user ids, from the admin_user_info function.
Future<Map<String, String>> fetchUserLabels(
  AdminBackend backend,
  Iterable<String?> ids,
) async {
  final unique = {for (final id in ids) ?id}.toList();
  if (unique.isEmpty) return {};
  final rows = await backend.callFunction('admin_user_info', {'ids': unique});
  return {
    for (final r in (rows as List? ?? const []))
      (r as Map)['id'] as String: userLabel(r.cast<String, dynamic>()),
  };
}

String userLabel(DbRow u) {
  final email = u['email'] as String?;
  final name = u['display_name'] as String?;
  final main = email ?? u['id'] as String;
  return (name == null || name.isEmpty) ? main : '$main ($name)';
}

/// Search box that finds users by email, name or id (at least 3 characters).
class UserPicker extends StatefulWidget {
  const UserPicker({super.key, required this.backend, required this.onPicked});

  final AdminBackend backend;
  final ValueChanged<DbRow> onPicked;

  @override
  State<UserPicker> createState() => _UserPickerState();
}

class _UserPickerState extends State<UserPicker> {
  Timer? _debounce;
  List<DbRow> _results = const [];
  bool _searching = false;
  Object? _error;

  static const minLength = 3;

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onChanged(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(q));
  }

  Future<void> _search(String q) async {
    if (q.trim().length < minLength) {
      setState(() => _results = const []);
      return;
    }
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final rows = await widget.backend.callFunction('admin_find_users', {
        'query': q.trim(),
      });
      if (!mounted) return;
      setState(
        () => _results = [
          for (final r in (rows as List? ?? const []))
            (r as Map).cast<String, dynamic>(),
        ],
      );
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          onChanged: _onChanged,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.person_search),
            labelText: l10n.findUser,
            helperText: l10n.findUserHelp,
            suffixIcon: _searching
                ? const Padding(
                    padding: EdgeInsets.all(AppSpacing.md),
                    child: SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              errorMessage(context, _error!),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        for (final u in _results)
          ListTile(
            leading: Icon(
              u['is_anonymous'] == true ? Icons.person_outline : Icons.person,
            ),
            title: Directionality(
              textDirection: TextDirection.ltr,
              child: Text(userLabel(u), textAlign: TextAlign.end),
            ),
            subtitle: u['is_anonymous'] == true ? Text(l10n.guestUser) : null,
            onTap: () => widget.onPicked(u),
          ),
      ],
    );
  }
}
