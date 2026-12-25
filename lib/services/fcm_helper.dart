import 'user_export_service.dart';
import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'api_service.dart';
import 'home_widget_service.dart';
import 'watch_scout_bridge.dart';
import '../models/agent_models.dart' show AgentPushTarget, agentPushTarget;
import '../models/slack_models.dart';
import '../widgets/slack_banner_overlay.dart';

/// Silent pushes that arrive while the app is in the background or closed. Runs in its own isolate.
@pragma('vm:entry-point')
Future<void> obsidianFcmBackgroundHandler(RemoteMessage message) async {
  if (message.data['type'] == 'widget_refresh') {
    await HomeWidgetService.handleRefreshPush();
  }
}

class FcmHelper {
  static String? currentFcmToken;
  static bool _isFirebaseInitialized = false;
  static StreamSubscription<RemoteMessage>? _messageSubscription;
  static StreamSubscription<String>? _tokenRefreshSubscription;
  static StreamSubscription<RemoteMessage>? _messageOpenedAppSubscription;

  static bool get _isApple =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS);

  /// APNs registration finishes a moment after permission is granted; poll briefly instead of failing getToken().
  static Future<bool> _waitForApnsToken() async {
    for (var i = 0; i < 20; i++) {
      if (await FirebaseMessaging.instance.getAPNSToken() != null) return true;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return false;
  }

  static Future<void> initializeDynamicFcm(ApiService apiService, Function(String groupName) onNavigateToChat,
      {void Function(AgentPushTarget target)? onOpenAgent}) async {
    // FCM is supported on Android, iOS, macOS, and Web.
    // Windows and Linux desktop use WebSocket notification service.
    if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.linux)) {
      return;
    }

    try {
      final config = await apiService.fetchFcmPublicConfig();
      if (config == null || config['enabled'] != true) {
        return;
      }

      var apiKey = config['apiKey'] as String? ?? '';
      var appId = config['appId'] as String? ?? '';
      final messagingSenderId = config['messagingSenderId'] as String? ?? '';
      final projectId = config['projectId'] as String? ?? '';

      // iOS and macOS need the Firebase project's iOS app (and its API key); the Android app ID is rejected there.
      if (_isApple) {
        final appleAppId = config['appleAppId'] as String? ?? '';
        if (appleAppId.isEmpty) {
          debugPrint('[FCM] No iOS / macOS app configured on the server; push notifications are off on this device.');
          return;
        }
        appId = appleAppId;
        apiKey = (config['appleApiKey'] as String? ?? '').ifEmpty(apiKey);
      }

      if (apiKey.isEmpty || projectId.isEmpty) {
        return;
      }

      if (!_isFirebaseInitialized) {
        try {
          await Firebase.initializeApp(
            options: FirebaseOptions(
              apiKey: apiKey,
              appId: appId.ifEmpty('1:100000000000:android:default'),
              messagingSenderId: messagingSenderId.ifEmpty('100000000000'),
              projectId: projectId,
            ),
          );
          _isFirebaseInitialized = true;
        } catch (e) {
          if (e.toString().contains('duplicate-app') || e.toString().contains('already exists')) {
            _isFirebaseInitialized = true;
          }
        }
      }

      if (!_isFirebaseInitialized) return;

      // Silent "widgets are out of date" pushes: fetch now in the foreground, hand to the widgets otherwise.
      FirebaseMessaging.onBackgroundMessage(obsidianFcmBackgroundHandler);
      _messageSubscription?.cancel();
      _messageSubscription = FirebaseMessaging.onMessage.listen((message) {
        final type = message.data['type']?.toString();
        if (type == 'widget_refresh') {
          HomeWidgetService.instance.requestRefresh();
          return;
        }
        // The socket may be on another server than the one that made the export; MainShell drops repeats.
        if (type == 'user_export') UserExportService.emit(Map<String, dynamic>.from(message.data));
        // In the foreground the notification socket usually shows it first; the overlay skips ids it has shown.
        if (type == 'slack') {
          final banner = _slackBannerFrom(message);
          SlackBannerOverlay.show(banner);
          final title = banner.author.isNotEmpty ? '${banner.channel} · ${banner.author}' : banner.channel;
          unawaited(WatchScoutBridge.instance.notifyWatch(
            id: banner.id.isNotEmpty ? 'slack:${banner.id}' : null,
            title: title,
            body: banner.text,
            category: 'slack',
          ));
          return;
        }
        final title = message.notification?.title ?? message.data['title']?.toString() ?? '';
        final body = message.notification?.body ?? message.data['body']?.toString() ?? '';
        if (title.isNotEmpty || body.isNotEmpty) {
          unawaited(WatchScoutBridge.instance.notifyWatch(
            id: message.messageId,
            title: title.isNotEmpty ? title : 'ObsidianScout',
            body: body,
            category: type ?? 'push',
            section: type == 'chat' ? 'chat' : '',
          ));
        }
      });

      // Configure foreground notifications
      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      // Request notification permissions
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      // Fetch and register FCM token. On iOS / macOS getToken() throws until APNs has handed over its token.
      if (_isApple && !await _waitForApnsToken()) {
        debugPrint('[FCM] No APNs token; check the Push Notifications capability and the APNs key in Firebase.');
        await setupNotificationListeners(onNavigateToChat, onOpenAgent: onOpenAgent);
        return;
      }
      currentFcmToken = await FirebaseMessaging.instance.getToken();
      if (currentFcmToken != null && currentFcmToken!.isNotEmpty) {
        final platformStr = kIsWeb ? 'web' : defaultTargetPlatform.name;
        await apiService.registerFcmToken(currentFcmToken!, platformStr);
      }

      // Listen for token refreshes
      _tokenRefreshSubscription?.cancel();
      _tokenRefreshSubscription = FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
        currentFcmToken = newToken;
        final platformStr = kIsWeb ? 'web' : defaultTargetPlatform.name;
        apiService.registerFcmToken(newToken, platformStr);
      });

      // Set up notification tap listeners immediately
      await setupNotificationListeners(onNavigateToChat, onOpenAgent: onOpenAgent);
    } catch (e) {
      debugPrint('[FCM] Dynamic bootstrap failed: $e');
    }
  }

  static Future<void> setupNotificationListeners(Function(String groupName) onNavigateToChat,
      {void Function(AgentPushTarget target)? onOpenAgent}) async {
    if (!_isFirebaseInitialized) return;
    try {
      // Handle background notification tap
      _messageOpenedAppSubscription?.cancel();
      _messageOpenedAppSubscription = FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        if (message.data['type'] == 'user_export') {
          UserExportService.emit({...message.data, 'opened': true});
          return;
        }
        if (message.data['type'] == 'slack') {
          SlackBannerOverlay.open(_slackBannerFrom(message));
          return;
        }
        final agent = agentPushTarget(message.data);
        if (agent != null) {
          onOpenAgent?.call(agent);
          return;
        }
        final groupName = message.data['groupName'] as String? ?? 'general';
        debugPrint('[FCM] Notification tapped in background: group=$groupName');
        onNavigateToChat(groupName);
      });

      // Handle terminated app launch from notification
      final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
      if (initialMessage != null && initialMessage.data['type'] == 'user_export') {
        // MainShell picks this up on subscribe via takePendingEvent() regardless of cold-start timing.
        UserExportService.queuePending({...initialMessage.data, 'opened': true});
      } else if (initialMessage != null && initialMessage.data['type'] == 'slack') {
        SlackBannerOverlay.open(_slackBannerFrom(initialMessage));
      } else if (initialMessage != null && agentPushTarget(initialMessage.data) != null) {
        onOpenAgent?.call(agentPushTarget(initialMessage.data)!);
      } else if (initialMessage != null) {
        final groupName = initialMessage.data['groupName'] as String? ?? 'general';
        debugPrint('[FCM] Terminated app launched from notification: group=$groupName');
        onNavigateToChat(groupName);
      }
    } catch (e) {
      debugPrint('[FCM] Listener setup failed: $e');
    }
  }

  static SlackBanner _slackBannerFrom(RemoteMessage message) {
    final title = message.data['title'] as String? ?? message.notification?.title ?? 'Slack';
    final parts = title.split(' · ');
    return SlackBanner(
      id: message.data['slackNotificationId'] as String? ?? '',
      channel: parts.first,
      author: parts.length > 1 ? parts.sublist(1).join(' · ') : '',
      text: message.data['body'] as String? ?? message.notification?.body ?? '',
      url: message.data['url'] as String? ?? '',
      mentioned: false,
    );
  }

  static Future<void> unregisterOnLogout(ApiService apiService) async {
    if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.linux)) {
      return;
    }

    try {
      if (currentFcmToken != null && currentFcmToken!.isNotEmpty) {
        await apiService.unregisterFcmToken(currentFcmToken!);
        currentFcmToken = null;
      }
      if (_isFirebaseInitialized) {
        final token = await FirebaseMessaging.instance.getToken();
        if (token != null && token.isNotEmpty) {
          await apiService.unregisterFcmToken(token);
          await FirebaseMessaging.instance.deleteToken();
        }
      }
    } catch (e) {
      debugPrint('[FCM] Unregister on logout failed: $e');
    }
  }
}

extension _StringExt on String {
  String ifEmpty(String fallback) => isNotEmpty ? this : fallback;
}
