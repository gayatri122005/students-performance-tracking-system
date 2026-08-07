import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../state/app_connectivity_controller.dart';

class NetworkGuardService {
  static DateTime? _lastAlertAt;
  static String? _lastAlertKey;
  static const Duration _alertCooldown = Duration(seconds: 3);

  static Future<bool> requireInternet(
    BuildContext context, {
    required String message,
    required String dedupeKey,
    bool refresh = true,
  }) async {
    final connectivity = context.read<AppConnectivityController>();
    if (!connectivity.initialized || refresh) {
      await connectivity.refreshStatus();
    }
    if (!context.mounted) {
      return false;
    }
    if (!connectivity.isOffline) {
      return true;
    }

    _showMessage(
      context,
      message: message,
      dedupeKey: dedupeKey,
    );
    return false;
  }

  static void showOfflineMessage(
    BuildContext context, {
    required String message,
    required String dedupeKey,
  }) {
    _showMessage(
      context,
      message: message,
      dedupeKey: dedupeKey,
    );
  }

  static void _showMessage(
    BuildContext context, {
    required String message,
    required String dedupeKey,
  }) {
    final now = DateTime.now();
    if (_lastAlertKey == dedupeKey &&
        _lastAlertAt != null &&
        now.difference(_lastAlertAt!) < _alertCooldown) {
      return;
    }
    _lastAlertKey = dedupeKey;
    _lastAlertAt = now;

    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }
}
