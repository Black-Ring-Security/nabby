import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nabby/services/keepalive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('nabby/keepalive');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;
  late Future<Object?> Function(MethodCall call) respond;

  Future<void> flush() => Future<void>.delayed(Duration.zero);

  setUp(() async {
    calls = [];
    respond = (call) async => null;
    messenger.setMockMethodCallHandler(channel, (call) {
      calls.add(call);
      return respond(call);
    });
    BackgroundKeepAlive.update(0, enabled: false);
    await flush();
    calls.clear();
  });

  tearDown(() async {
    BackgroundKeepAlive.update(0, enabled: false);
    await flush();
    messenger.setMockMethodCallHandler(channel, null);
  });

  test(
    'same session count only restarts the service for a language change',
    () async {
      BackgroundKeepAlive.update(2, enabled: true, language: 'en');
      await flush();
      BackgroundKeepAlive.update(2, enabled: true, language: 'en');
      BackgroundKeepAlive.update(2, enabled: true, language: 'ar');
      await flush();
      BackgroundKeepAlive.update(2, enabled: false, language: 'ar');
      await flush();
      expect(calls.map((call) => call.method), ['start', 'start', 'stop']);
      expect(calls.first.arguments, {'count': 2, 'language': 'en'});
      expect(calls[1].arguments, {'count': 2, 'language': 'ar'});
    },
  );

  test('closing the last tab wins over a slow notification start', () async {
    final started = Completer<void>();
    respond = (call) async {
      if (call.method == 'start') await started.future;
      return null;
    };
    BackgroundKeepAlive.update(1, enabled: true);
    BackgroundKeepAlive.update(0, enabled: true);
    expect(calls.map((call) => call.method), ['start']);
    started.complete();
    await flush();
    expect(calls.map((call) => call.method), ['start', 'stop']);
  });

  test(
    'a refused background start retries on resume and consumes pending actions',
    () async {
      var disconnects = 0;
      respond = (call) async {
        if (call.method == 'consumePendingAction') return 'disconnectAll';
        throw PlatformException(code: 'start_failed');
      };
      await BackgroundKeepAlive.init(onDisconnectAll: () => disconnects++);
      expect(disconnects, 1);
      BackgroundKeepAlive.update(1, enabled: true);
      await flush();
      respond = (call) async => null;
      BackgroundKeepAlive.retry();
      await flush();
      expect(calls.where((c) => c.method == 'start'), hasLength(2));
    },
  );

  test('a disconnect alert passes only the display name and locale', () async {
    respond = (call) async => true;
    expect(await BackgroundKeepAlive.notifyDisconnect('Web', 'ar'), isTrue);
    expect(calls.single.arguments, {'host': 'Web', 'language': 'ar'});
    respond = (call) async =>
        throw PlatformException(code: 'notifications_disabled');
    expect(await BackgroundKeepAlive.notifyDisconnect('Web', 'en'), isFalse);
  });

  test('battery settings action is forwarded to Android', () async {
    await BackgroundKeepAlive.openBatterySettings();
    expect(calls.single.method, 'openBatterySettings');
  });
}
