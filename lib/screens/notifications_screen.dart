import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/app_notification_model.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/notification_center_service.dart';
import '../theme/app_ui.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _auth = AuthService();
  final _firestore = FirestoreService();
  final _notificationCenter = NotificationCenterService.instance;
  bool _updatingPermissions = false;
  bool _runningBulkAction = false;

  Future<void> _requestSystemNotifications() async {
    if (_updatingPermissions) {
      return;
    }

    setState(() => _updatingPermissions = true);
    try {
      final granted = await _notificationCenter.requestPermissions();
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            granted
                ? 'System notifications are enabled.'
                : 'System notifications are currently unavailable or denied.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _updatingPermissions = false);
      }
    }
  }

  Future<void> _markAllRead(String uid) async {
    if (_runningBulkAction) {
      return;
    }

    setState(() => _runningBulkAction = true);
    try {
      await _firestore.markAllNotificationsRead(uid);
    } finally {
      if (mounted) {
        setState(() => _runningBulkAction = false);
      }
    }
  }

  Future<void> _clearAll(String uid) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear all notifications?'),
        content: const Text(
          'This will permanently remove all notifications from your history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );

    if (confirmed != true || _runningBulkAction) {
      return;
    }

    setState(() => _runningBulkAction = true);
    try {
      await _firestore.clearNotifications(uid);
    } finally {
      if (mounted) {
        setState(() => _runningBulkAction = false);
      }
    }
  }

  Future<void> _toggleRead(String uid, AppNotification notification) {
    return _firestore.markNotificationRead(
      uid,
      notification.id,
      isRead: !notification.isRead,
    );
  }

  Future<void> _deleteNotification(String uid, String notificationId) {
    return _firestore.deleteNotification(uid, notificationId);
  }

  Future<bool> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete notification?'),
        content: const Text('This notification will be removed permanently.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _openNotification(AppNotification notification) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      return;
    }

    if (!notification.isRead) {
      await _firestore.markNotificationRead(uid, notification.id);
    }

    final route = notification.actionRoute;
    if (!mounted || route == null || route == '/notifications') {
      return;
    }
    await Navigator.of(context).pushNamed(route);
  }

  @override
  Widget build(BuildContext context) {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      return const AppScreenShell(
        title: 'Notifications',
        child: Center(child: Text('Not logged in')),
      );
    }

    return AppScreenShell(
      title: 'Notifications',
      subtitle: 'Performance insights, prediction alerts, and next actions',
      actions: [
        IconButton(
          onPressed: _runningBulkAction ? null : () => _markAllRead(uid),
          icon: const Icon(Icons.done_all_rounded),
          color: Colors.white,
          tooltip: 'Mark all read',
        ),
        IconButton(
          onPressed: _runningBulkAction ? null : () => _clearAll(uid),
          icon: const Icon(Icons.delete_sweep_rounded),
          color: Colors.white,
          tooltip: 'Clear all',
        ),
      ],
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _firestore.userNotificationsStream(uid),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final notifications =
              (snapshot.data?.docs ??
                      const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                  .map((doc) => AppNotification.fromMap(doc.id, doc.data()))
                  .toList();
          final unreadCount = notifications
              .where((item) => !item.isRead)
              .length;

          return Column(
            children: [
              AppSurfaceCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppUiColors.primaryBlue.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.notifications_active_rounded,
                        color: AppUiColors.primaryBlue,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            unreadCount == 0
                                ? 'All caught up'
                                : '$unreadCount unread notification${unreadCount == 1 ? '' : 's'}',
                            style: const TextStyle(
                              color: AppUiColors.title,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            notifications.isEmpty
                                ? 'New alerts will appear here after assessments and predictions are processed.'
                                : 'Notifications are generated from assessment results, semester trends, predictions, and recommendations.',
                            style: const TextStyle(color: AppUiColors.body),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _updatingPermissions
                                    ? null
                                    : _requestSystemNotifications,
                                icon: const Icon(
                                  Icons.notifications_outlined,
                                  size: 18,
                                ),
                                label: const Text('Enable Device Alerts'),
                              ),
                              if (unreadCount > 0)
                                OutlinedButton.icon(
                                  onPressed: _runningBulkAction
                                      ? null
                                      : () => _markAllRead(uid),
                                  icon: const Icon(
                                    Icons.mark_email_read_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Mark All Read'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (notifications.isEmpty)
                const Expanded(
                  child: Center(child: Text('No notifications yet')),
                )
              else
                Expanded(
                  child: ListView.separated(
                    itemCount: notifications.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final notification = notifications[index];
                      return Dismissible(
                        key: ValueKey(notification.id),
                        direction: DismissDirection.endToStart,
                        confirmDismiss: (_) => _confirmDelete(),
                        onDismissed: (_) =>
                            _deleteNotification(uid, notification.id),
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          decoration: BoxDecoration(
                            color: const Color(0xFFD32F2F),
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: const Icon(
                            Icons.delete_outline_rounded,
                            color: Colors.white,
                          ),
                        ),
                        child: AppSurfaceCard(
                          padding: const EdgeInsets.all(10),
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            onTap: () => _openNotification(notification),
                            leading: CircleAvatar(
                              backgroundColor: _typeColor(
                                notification.type,
                              ).withValues(alpha: 0.12),
                              child: Icon(
                                _typeIcon(notification.type),
                                color: _typeColor(notification.type),
                              ),
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    notification.title,
                                    style: TextStyle(
                                      fontWeight: notification.isRead
                                          ? FontWeight.w600
                                          : FontWeight.w800,
                                      color: AppUiColors.title,
                                    ),
                                  ),
                                ),
                                if (!notification.isRead)
                                  Container(
                                    width: 10,
                                    height: 10,
                                    decoration: const BoxDecoration(
                                      color: AppUiColors.primaryBlue,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                              ],
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(notification.message),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      _buildMetaChip(
                                        label: notification.type,
                                        color: _typeColor(notification.type),
                                      ),
                                      if (notification.classLevel != null &&
                                          notification.classLevel!.isNotEmpty)
                                        _buildMetaChip(
                                          label: notification.classLevel!,
                                          color: AppUiColors.secondaryBlue,
                                        ),
                                      _buildMetaChip(
                                        label: _formatDate(
                                          notification.createdAt,
                                        ),
                                        color: AppUiColors.body,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            trailing: PopupMenuButton<String>(
                              onSelected: (value) async {
                                if (value == 'toggle-read') {
                                  await _toggleRead(uid, notification);
                                } else if (value == 'delete') {
                                  if (await _confirmDelete()) {
                                    await _deleteNotification(
                                      uid,
                                      notification.id,
                                    );
                                  }
                                }
                              },
                              itemBuilder: (context) => [
                                PopupMenuItem(
                                  value: 'toggle-read',
                                  child: Text(
                                    notification.isRead
                                        ? 'Mark as unread'
                                        : 'Mark as read',
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Delete'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMetaChip({required String label, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  IconData _typeIcon(String type) {
    switch (type) {
      case 'performance':
        return Icons.trending_up_rounded;
      case 'prediction':
        return Icons.insights_rounded;
      case 'suggestion':
        return Icons.auto_awesome_rounded;
      default:
        return Icons.notifications_active_rounded;
    }
  }

  Color _typeColor(String type) {
    switch (type) {
      case 'performance':
        return const Color(0xFF0F8B8D);
      case 'prediction':
        return const Color(0xFFB26A00);
      case 'suggestion':
        return const Color(0xFF1F5FE5);
      default:
        return AppUiColors.body;
    }
  }

  String _formatDate(DateTime dateTime) {
    final local = dateTime.toLocal();
    final twoDigitMonth = local.month.toString().padLeft(2, '0');
    final twoDigitDay = local.day.toString().padLeft(2, '0');
    final twoDigitHour = local.hour.toString().padLeft(2, '0');
    final twoDigitMinute = local.minute.toString().padLeft(2, '0');
    return '$twoDigitDay/$twoDigitMonth ${local.year} $twoDigitHour:$twoDigitMinute';
  }
}
