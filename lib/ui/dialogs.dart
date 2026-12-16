import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';

final navigatorKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

BuildContext? get _ctx => navigatorKey.currentContext;

void toast(String message) {
  messengerKey.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 3)));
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
  final controller = TextEditingController(text: initial);
  var remember = false;
  var hidden = obscure;
  final result = await showDialog<PromptResult>(
    context: ctx,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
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
            TextField(
              controller: controller,
              autofocus: true,
              obscureText: hidden,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: label ?? l10n.password,
                suffixIcon: obscure
                    ? IconButton(
                        tooltip: hidden ? l10n.showPassword : l10n.hidePassword,
                        icon: Icon(hidden ? Icons.visibility : Icons.visibility_off),
                        onPressed: () => setState(() => hidden = !hidden),
                      )
                    : null,
              ),
              onSubmitted: (v) => Navigator.pop(ctx, PromptResult(v, remember)),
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
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.cancel)),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, PromptResult(controller.text, remember)),
            child: Text(l10n.ok),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
  return result;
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
      icon: Icon(changed ? Icons.gpp_bad : Icons.verified_user,
          color: changed ? Colors.redAccent : null, size: 36),
      title: Text(changed ? l10n.hostKeyChangedTitle : l10n.unknownHostKeyTitle),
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
                  style: const TextStyle(color: Colors.redAccent),
                ),
              ),
            Text(l10n.hostLabel(host)),
            const SizedBox(height: 8),
            Text(l10n.keyTypeLabel(type)),
            const SizedBox(height: 8),
            Text(l10n.fingerprintLabel),
            SelectableText(fingerprint,
                style: const TextStyle(fontFamily: 'SourceCodePro', fontSize: 12)),
            if (changed) ...[
              const SizedBox(height: 8),
              Text(l10n.previouslySavedLabel),
              SelectableText(previous,
                  style: const TextStyle(fontFamily: 'SourceCodePro', fontSize: 12)),
            ],
          ],
        ),
      ),
      actions: changed
          // A changed key is a man-in-the-middle risk: make Reject the
          // emphasized default and demote the accept actions.
          ? [
              TextButton(
                  onPressed: () =>
                      Navigator.pop(ctx, HostKeyDecision.acceptOnce),
                  child: Text(l10n.acceptOnce)),
              TextButton(
                  onPressed: () =>
                      Navigator.pop(ctx, HostKeyDecision.acceptAndSave),
                  child: Text(l10n.acceptAndSave)),
              FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: Colors.redAccent),
                  onPressed: () => Navigator.pop(ctx, HostKeyDecision.reject),
                  child: Text(l10n.reject)),
            ]
          : [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, HostKeyDecision.reject),
                  child: Text(l10n.reject)),
              TextButton(
                  onPressed: () =>
                      Navigator.pop(ctx, HostKeyDecision.acceptOnce),
                  child: Text(l10n.acceptOnce)),
              FilledButton(
                  onPressed: () =>
                      Navigator.pop(ctx, HostKeyDecision.acceptAndSave),
                  child: Text(l10n.acceptAndSave)),
            ],
    ),
  );
  return result ?? HostKeyDecision.reject;
}

Future<List<String>?> keyboardInteractive(SSHUserInfoRequest request) async {
  final ctx = _ctx;
  if (ctx == null) return null;
  final l10n = AppLocalizations.of(ctx);
  final controllers = [for (final _ in request.prompts) TextEditingController()];
  final result = await showDialog<List<String>>(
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
              TextField(
                controller: controllers[i],
                autofocus: i == 0,
                obscureText: !request.prompts[i].echo,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(labelText: request.prompts[i].promptText.trim()),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.cancel)),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, controllers.map((c) => c.text).toList()),
          child: Text(l10n.ok),
        ),
      ],
    ),
  );
  for (final c in controllers) {
    c.dispose();
  }
  return result;
}

/// Asks for the current and a new password after the server requested a
/// password change. Returns null when the user cancels.
Future<SSHChangePasswordResponse?> promptPasswordChange(String prompt) async {
  final ctx = _ctx;
  if (ctx == null) return null;
  final l10n = AppLocalizations.of(ctx);
  final oldController = TextEditingController();
  final newController = TextEditingController();
  final confirmController = TextEditingController();
  String? errorText;
  try {
    return await showDialog<SSHChangePasswordResponse>(
      context: ctx,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          void submit() {
            if (newController.text.isEmpty) {
              setState(() => errorText = l10n.passwordMustNotBeEmpty);
              return;
            }
            if (newController.text != confirmController.text) {
              setState(() => errorText = l10n.passwordsDoNotMatch);
              return;
            }
            Navigator.pop(
              ctx,
              SSHChangePasswordResponse(oldController.text, newController.text),
            );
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
                  TextField(
                    controller: oldController,
                    autofocus: true,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration:
                        InputDecoration(labelText: l10n.currentPassword),
                  ),
                  TextField(
                    controller: newController,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(labelText: l10n.newPassword),
                  ),
                  TextField(
                    controller: confirmController,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: l10n.confirmNewPassword,
                      errorText: errorText,
                    ),
                    onSubmitted: (_) => submit(),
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
  } finally {
    for (final c in [oldController, newController, confirmController]) {
      c.dispose();
    }
  }
}

Future<bool> confirm(String title, String message,
    {String? ok, bool destructive = false}) async {
  final ctx = _ctx;
  if (ctx == null) return false;
  final l10n = AppLocalizations.of(ctx);
  final r = await showDialog<bool>(
    context: ctx,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(backgroundColor: Colors.redAccent)
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(ok ?? l10n.ok),
        ),
      ],
    ),
  );
  return r ?? false;
}

Future<String?> promptText(String title,
    {String label = '', String initial = '', String? ok}) async {
  final ctx = _ctx;
  if (ctx == null) return null;
  final l10n = AppLocalizations.of(ctx);
  final c = TextEditingController(text: initial);
  c.selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  final result = await showDialog<String>(
    context: ctx,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        autocorrect: false,
        decoration: InputDecoration(labelText: label),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.cancel)),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(ok ?? l10n.ok)),
      ],
    ),
  );
  c.dispose();
  return result;
}
