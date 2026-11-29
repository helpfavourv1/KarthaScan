import 'core/services/ad_touch_counter.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/models/export_job.dart';
import 'core/services/export_service.dart' show FilterType;
import 'screens/convert_screen.dart';
import 'screens/debug_logs_screen.dart';
import 'screens/export_screen.dart';
import 'screens/folder_screen.dart';
import 'screens/home_screen.dart';
import 'screens/manual_crop_screen.dart';
import 'screens/migration_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/paywall_screen.dart';
import 'screens/scan_detail_screen.dart';
import 'screens/full_screen_edit_screen.dart';
import 'screens/settings_screen.dart';
import 'core/services/notification_service.dart';

final _navigatorKey = GlobalKey<NavigatorState>();

/// A context that sits below the app's Navigator, for showing sheets from
/// outside any screen. Null before the first frame.
BuildContext? rootOverlayContext() => _navigatorKey.currentState?.overlay?.context;
OverlayState? rootOverlay() => _navigatorKey.currentState?.overlay;

GoRouter buildRouter({String initialLocation = '/'}) {
  // Listen for notification taps
  NotificationService.instance.pendingPayload.addListener(() {
    final payload = NotificationService.instance.pendingPayload.value;
    if (payload == null) return;
    
    if (payload.startsWith('doc:')) {
      final docId = payload.substring(4);
      // Navigate to document detail
      final context = _navigatorKey.currentContext;
      if (context != null) {
        context.push('/scan/$docId');
      }
    }
    
    NotificationService.instance.pendingPayload.value = null;
  });

  return GoRouter(
    initialLocation: initialLocation,
    navigatorKey: _navigatorKey,
    observers: <NavigatorObserver>[BlockingDialogWatcher()],
    routes: <RouteBase>[
      GoRoute(
        path: '/',
        builder: (BuildContext context, GoRouterState state) => const HomeScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (BuildContext context, GoRouterState state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/scan/:id',
        builder: (BuildContext context, GoRouterState state) {
          final String id = state.pathParameters['id']!;
          return ScanDetailScreen(documentId: id);
        },
      ),
      GoRoute(
        path: '/edit/:id',
        builder: (BuildContext context, GoRouterState state) {
          final String id = state.pathParameters['id']!;
          final Object? extra = state.extra;
          final bool startInFillMode = extra is Map<String, dynamic> && extra['fill'] == true;
          return FullScreenEditScreen(documentId: id, startInFillMode: startInFillMode);
        },
      ),
      GoRoute(
        path: '/folder/:id',
        builder: (BuildContext context, GoRouterState state) {
          final String id = state.pathParameters['id']!;
          return FolderScreen(folderId: id);
        },
      ),
      GoRoute(
        path: '/settings',
        builder: (BuildContext context, GoRouterState state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/export',
        builder: (BuildContext context, GoRouterState state) {
          final Object? extra = state.extra;
          List<String> documentIds = const <String>[];
          ExportFormat? initialFormat;
          CompressionTier? initialCompression;
          int? initialTargetMB;
          FilterType? initialFilter;
          if (extra is List<String>) {
            documentIds = extra;
          } else if (extra is Map<String, dynamic>) {
            documentIds = (extra['ids'] as List<String>?) ?? const <String>[];
            final String? formatName = extra['format'] as String?;
            if (formatName != null) {
              initialFormat = ExportFormat.values.firstWhere(
                (ExportFormat e) => e.name == formatName,
                orElse: () => ExportFormat.pdf,
              );
            }
            initialTargetMB = extra['targetMB'] as int?;
            initialFilter = extra['filter'] == 'blackAndWhite' ? FilterType.blackAndWhite : null;
            final String? tierName = extra['compression'] as String?;
            if (tierName != null) {
              for (final CompressionTier t in CompressionTier.values) {
                if (t.name == tierName) initialCompression = t;
              }
            }
          }
          return ExportScreen(documentIds: documentIds, initialFormat: initialFormat, initialCompression: initialCompression, initialTargetMB: initialTargetMB, initialFilter: initialFilter);
        },
      ),
      GoRoute(
        path: '/migration',
        builder: (BuildContext context, GoRouterState state) => const MigrationScreen(),
      ),
      GoRoute(
        path: '/manual-crop',
        builder: (BuildContext context, GoRouterState state) => const ManualCropScreen(),
      ),
      GoRoute(
        path: '/paywall',
        builder: (BuildContext context, GoRouterState state) => const PaywallScreen(),
      ),
      GoRoute(
        path: '/convert',
        builder: (BuildContext context, GoRouterState state) {
          final String path = state.uri.queryParameters['path'] ?? '';
          final String type = state.uri.queryParameters['type'] ?? 'unknown';
          return ConvertScreen(sourcePath: path, sourceType: type);
        },
      ),
      GoRoute(
        path: '/debug-logs',
        builder: (BuildContext context, GoRouterState state) => const DebugLogsScreen(),
      ),
    ],
  );
}
