import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/models/profile.dart';
import 'package:nabby/services/session.dart';
import 'package:nabby/services/terminal_search.dart';
import 'package:nabby/ui/home_screen.dart';
import 'package:nabby/ui/terminal_find_bar.dart';
import 'package:nabby/ui/terminal_screen.dart';
import 'package:provider/provider.dart';
import 'package:xterm/xterm.dart';

import 'support/app.dart';
import 'support/terminal.dart';

void main() {
  test('find is literal and handles wrapping, wide characters and casing', () {
    final terminal = Terminal()..resize(8, 10);
    terminal.write('a世界ab*cd\r\nab*cd\r\nAB*CD\r\n');
    final results = findInTerminal(terminal.buffer, 'ab*cd');
    expect(results, hasLength(3));
    expect(results.map(terminal.buffer.getText), ['AB*CD', 'ab*cd', 'ab*cd']);
    expect(results.last.begin.x, 5);
    expect(results.last.end.y, 1);
    expect(
      findInTerminal(terminal.buffer, 'ab*cd', limit: 1).single,
      results.first,
    );
    expect(findInTerminal(terminal.buffer, ''), isEmpty);
    expect(findInTerminal(terminal.buffer, 'cdab'), isEmpty);
  });

  test('paste warnings count every form of return', () {
    expect(pastedLineCount('foo'), 1);
    expect(pastedLineCount('foo\r'), 2);
    expect(pastedLineCount('foo\r\nbar\rbaz\n'), 4);
  });

  test('terminal extra-key modifiers include shift', () {
    final session = FakeTerminalSession(SshProfile(host: 'one.test'), 'first');
    session.toggleShift();
    expect(session.shiftLatched, isTrue);
    expect(session.applyLatches('a'), 'A');
    expect(session.shiftLatched, isFalse);
    session.toggleShift();
    session.sendKey(TerminalKey.arrowUp);
    expect(session.shiftLatched, isFalse);
  });

  Future<(SessionManager, FakeTerminalSession)> workspace(
    WidgetTester tester, {
    String language = 'en',
  }) async {
    await pumpNabby(tester, language: language);
    final manager = tester
        .element(find.byType(HomeScreen))
        .read<SessionManager>();
    final session = FakeTerminalSession(SshProfile(host: 'one.test'), 'first')
      ..state = SessionState.connected;
    manager.sessions.add(session);
    session.addListener(() {
      if (manager.active == session) manager.activate(0);
    });
    manager.activate(0);
    await tester.pumpAndSettle();
    return (manager, session);
  }

  testWidgets('find navigates matches and typing does not reach the PTY', (
    tester,
  ) async {
    final (manager, session) = await workspace(tester);
    final output = StringBuffer();
    session.terminal.onOutput = output.write;
    for (var i = 0; i < 80; i++) {
      session.terminal.write('hello $i\r\n');
    }
    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(TerminalFindBar), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump(const Duration(milliseconds: 210));
    expect(find.text('1/80'), findsOneWidget);
    final row = session.findRange!.begin.y;
    expect(session.terminal.buffer.getText(session.findRange), 'hello');
    await tester.tap(find.byTooltip('Previous match'));
    await tester.pumpAndSettle();
    expect(session.findRange!.begin.y, row - 1);
    await tester.tap(find.byTooltip('Next match'));
    await tester.pumpAndSettle();
    expect(session.findRange!.begin.y, row);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TerminalFindBar), findsNothing);
    expect(session.controller.highlights, isEmpty);
    expect(output.isEmpty, isTrue);
    expect(manager.workspaceVisible, isTrue);
    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'hello');
    await tester.pump(const Duration(milliseconds: 210));
    await manager.closeAll();
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(TerminalScreen), findsNothing);
  });

  testWidgets('terminal input uses the normal keyboard mode', (tester) async {
    await workspace(tester);
    final view = tester.widget<TerminalView>(find.byType(TerminalView));
    expect(view.keyboardType, TextInputType.text);
  });

  testWidgets('back, session dock and switcher keep the same tabs alive', (
    tester,
  ) async {
    final (manager, first) = await workspace(tester);
    final second = FakeTerminalSession(SshProfile(host: 'two.test'), 'second')
      ..state = SessionState.connected;
    manager.sessions.add(second);
    manager.activate(1);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(manager.workspaceVisible, isFalse);
    expect(manager.liveCount, 2);
    expect(find.text('second'), findsOneWidget);
    await tester.tap(find.byTooltip('Sessions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('first'));
    await tester.pumpAndSettle();
    expect(manager.active, first);
    expect(manager.workspaceVisible, isTrue);
    await tester.tap(find.byTooltip('Hosts'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Sessions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Disconnect all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(manager.sessions, hasLength(2));
    await tester.tap(find.text('Disconnect all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Disconnect all').last);
    await tester.pumpAndSettle();
    expect(manager.sessions, isEmpty);
  });

  testWidgets(
    'failed session can restart and large RTL extra keys fit in landscape',
    (tester) async {
      final (manager, session) = await workspace(tester);
      session.state = SessionState.failed;
      manager.activate(0);
      await tester.pumpAndSettle();
      expect(manager.liveCount, 0);
      await tester.tap(find.text('Restart'));
      await tester.pumpAndSettle();
      expect(session.attempts, 1);
      expect(manager.liveCount, 1);
      expect(find.text('SHIFT'), findsOneWidget);
      expect(find.text('ENTER'), findsOneWidget);
      expect(find.text('BKSP'), findsOneWidget);
      await manager.settings.update((s) => s.locale = 'ar');
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = const Size(640, 320);
      tester.view.viewInsets = const FakeViewPadding(bottom: 150);
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.text('←')).dx,
        lessThan(tester.getCenter(find.text('→')).dx),
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 215);
      await tester.pumpAndSettle();
      expect(find.text('ESC'), findsNothing);
    },
  );

  testWidgets('multiline paste is cancelled when another tab becomes active', (
    tester,
  ) async {
    final (manager, session) = await workspace(tester);
    final output = StringBuffer();
    session.terminal.onOutput = output.write;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData'
          ? {'text': 'line one\rline two'}
          : null,
    );
    await tester.tap(find.byIcon(Icons.content_paste_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Paste multiple lines?'), findsOneWidget);
    final other = FakeTerminalSession(SshProfile(host: 'two.test'), 'second')
      ..state = SessionState.connected;
    manager.sessions.add(other);
    manager.activate(1);
    await tester.pump();
    await tester.tap(find.text('Paste'));
    await tester.pumpAndSettle();
    expect(output.isEmpty, isTrue);
  });
}
