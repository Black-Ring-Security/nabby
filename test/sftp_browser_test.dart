import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/services/session.dart';
import 'package:nabby/services/settings.dart';
import 'package:nabby/services/sftp_files.dart';
import 'package:nabby/services/sftp_transfer.dart';
import 'package:nabby/ui/dialogs.dart';
import 'package:nabby/ui/transfer_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/app.dart';
import 'support/files.dart';

void main() {
  test('file filtering keeps directories first and ignores unsafe entries', () {
    final entries = [
      entry('.'),
      entry('..'),
      entry('../other'),
      entry('sub/file'),
      entry(''),
      entry('big', size: 1024),
      entry('Small', size: 3),
      entry('home', folder: true),
      entry('.secret'),
    ];
    expect(
      visibleFiles(
        entries,
        showHidden: true,
        sort: FileSort.size,
      ).map((e) => e.filename),
      ['home', 'big', 'Small', '.secret'],
    );
    expect(
      visibleFiles(
        entries,
        showHidden: false,
        sort: FileSort.name,
        query: '  Sm ',
      ).single.filename,
      'Small',
    );
    expect(
      visibleFiles(
        entries,
        showHidden: false,
        sort: FileSort.name,
        query: 'secret',
      ),
      isEmpty,
    );
    expect(
      visibleFiles(
        files,
        showHidden: false,
        sort: FileSort.date,
      ).first.filename,
      'logs',
    );
  });

  Future<SftpSession> browse(
    WidgetTester tester, {
    String language = 'en',
    ValueChanged<String>? action,
    Size size = const Size(390, 844),
    Widget? transfers,
  }) async {
    await pumpNabby(tester, size: size, language: language);
    final session = sampleFilesSession();
    navigatorKey.currentState!.push(
      MaterialPageRoute(
        builder: (_) => SampleDirectory(
          session: session,
          onAction: action,
          transfers: transfers,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return session;
  }

  testWidgets('cancelling one transfer leaves the next file running', (
    tester,
  ) async {
    final first = Transfer('build.zip', false, 1024)..update(512);
    final second = Transfer('other.zip', true, 1024)..update(128);
    var dismissed = false;
    await browse(
      tester,
      size: const Size(320, 690),
      transfers: ListView(
        shrinkWrap: true,
        children: [
          TransferTile(transfer: first, onDismiss: () => dismissed = true),
          TransferTile(transfer: second, onDismiss: () {}),
        ],
      ),
    );
    expect(find.text('512 B / 1.0 KB'), findsOneWidget);
    await tester.tap(find.byTooltip('Cancel transfer of build.zip'));
    await tester.pump();
    expect(find.text('Cancelling…'), findsOneWidget);
    expect(first.cancelled, isTrue);
    expect(() => first.update(555), throwsA(isA<TransferCancelled>()));
    expect(second.cancelled, isFalse);
    expect(find.byTooltip('Cancel transfer of other.zip'), findsOneWidget);
    first.finish();
    await tester.pumpAndSettle();
    expect(find.text('Transfer cancelled'), findsOneWidget);
    await tester.tap(find.byTooltip('Dismiss'));
    expect(dismissed, isTrue);
    second.beginFinalizing();
    second.cancel();
    await tester.pump();
    expect(second.cancelled, isFalse);
    expect(find.text('Finishing…'), findsOneWidget);
    expect(find.byTooltip('Cancel transfer of other.zip'), findsNothing);
    second.finish();
    await tester.pumpAndSettle();
    expect(find.text('Transfer complete'), findsOneWidget);
  });

  testWidgets('folder search, hidden files, history and direct actions', (
    tester,
  ) async {
    final actions = <String>[];
    final tab = await browse(tester, action: actions.add);
    await tester.tap(find.byTooltip('New file'));
    await tester.tap(find.byTooltip('New folder'));
    await tester.tap(find.text('Upload'));
    await tester.tap(find.text('deploy.sh'));
    expect(actions, ['file', 'folder', 'upload', 'deploy.sh']);
    await tester.tap(find.byTooltip('Search this folder'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'READ');
    await tester.pump();
    expect(find.text('README.md'), findsOneWidget);
    expect(find.text('logs'), findsNothing);
    await tester.enterText(find.byType(TextField), '.env');
    await tester.pump();
    expect(find.text('No matching files or folders'), findsOneWidget);
    await tester.tap(find.text('Show hidden files'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, '.env'), findsOneWidget);
    expect(tab.handleBack!(), isTrue);
    await tester.pumpAndSettle();
    await tester.tap(find.text('logs'));
    await tester.pumpAndSettle();
    expect(find.text('This folder is empty'), findsOneWidget);
    expect(tab.handleBack!(), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('deploy.sh'), findsOneWidget);
    expect(tab.handleBack!(), isFalse);
    await tester.tap(find.byTooltip('Folder options'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is CheckedPopupMenuItem && w.value == FileSort.size,
      ),
    );
    await tester.pumpAndSettle();
    final settings = AppSettings(await SharedPreferences.getInstance());
    expect(settings.fileSort, FileSort.size);
    expect(settings.showHiddenFiles, isTrue);
    expect(
      tester.getTopLeft(find.text('archive.tar.gz')).dy,
      lessThan(tester.getTopLeft(find.text('app.yaml')).dy),
    );
  });

  testWidgets('compact RTL browser fits with keyboard and transfer progress', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await browse(
      tester,
      language: 'ar',
      size: const Size(320, 568),
      transfers: const SingleChildScrollView(child: SizedBox(height: 840)),
    );
    await tester.tap(find.byIcon(Icons.search_rounded));
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'yaml');
    await tester.pumpAndSettle();
    expect(find.text('app.yaml'), findsOneWidget);
    tester.view.physicalSize = const Size(640, 320);
    tester.view.viewInsets = const FakeViewPadding(bottom: 190);
    await tester.pumpAndSettle();
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
  });
}
