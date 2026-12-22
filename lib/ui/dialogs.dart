import 'dart:async';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';

final navigatorKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

BuildContext? get _ctx => navigatorKey.currentContext;

AppLocalizations? get dialogStrings {
  final ctx = _ctx;
  return ctx == null ? null : AppLocalizations.of(ctx);
}

ButtonStyle _destructiveButton(BuildContext context) {
  final colors = Theme.of(context).colorScheme;
  return FilledButton.styleFrom(
    backgroundColor: colors.error,
    foregroundColor: colors.onError,
  );
}

void toast(String message) {
  messengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
    );
}

/// Keep the triggering button from being tapped twice during an expensive
/// file operation. Remove only this route, even if another prompt opened.
Future<T> withProgress<T>(
  BuildContext context,
  String label,
  Future<T> Function() run,
) async {
  final navigator = Navigator.of(context);
  final dialog = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(width: 18),
            Expanded(child: Text(label)),
          ],
        ),
      ),
    ),
  );
  unawaited(navigator.push(dialog));
  try {
    return await run();
  } finally {
    if (navigator.mounted && dialog.isActive) navigator.removeRoute(dialog);
  }
}

class PromptResult {
  PromptResult(this.value, this.remember);
  final String value;
  final bool remember;
}

Future<PromptResult?> promptSecret({
  required String title,
  String? message,
  String? label,
  bool obscure = true,
  bool offerRemember = true,
  String initial = '',
}) async {
  final ctx = _ctx;
  if (ctx == null) return null;
  final l10n = AppLocalizations.of(ctx);
  var value = initial;
  var remember = false;
  var hidden = obscure;
  return showDialog<PromptResult>(
    context: ctx,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message != null && message.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(message),
              ),
            TextFormField(
              initialValue: initial,
              onChanged: (v) => value = v,
              textDirection: TextDirection.ltr,
              enableIMEPersonalizedLearning: false,
              keyboardType: TextInputType.visiblePassword,
              autofocus: true,
              obscureText: hidden,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: label ?? l10n.password,
                suffixIcon: obscure
                    ? IconButton(
                        tooltip: hidden ? l10n.showPassword : l10n.hidePassword,
                        icon: Icon(
                          hidden ? Icons.visibility : Icons.visibility_off,
                        ),
                        onPressed: () => setState(() => hidden = !hidden),
                      )
                    : null,
              ),
              onFieldSubmitted: (v) =>
                  Navigator.pop(ctx, PromptResult(v, remember)),
            ),
            if (offerRemember)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: remember,
                onChanged: (v) => setState(() => remember = v ?? false),
                title: Text(l10n.remember),
                controlAffinity: ListTileControlAffinity.leading,
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, PromptResult(value, remember)),
            child: Text(l10n.ok),
          ),
        ],
      ),
    ),
  );
}

enum HostKeyDecision { reject, acceptOnce, acceptAndSave }

Future<HostKeyDecision> confirmHostKey({
  required String host,
  required String type,
  required String fingerprint,
  String? previous,
}) async {
  final ctx = _ctx;
  if (ctx == null) return HostKeyDecision.reject;
  final l10n = AppLocalizations.of(ctx);
  final changed = previous != null;
  final result = await showDialog<HostKeyDecision>(
    context: ctx,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      icon: Icon(
        changed ? Icons.gpp_bad : Icons.verified_user,
        color: changed ? Theme.of(ctx).colorScheme.error : null,
        size: 36,
      ),
      title: Text(
        changed ? l10n.hostKeyChangedTitle : l10n.unknownHostKeyTitle,
      ),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (changed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  l10n.hostKeyChangedWarning,
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
              ),
            Text(l10n.hostLabel(host)),
            const SizedBox(height: 8),
            Text(l10n.keyTypeLabel(type)),
            const SizedBox(height: 8),
            Text(l10n.fingerprintLabel),
            SelectableText(
              fingerprint,
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontFamily: 'SourceCodePro', fontSize: 12),
            ),
            if (changed) ...[
              const SizedBox(height: 8),
              Text(l10n.previouslySavedLabel),
              SelectableText(
                previous,
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                  fontFamily: 'SourceCodePro',
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: changed
          // A changed key is a man-in-the-middle risk: make Reject the
          // emphasized default and demote the accept actions.
          ? [
              TextButton(
                onPressed: () => Navigator.pop(ctx, HostKeyDecision.acceptOnce),
                child: Text(l10n.acceptOnce),
              ),
              TextButton(
                onPressed: () =>
                    Navigator.pop(ctx, HostKeyDecision.acceptAndSave),
                child: Text(l10n.acceptAndSave),
              ),
              FilledButton(
                style: _destructiveButton(ctx),
                onPressed: () => Navigator.pop(ctx, HostKeyDecision.reject),
                child: Text(l10n.reject),
              ),
            ]
          : [
              TextButton(
                onPressed: () => Navigator.pop(ctx, HostKeyDecision.reject),
                child: Text(l10n.reject),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, HostKeyDecision.acceptOnce),
                child: Text(l10n.acceptOnce),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.pop(ctx, HostKeyDecision.acceptAndSave),
                child: Text(l10n.acceptAndSave),
              ),
            ],
    ),
  );
  return result ?? HostKeyDecision.reject;
}

Future<List<String>?> keyboardInteractive(SSHUserInfoRequest request) async {
  final ctx = _ctx;
  if (ctx == null) return null;
  final l10n = AppLocalizations.of(ctx);
  if (request.prompts.isEmpty) return [];
  final answers = List.filled(request.prompts.length, '');
  return showDialog<List<String>>(
    context: ctx,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: Text(request.name.isNotEmpty ? request.name : l10n.authentication),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (request.instruction.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(request.instruction),
              ),
            for (var i = 0; i < request.prompts.length; i++)
              TextFormField(
                onChanged: (value) => answers[i] = value,
                textDirection: TextDirection.ltr,
                enableIMEPersonalizedLearning: false,
                textInputAction: i + 1 == answers.length
                    ? TextInputAction.done
                    : TextInputAction.next,
                onFieldSubmitted: i + 1 == answers.length
                    ? (_) => Navigator.pop(ctx, answers)
                    : null,
                autofocus: i == 0,
                obscureText: !request.prompts[i].echo,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: request.prompts[i].promptText.trim(),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, answers),
          child: Text(l10n.ok),
        ),
      ],
    ),
  );
}

/// Asks for the current and a new password after the server requested a
/// password change. Returns null when the user cancels.
Future<SSHChangePasswordResponse?> promptPasswordChange(String prompt) async {
  final ctx = _ctx;
  if (ctx == null) return null;
  final l10n = AppLocalizations.of(ctx);
  var current = '';
  var password = '';
  var confirmation = '';
  String? errorText;
  return showDialog<SSHChangePasswordResponse>(
    context: ctx,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        void submit() {
          if (password.isEmpty) {
            setState(() => errorText = l10n.passwordMustNotBeEmpty);
            return;
          }
          if (password != confirmation) {
            setState(() => errorText = l10n.passwordsDoNotMatch);
            return;
          }
          Navigator.pop(ctx, SSHChangePasswordResponse(current, password));
        }

        return AlertDialog(
          title: Text(l10n.changePasswordTitle),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (prompt.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(prompt),
                  ),
                TextFormField(
                  onChanged: (v) => current = v,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.visiblePassword,
                  enableIMEPersonalizedLearning: false,
                  textInputAction: TextInputAction.next,
                  autofocus: true,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(labelText: l10n.currentPassword),
                ),
                TextFormField(
                  onChanged: (v) => password = v,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.visiblePassword,
                  enableIMEPersonalizedLearning: false,
                  textInputAction: TextInputAction.next,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(labelText: l10n.newPassword),
                ),
                TextFormField(
                  onChanged: (v) => confirmation = v,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.visiblePassword,
                  enableIMEPersonalizedLearning: false,
                  textInputAction: TextInputAction.done,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: l10n.confirmNewPassword,
                    errorText: errorText,
                  ),
                  onFieldSubmitted: (_) => submit(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.cancel),
            ),
            FilledButton(onPressed: submit, child: Text(l10n.change)),
          ],
        );
      },
    ),
  );
}

Future<bool> confirm(
  String title,
  String message, {
  String? ok,
  bool destructive = false,
}) async {
  final ctx = _ctx;
  if (ctx == null) return false;
  final l10n = AppLocalizations.of(ctx);
  final r = await showDialog<bool>(
    context: ctx,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          style: destructive ? _destructiveButton(ctx) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(ok ?? l10n.ok),
        ),
      ],
    ),
  );
  return r ?? false;
}

Future<String?> promptText(
  String title, {
  String label = '',
  String initial = '',
  String? ok,
}) async {
  final ctx = _ctx;
  if (ctx == null) return null;
  final l10n = AppLocalizations.of(ctx);
  final c = TextEditingController(text: initial);
  c.selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  final route = DialogRoute<String>(
    context: ctx,
    builder: (ctx) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        autocorrect: false,
        decoration: InputDecoration(labelText: label),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, c.text),
          child: Text(ok ?? l10n.ok),
        ),
      ],
    ),
  );
  final result = await Navigator.of(ctx).push(route);
  // The input stays mounted while the dialog is animating out.
  await route.completed;
  c.dispose();
  return result;
}
