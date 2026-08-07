import 'package:flutter/material.dart';

class AppUiColors {
  static const Color primaryBlue = Color(0xFF1F5FE5);
  static const Color secondaryBlue = Color(0xFF3B82F6);
  static const Color pageBackground = Color(0xFFF2F4F8);
  static const Color surface = Colors.white;
  static const Color title = Color(0xFF071226);
  static const Color body = Color(0xFF4B5A6A);
  static const Color border = Color(0xFFE2E7F0);
}

class AppScreenShell extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget>? actions;
  final EdgeInsetsGeometry contentPadding;
  final Widget? drawer;
  final bool showBackButton;

  const AppScreenShell({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
    this.actions,
    this.contentPadding = const EdgeInsets.fromLTRB(18, 18, 18, 18),
    this.drawer,
    this.showBackButton = true,
  });

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final canPop = showBackButton && Navigator.of(context).canPop();

    return Scaffold(
      backgroundColor: AppUiColors.pageBackground,
      drawer: drawer,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: AppUiColors.primaryBlue,
            padding: EdgeInsets.fromLTRB(14, topInset + 10, 14, 18),
            child: Column(
              children: [
                Row(
                  children: [
                    if (canPop)
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_back_rounded),
                        color: Colors.white,
                      )
                    else if (drawer != null)
                      Builder(
                        builder: (context) => IconButton(
                          onPressed: () => Scaffold.of(context).openDrawer(),
                          icon: const Icon(Icons.menu_rounded),
                          color: Colors.white,
                        ),
                      )
                    else
                      const SizedBox(width: 48),
                    Expanded(
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              color: Colors.white,
                              letterSpacing: 0.2,
                            ),
                      ),
                    ),
                    if (actions == null || actions!.isEmpty)
                      const SizedBox(width: 48)
                    else
                      Row(mainAxisSize: MainAxisSize.min, children: actions!),
                  ],
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    subtitle!,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: const Color(0xFFDCE7FF),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: AppUiColors.pageBackground,
                borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
              ),
              child: Padding(padding: contentPadding, child: child),
            ),
          ),
        ],
      ),
    );
  }
}

class AppSurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const AppSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppUiColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppUiColors.border),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF202A44).withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}
