import 'package:flutter/material.dart';
import 'dart:math' as math;

/// A single navigation item definition.
class NavItem {
  const NavItem(
    this.title,
    this.subtitle,
    this.icon,
    this.route,
    this.builder,
  );

  final String title;
  final String subtitle;
  final IconData icon;
  final String route;
  final WidgetBuilder builder;
}

/// A card-style navigation button that displays
/// an icon, title, subtitle, and forward arrow.
///
/// Use it in a grid or list to show multiple navigation entries.
class NavCard extends StatelessWidget {
  const NavCard({
    super.key,
    required this.item,
    required this.onOpenInline,
  });

  final NavItem item;
  final VoidCallback onOpenInline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      elevation: 1.5,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpenInline,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double w = constraints.maxWidth;
            final double h = constraints.maxHeight;
            final double s = math.min(w, h);

            // Scaled layout metrics
            final double pad = s * 0.08;
            final double iconSize = s * 0.16;
            final double arrowSize = s * 0.10;
            final double gapSmall = s * 0.03;
            final double gapMed = s * 0.05;

            final TextStyle titleBase = theme.textTheme.titleLarge ?? const TextStyle();
            final TextStyle subtitleBase = theme.textTheme.bodyMedium ?? const TextStyle();

            final TextStyle titleStyle = titleBase.copyWith(
              fontSize: s * 0.13,
              fontWeight: FontWeight.w600,
            );
            final TextStyle subtitleStyle = subtitleBase.copyWith(
              fontSize: s * 0.095,
              color: theme.hintColor,
            );

            return Padding(
              padding: EdgeInsets.all(pad),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(item.icon, size: iconSize, color: theme.colorScheme.primary),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Open',
                        icon: Icon(Icons.arrow_forward_ios, size: arrowSize),
                        onPressed: onOpenInline,
                      ),
                    ],
                  ),
                  SizedBox(height: gapMed),
                  Text(
                    item.title,
                    style: titleStyle,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: gapSmall),
                  Flexible(
                    child: Text(
                      item.subtitle,
                      style: subtitleStyle,
                      softWrap: true,
                      maxLines: 4,
                      overflow: TextOverflow.visible,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class NavDrawer extends StatelessWidget {
  const NavDrawer({
    super.key,
    required this.nav,
    required this.onSelectIndex,
    required this.isAtHome,
    required this.onGoHome,
  });
  final List<NavItem> nav;
  final ValueChanged<int> onSelectIndex;
  final bool isAtHome;
  final VoidCallback onGoHome;
  @override
  Widget build(BuildContext context) => Drawer(
        child: SafeArea(
          child: Column(children: [
            const ListTile(title: Text('Navigate'), leading: Icon(Icons.menu)),
            if (!isAtHome)
              ListTile(
                leading: const Icon(Icons.home_outlined),
                title: const Text('Home'),
                onTap: () {
                  Navigator.pop(context);
                  onGoHome();
                },
              ),
            const Divider(height: 1),
            Expanded(
              child: ListView.separated(
                itemCount: nav.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, i) => ListTile(
                  leading: Icon(nav[i].icon),
                  title: Text(nav[i].title),
                  subtitle: Text(nav[i].subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.pop(context);
                    onSelectIndex(i); // open inline, keep header + floating back
                  },
                ),
              ),
            ),
            const Divider(height: 1),
            ListTile(leading: const Icon(Icons.account_circle_outlined), title: const Text('Profile'), onTap: () => Navigator.pushNamed(context, '/profile')),
            ListTile(leading: const Icon(Icons.settings_outlined), title: const Text('Settings'), onTap: () => Navigator.pushNamed(context, '/settings')),
          ]),
        ),
      );
}

