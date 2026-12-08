import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/services/watch_install_service.dart';
import 'package:obsidianscout_app/widgets/watch_install_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('obsidianscout/watch_install');
  const codec = StandardMethodCodec();

  Future<void> emitProgress(String stage, int sent, int total) async {
    final byteData = codec.encodeMethodCall(
      MethodCall('progress', {'stage': stage, 'sent': sent, 'total': total}),
    );
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      byteData,
      (_) {},
    );
  }

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    WatchInstallService.instance.debugDownloadWearApk = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  test('WatchInstallService forwards send, verify, and opening progress events', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;

    final stages = <String>[];
    final progressEvents = <(int, int)>[];

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async {
        if (call.method == 'send') {
          await emitProgress('send', 0, 1000);
          await emitProgress('send', 500, 1000);
          await emitProgress('verify', 1000, 1000);
          await emitProgress('opening', 1000, 1000);
          return {'status': 'ready', 'version': '1.2.3', 'watch': 'Pixel Watch', 'opened': true};
        }
        return null;
      },
    );

    final result = await WatchInstallService.instance.sendApk(
      '/tmp/wear.apk',
      onStage: stages.add,
      onProgress: (received, total) => progressEvents.add((received, total)),
    );

    expect(result.status, WatchInstallStatus.ready);
    expect(result.version, '1.2.3');
    expect(result.watch, 'Pixel Watch');
    expect(result.opened, isTrue);
    expect(stages, ['send', 'send', 'send', 'verify', 'opening']);
    expect(progressEvents, [(0, 1000), (500, 1000), (1000, 1000), (1000, 1000)]);
  });

  testWidgets(
    'WatchInstallCard shows determinate progress, percentage, MB, and sub-stages',
    variant: TargetPlatformVariant.only(TargetPlatform.android),
    (tester) async {
      final sendCompleter = Completer<Map<String, dynamic>>();
    WatchInstallService.instance.debugDownloadWearApk = (onProgress) async {
      onProgress?.call(5 * 1024 * 1024, 10 * 1024 * 1024);
      return '/tmp/wear.apk';
    };

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async {
        if (call.method == 'status') {
          return {'connected': 1, 'withApp': 1, 'names': ['Pixel Watch']};
        }
        if (call.method == 'send') {
          return sendCompleter.future;
        }
        return null;
      },
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: WatchInstallCard(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Install on watch'), findsOneWidget);
    await tester.tap(find.text('Install on watch'));
    await tester.pump();

    // Now in 'send' stage after download completed; initially indeterminate until first progress event.
    expect(find.text('Sending to the watch. Keep it nearby…'), findsOneWidget);
    var indicator = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(indicator.value, isNull);

    // Emit 2.5 / 5.0 MB transfer progress.
    const totalBytes = 5 * 1024 * 1024;
    const halfBytes = 2621440; // 2.5 MB
    await emitProgress('send', halfBytes, totalBytes);
    await tester.pump();

    indicator = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(indicator.value, closeTo(0.5, 0.001));
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('2.5 / 5.0 MB'), findsOneWidget);

    // Emit 'verify' stage -> indeterminate progress and verification subtitle.
    await emitProgress('verify', totalBytes, totalBytes);
    await tester.pump();

    expect(find.text('Waiting for the watch to verify the update…'), findsOneWidget);
    indicator = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(indicator.value, isNull);
    expect(find.text('50%'), findsNothing);

    // Emit 'opening' stage -> indeterminate progress and opening subtitle.
    await emitProgress('opening', totalBytes, totalBytes);
    await tester.pump();

    expect(find.text('Opening installer on the watch…'), findsOneWidget);
    indicator = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(indicator.value, isNull);

    sendCompleter.complete({'status': 'ready', 'version': '1.2.3', 'watch': 'Pixel Watch', 'opened': true});
    await tester.pumpAndSettle();

    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Sent version 1.2.3 to Pixel Watch. Tap Install on the watch.'), findsOneWidget);
    },
  );
}
