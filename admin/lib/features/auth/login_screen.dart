import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/admin_backend.dart';
import '../../ui/common.dart';

/// Email sign-in: the server emails a one-time link back to this page.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.backend});

  final AdminBackend backend;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  bool _sending = false;
  String? _sentTo;
  String? _error;

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  /// This page's address without query or fragment: sign-in returns here.
  static Uri get _here {
    final b = Uri.base;
    return Uri(scheme: b.scheme, host: b.host, port: b.port, path: b.path);
  }

  Future<void> _google() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      // The page leaves for Google and comes back signed in.
      await widget.backend.signInWithGoogle(_here);
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(context, e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _send() async {
    final email = _email.text.trim();
    if (!_emailPattern.hasMatch(email)) {
      setState(() => _error = context.l10n.invalidEmail);
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.backend.sendSignInLink(email, _here);
      if (mounted) setState(() => _sentTo = email);
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(context, e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.admin_panel_settings,
                      size: 48,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      l10n.appTitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    if (_sentTo != null) ...[
                      Icon(
                        Icons.mark_email_read,
                        size: 40,
                        color: theme.extension<BrandExtras>()!.success,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        l10n.loginLinkSent(_sentTo!),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      TextButton(
                        onPressed: () => setState(() => _sentTo = null),
                        child: Text(l10n.loginUseAnotherEmail),
                      ),
                    ] else ...[
                      FilledButton.icon(
                        onPressed: _sending ? null : _google,
                        icon: const Icon(Icons.login),
                        label: Text(l10n.loginWithGoogle),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Row(
                        children: [
                          const Expanded(child: Divider()),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                            ),
                            child: Text(
                              l10n.loginOr,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                          const Expanded(child: Divider()),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(l10n.loginHint, style: theme.textTheme.bodyMedium),
                      const SizedBox(height: AppSpacing.lg),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: TextField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          onSubmitted: (_) => _send(),
                          decoration: InputDecoration(
                            labelText: l10n.email,
                            errorText: _error,
                            prefixIcon: const Icon(Icons.alternate_email),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      FilledButton(
                        onPressed: _sending ? null : _send,
                        child: _sending
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(l10n.loginSendLink),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
