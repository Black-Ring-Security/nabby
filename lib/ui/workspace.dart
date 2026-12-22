import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/session.dart';
import 'home_screen.dart';
import 'terminal_screen.dart';

/// Keep a single workspace alive while browsing hosts. SFTP channels, transfers
/// and terminal scroll positions belong to their tabs, even on the hosts page.
class Workspace extends StatelessWidget {
  const Workspace({super.key});

  @override
  Widget build(BuildContext context) {
    final (hasTabs, visible) = context.select<SessionManager, (bool, bool)>(
      (s) => (s.sessions.isNotEmpty, s.workspaceVisible),
    );
    Widget page({required bool hidden, required Widget child}) => Offstage(
      offstage: hidden,
      child: ExcludeFocus(
        excluding: hidden,
        child: TickerMode(
          enabled: !hidden,
          child: MediaQuery.removeViewInsets(
            context: context,
            removeBottom: hidden,
            child: child,
          ),
        ),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        page(hidden: visible, child: const HomeScreen()),
        if (hasTabs)
          page(
            hidden: !visible,
            child: TerminalScreen(
              visible: visible,
              onBack: context.read<SessionManager>().showHosts,
            ),
          ),
      ],
    );
  }
}
