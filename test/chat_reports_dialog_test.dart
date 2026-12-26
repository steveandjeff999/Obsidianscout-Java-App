import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidianscout_app/models/api_response.dart';
import 'package:obsidianscout_app/models/chat_models.dart';
import 'package:obsidianscout_app/screens/chat_screen.dart';
import 'package:obsidianscout_app/services/api_service.dart';
import 'package:obsidianscout_app/widgets/chat_reports_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiService {
  bool works = true;
  bool admin = true;
  bool chat = true;
  bool hidden = false;

  @override
  bool get isAdmin => admin;
  @override
  Future<bool> fetchChatEnabled() async => chat;
  @override
  Future<String> fetchCurrentUserRole() async => admin ? 'SUPERADMIN' : 'SCOUT';
  @override
  Future<List<String>> fetchChatGroups() async => ['general'];
  @override
  Future<List<ChatMessageModel>> fetchChatMessages(String groupName) async => [
        ChatMessageModel.fromJson({'id': 'm1', 'userId': 'u2', 'username': 'someone', 'content': 'rude', 'createdAt': '2026-01-01T00:00:00Z', 'isHidden': hidden}),
      ];
  @override
  Future<ApiResponse<void>> setChatMessageHidden(String messageId, bool value) async {
    hidden = value;
    return const ApiResponse.success(null);
  }
  @override
  Future<List<String>> fetchChatTeamUsers() async => [];
  @override
  Future<Map<String, ChatGroupUnreadModel>> fetchChatUnreadStatus() async => {};
  @override
  Future<bool> markChatGroupRead(String groupName) async => true;
  final resolved = <List<Object?>>[];
  final reports = [
    for (final id in ['r1', 'r2'])
      {
        'id': id, 'teamNumber': 254, 'program': 'FRC', 'groupName': 'main', 'messageContent': 'rude $id',
        'messageSentAt': '2026-01-01T00:00:00Z', 'reportedUsername': 'someone', 'reporterUsername': 'scout',
        'reason': 'harassment', 'details': '', 'createdAt': '2026-01-01T00:01:00Z', 'messageExists': id == 'r1',
        'currentContent': id == 'r1' ? 'less rude' : null,
      },
  ];

  @override
  Future<ApiResponse<List<Map<String, dynamic>>>> fetchChatReports() async => ApiResponse.success([...reports]);

  @override
  Future<ApiResponse<void>> resolveChatReport(String reportId, {bool deleteMessage = false, bool hideMessage = false, String? newContent}) async {
    if (!works) return const ApiResponse.error(message: 'no luck');
    resolved.add([reportId, if (deleteMessage) 'delete', if (hideMessage) 'hide', if (newContent != null) newContent]);
    reports.removeWhere((report) => report['id'] == reportId);
    return const ApiResponse.success(null);
  }
}

void main() {
  testWidgets('an admin reads, edits and closes reported messages', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final api = _Api();
    await tester.pumpWidget(MaterialApp(home: ChatReportsDialog(apiService: api)));
    await tester.pumpAndSettle();
    expect(find.text('rude r1'), findsOneWidget);
    expect(find.text('less rude'), findsOneWidget);
    // A deleted message can't be edited or deleted again.
    expect(find.text('Edit Message'), findsOneWidget);
    expect(find.text('Delete message'), findsOneWidget);

    await tester.tap(find.text('Edit Message'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'less rude');
    await tester.enterText(find.byType(TextField), ' polite ');
    api.works = false;
    await tester.tap(find.text('Save and close report'));
    await tester.pumpAndSettle();
    expect(find.text('no luck'), findsOneWidget);
    expect(find.text(' polite '), findsOneWidget);
    api.works = true;
    await tester.tap(find.text('Save and close report'));
    await tester.pumpAndSettle();
    expect(find.text('rude r1'), findsNothing);

    await tester.tap(find.text('Close report'));
    await tester.pumpAndSettle();
    expect(find.text('No reports to review.'), findsOneWidget);
    expect(api.resolved, [['r1', 'polite'], ['r2']]);
  });

  testWidgets('an admin hides a message from a report or its menu, and shows it again', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final api = _Api();
    await tester.pumpWidget(MaterialApp(home: ChatReportsDialog(apiService: api)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide from non-admins'));
    await tester.pumpAndSettle();
    expect(api.resolved, [['r1', 'hide']]);

    Future<void> choose(String label) async {
      await tester.tap(find.byIcon(Icons.more_horiz_rounded));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text(label));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    await tester.pumpWidget(MaterialApp(home: ChatScreen(apiService: api)));
    await tester.pump(const Duration(seconds: 1));
    await choose('Hide from non-admins');
    expect(api.hidden, isTrue);
    expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
    await choose('Show to everyone');
    expect(api.hidden, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  for (final chat in [true, false]) {
    testWidgets('only admins can open reports from chat, chat enabled: $chat', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      for (final admin in [false, true]) {
        final api = _Api()
          ..admin = admin
          ..chat = chat;
        await tester.pumpWidget(MaterialApp(home: ChatScreen(key: ValueKey(admin), apiService: api)));
        await tester.pump(const Duration(seconds: 1));
        expect(find.byKey(const Key('chat-reports')), admin ? findsOneWidget : findsNothing);
      }
      await tester.tap(find.byKey(const Key('chat-reports')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('rude r1'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
