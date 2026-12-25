import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/services/api_service.dart';
import 'package:obsidianscout_app/widgets/obsidian_banner_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockBannerApiService extends ApiService {
  List<Map<String, dynamic>> mockBanners = [];
  int fetchCallCount = 0;
  final StreamController<bool> _onlineController = StreamController<bool>.broadcast();

  @override
  bool get isOnline => true;

  @override
  Stream<bool> get onOnlineStatusChanged => _onlineController.stream;

  @override
  Future<List<Map<String, dynamic>>> fetchBanners() async {
    fetchCallCount++;
    return List<Map<String, dynamic>>.from(mockBanners);
  }

  void dispose() {
    _onlineController.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('ObsidianBannerWidget updates banners periodically every 10 seconds and eliminates stale banners', (tester) async {
    final mockApi = _MockBannerApiService();
    mockApi.mockBanners = [
      {
        'id': 'banner-1',
        'message': 'Initial Stale Banner',
        'bannerType': 'info',
        'isDismissible': false,
      },
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ObsidianBannerWidget(apiService: mockApi),
        ),
      ),
    );

    // Initial load
    await tester.pump();
    expect(find.text('Initial Stale Banner'), findsOneWidget);
    expect(mockApi.fetchCallCount, 1);

    // Advance 5 seconds - should NOT have polled yet
    await tester.pump(const Duration(seconds: 5));
    expect(mockApi.fetchCallCount, 1);
    expect(find.text('Initial Stale Banner'), findsOneWidget);

    // Update the server banners (simulate stale banner removed, new banner added)
    mockApi.mockBanners = [
      {
        'id': 'banner-2',
        'message': 'Fresh Updated Banner',
        'bannerType': 'warning',
        'isDismissible': false,
      },
    ];

    // Advance another 5 seconds (total 10 seconds elapsed)
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();

    expect(mockApi.fetchCallCount, 2);
    // The stale banner should be gone!
    expect(find.text('Initial Stale Banner'), findsNothing);
    // The new banner should be displayed!
    expect(find.text('Fresh Updated Banner'), findsOneWidget);

    // Advance another 10 seconds with empty banners (simulate banner deleted / expired)
    mockApi.mockBanners = [];
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();

    expect(mockApi.fetchCallCount, 3);
    expect(find.text('Fresh Updated Banner'), findsNothing);

    // Cleanup widget tree to trigger dispose
    await tester.pumpWidget(const SizedBox.shrink());
    mockApi.dispose();
  });

  testWidgets('a closed banner stays closed after a restart', (tester) async {
    final mockApi = _MockBannerApiService();
    mockApi.mockBanners = [
      {'id': 'lunch-1', 'message': 'Lunch is ready!', 'bannerType': 'info', 'isDismissible': true},
      {'id': 'other', 'message': 'Pits close at 6', 'bannerType': 'info', 'isDismissible': true},
    ];
    Widget app() => MaterialApp(home: Scaffold(body: ObsidianBannerWidget(apiService: mockApi)));

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('Lunch is ready!'), findsNothing);
    expect(find.text('Pits close at 6'), findsOneWidget);

    // New widget state and a fresh read of the saved preferences, as on a new launch.
    await tester.pumpWidget(const SizedBox.shrink());
    final saved = (await SharedPreferences.getInstance()).getStringList('obsidianscout.dismissedBanners');
    expect(saved, ['lunch-1']);
    SharedPreferences.setMockInitialValues({'obsidianscout.dismissedBanners': saved!});
    // A new announcement with the same text is a different banner and still shows.
    mockApi.mockBanners.add(
      {'id': 'lunch-2', 'message': 'Lunch is ready!', 'bannerType': 'info', 'isDismissible': true},
    );
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Lunch is ready!'), findsOneWidget);
    expect(find.text('Pits close at 6'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    mockApi.dispose();
  });

  testWidgets('a closed built-in warning comes back after a restart', (tester) async {
    final mockApi = _MockBannerApiService();
    mockApi.mockBanners = [
      {'id': 'sys-no-event-key', 'message': 'No Event Key', 'bannerType': 'warning', 'isDismissible': true},
    ];
    Widget app() => MaterialApp(home: Scaffold(body: ObsidianBannerWidget(apiService: mockApi)));

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.text('No Event Key'), findsNothing);
    // Still closed after the next refresh.
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
    expect(find.text('No Event Key'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('No Event Key'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    mockApi.dispose();
  });
}
