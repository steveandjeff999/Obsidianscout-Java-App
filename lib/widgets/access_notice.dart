import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/api_service.dart';
import 'obsidian_feedback.dart';

/// Says which page was refused and why, in the website's words (static/js/base/access.js).
void showAccessNotice(BuildContext context, ApiService api, {required String pageId, required String pageName}) {
  final role = (api.currentUser?.role ?? 'SCOUT').toLowerCase();
  final roleName = context.tr('access.role.$role', role.isEmpty ? role : role[0].toUpperCase() + role.substring(1));
  final reason = switch (api.pageDenialReason(pageId)) {
    PageDenial.personal =>
      context.tr('access.reason_personal', 'This is an optional tool. Turn on Non-Scouting Tools in your Settings to use it.'),
    PageDenial.feature => context.tr('access.reason_feature', 'This feature is turned off for your team.'),
    PageDenial.superadmin =>
      context.tr('access.reason_superadmin', 'This page is for the people who run this server, not for team accounts.'),
    PageDenial.admin => context.tr('access.reason_admin',
        'Only team admins can use this page. Your role is {role}. Ask a team admin if you need something changed there.'),
    PageDenial.role => context.tr('access.reason_role',
        "Your account's role ({role}) doesn't include this page. A team admin can add it in Admin Settings, under Permissions."),
  };
  ObsidianFeedback.showWarning(
    context,
    title: context.tr('access.title', "You can't open {page}").replaceAll('{page}', pageName),
    message: reason.replaceAll('{role}', roleName),
    icon: Icons.lock_rounded,
    duration: const Duration(seconds: 8),
  );
}
