import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/models/api_response.dart';
import 'package:obsidianscout_app/screens/schedule_import_screen.dart';
import 'package:obsidianscout_app/screens/season_rollover_screen.dart';
import 'package:obsidianscout_app/services/api_service.dart';
import 'package:obsidianscout_app/services/device_status_service.dart';
import 'package:obsidianscout_app/services/user_export_service.dart';

class _FakeApiService extends ApiService {
  final Future<ApiResponse<dynamic>> Function(String method, String path, {dynamic body, Map<String, String>? query})? onRequest;
  _FakeApiService({this.onRequest});

  @override
  Future<ApiResponse<dynamic>> requestJson(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
    String? cacheKey,
    bool allowOffline = false,
  }) async {
    if (onRequest != null) return onRequest!(method, path, body: body, query: query);
    return const ApiResponse.error(message: 'stub');
  }
}

void main() {
  group('DeviceStatusService', () {
    test('warningFor respects battery, charging, storage, and priority thresholds', () {
      expect(DeviceStatusService.warningFor(50, false, 1000), isNull);
      expect(DeviceStatusService.warningFor(10, true, 1000), isNull);

      final batWarn = DeviceStatusService.warningFor(20, false, 1000);
      expect(batWarn?.kind, 'battery');
      expect(batWarn?.level, 'warn');

      final batUrgent = DeviceStatusService.warningFor(10, false, 1000);
      expect(batUrgent?.kind, 'battery');
      expect(batUrgent?.level, 'urgent');

      final stoWarn = DeviceStatusService.warningFor(50, false, 499);
      expect(stoWarn?.kind, 'storage');
      expect(stoWarn?.level, 'warn');

      final stoUrgent = DeviceStatusService.warningFor(50, false, 149);
      expect(stoUrgent?.kind, 'storage');
      expect(stoUrgent?.level, 'urgent');

      // Urgent storage beats warn battery; urgent battery beats urgent storage.
      final stoOverBat = DeviceStatusService.warningFor(20, false, 100);
      expect(stoOverBat?.kind, 'storage');
      expect(stoOverBat?.level, 'urgent');

      final batOverSto = DeviceStatusService.warningFor(5, false, 100);
      expect(batOverSto?.kind, 'battery');
      expect(batOverSto?.level, 'urgent');
    });

    test('reports less often while the server is not keeping them', () {
      expect(DeviceStatusService.reportInterval(true), DeviceStatusService.reportEvery);
      expect(DeviceStatusService.reportInterval(false), DeviceStatusService.reportEveryWhenNotStored);
      expect(DeviceStatusService.reportEveryWhenNotStored > DeviceStatusService.reportEvery, isTrue);
    });

    test('dispose stops cleanly and disposes reading notifier', () {
      final svc = DeviceStatusService(_FakeApiService());
      svc.dispose();
      expect(() => svc.reading.addListener(() {}), throwsFlutterError);
    });
  });

  group('UserExportService', () {
    test('queuePending stores event when no listener and takePendingEvent clears it', () {
      UserExportService.takePendingEvent();
      UserExportService.queuePending({'jobId': 'j1', 'status': 'ready', 'opened': true});
      final first = UserExportService.takePendingEvent();
      expect(first?['jobId'], 'j1');
      expect(first?['opened'], isTrue);
      expect(UserExportService.takePendingEvent(), isNull);
    });

    test('formatSize and isRunning handle expected values', () {
      expect(UserExportService.formatSize(null), '0 B');
      expect(UserExportService.formatSize(512), '512 B');
      expect(UserExportService.formatSize(2048), '2 KB');
      expect(UserExportService.formatSize(1048576 * 3), '3.0 MB');
      expect(UserExportService.isRunning({'status': 'queued'}), isTrue);
      expect(UserExportService.isRunning({'status': 'running'}), isTrue);
      expect(UserExportService.isRunning({'status': 'ready'}), isFalse);
      expect(UserExportService.isRunning(null), isFalse);
    });
  });

  group('ApiService feature flags', () {
    test('hasFeature fails open before features are loaded', () {
      final api = _FakeApiService();
      expect(api.hasFeature('schedule_import'), isTrue);
      expect(api.hasFeature('defense_plan'), isTrue);
    });
  });

  group('ScheduleImportScreen', () {
    testWidgets('Swap red and blue updates displayed TextFormField values', (tester) async {
      final api = _FakeApiService(onRequest: (method, path, {body, query}) async {
        if (path == '/api/matches/import/parse-text') {
          return const ApiResponse.success({
            'rows': [
              {
                'compLevel': 'qm',
                'matchNumber': 1,
                'red': [254, 1678, 118],
                'blue': [971, 2056, 1114],
              }
            ],
            'issues': [],
            'diffs': [
              {'status': 'new'}
            ],
            'removed': [],
          });
        }
        return const ApiResponse.success({'issues': [], 'diffs': [{'status': 'new'}], 'removed': []});
      });

      await tester.pumpWidget(MaterialApp(home: ScheduleImportScreen(apiService: api, eventKey: '2026test')));
      await tester.enterText(find.byType(TextField), 'Q1 254 1678 118 971 2056 1114');
      await tester.tap(find.text('Read schedule'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextFormField, '254 1678 118'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, '971 2056 1114'), findsOneWidget);

      await tester.tap(find.text('Swap red and blue'));
      await tester.pumpAndSettle();

      // After swapping, Red field must now show 971 2056 1114 and Blue field 254 1678 118.
      final redField = tester.widget<TextFormField>(find.byType(TextFormField).at(1));
      final blueField = tester.widget<TextFormField>(find.byType(TextFormField).at(2));
      expect(redField.initialValue, '971 2056 1114');
      expect(blueField.initialValue, '254 1678 118');
    });
  });

  group('SeasonRolloverScreen', () {
    testWidgets('disposes cleanly without leaking controllers', (tester) async {
      final api = _FakeApiService(onRequest: (method, path, {body, query}) async {
        return const ApiResponse.success({
          'currentYear': 2026,
          'suggestedYear': 2027,
          'totalEntries': 0,
          'approxBytes': 0,
          'activeBanners': 0,
          'events': [],
        });
      });
      await tester.pumpWidget(MaterialApp(home: SeasonRolloverScreen(apiService: api)));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pumpAndSettle();
    });
  });
}
