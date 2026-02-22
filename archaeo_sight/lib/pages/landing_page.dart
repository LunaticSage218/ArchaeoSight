// lib/pages/landing_page.dart (using PopScope instead of deprecated WillPopScope)
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import '../services/logto_client.dart';
import '../services/session.dart';
import '../services/session_storage.dart';
import 'projects_overview.dart';
import '../widgets/nav_cards.dart';
import 'predictions.dart';
import 'sync_page.dart';
import 'help_page.dart';

class LandingPage extends StatefulWidget {
  const LandingPage({super.key});
  @override
  State<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends State<LandingPage> {
  late final Connectivity _connectivity;
  late final StreamSubscription<ConnectivityResult> _connectivitySub;
  bool _isOnline = true;

  final TextEditingController _searchController = TextEditingController();

  // If null => showing landing grid; otherwise showing embedded section.
  int? _activeIndex;

  // Nested navigator for embedded content
  final GlobalKey<NavigatorState> _embeddedNavKey = GlobalKey<NavigatorState>();

  void _openInline(int index) {
    if (index < 0 || index >= _nav.length) return;

    // Switch to embedded mode
    // final wasEmbedded = _activeIndex != null;
    setState(() => _activeIndex = index);

    // After the frame, rebuild the inner navigator stack to the new root
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final builder = _nav[index].builder;
      final nav = _embeddedNavKey.currentState;
      if (nav == null) return;

      // If we were already embedded, replace the stack with the new root.
      // If we just entered embedded mode, do the same (no-op if empty).
      nav.pushAndRemoveUntil(
        MaterialPageRoute(builder: (ctx) => builder(ctx)),
        (route) => false,
      );
    });
  }

  late final List<NavItem> _nav = [
    NavItem('Projects', 'Open, create, manage', Icons.dashboard_outlined, '/projects',
        (ctx) => const ProjectsOverviewPage()),
    NavItem('Model Predictions', 'GBDT results & QA', Icons.insights_outlined, '/predictions',
        (ctx) => const PredictionPage()),
    NavItem('Sync Queue', 'Offline writes & status', Icons.sync_outlined, '/sync',
        (ctx) => const SyncPage()),
    NavItem('Help', 'Docs & contact', Icons.help_outline, '/help',
        (ctx) => const HelpPage()),
  ];

  @override
  void initState() {
    super.initState();
    _connectivity = Connectivity();
    _connectivitySub = _connectivity.onConnectivityChanged.listen((result) {
      final online = result != ConnectivityResult.none;
      if (!mounted) return;
      setState(() => _isOnline = online);
    });

    // Optional: check initial connectivity
    _checkInitialConnectivity();
  }

  Future<void> _checkInitialConnectivity() async {
    final result = await _connectivity.checkConnectivity();
    if (!mounted) return;
    setState(() => _isOnline = result != ConnectivityResult.none);
  }


  @override
  void dispose() {
    _connectivitySub.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showingEmbeddedPage = _activeIndex != null;

    return PopScope(
      // CRITICAL: prevent the root route from popping while embedded.
      canPop: !showingEmbeddedPage,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;

        if (showingEmbeddedPage) {
          // 1) Try to pop inside the embedded navigator first.
          final nav = _embeddedNavKey.currentState;
          if (nav != null) {
            final popped = await nav.maybePop();
            if (popped) return; // inner stack handled the back press
          }
          // 2) No inner pages left; collapse embedded -> landing grid.
          setState(() => _activeIndex = null);
          return;
        }

        // 3) Not embedded; let the root navigator handle it.
        Navigator.maybePop(context);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Image(image: AssetImage('assets/archaeosight-logo4x.png')),
          actions: [
            _OnlineStatusPill(isOnline: _isOnline),
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Profile',
              icon: Session().avatarUrl != null
                ? CircleAvatar(
                  backgroundImage: NetworkImage(Session().avatarUrl.toString()),
                  radius: 16,
                  backgroundColor: Colors.transparent,
                ) : const Icon(Icons.account_circle_outlined),
              onPressed: () => Navigator.pushNamed(context, '/profile'),
            ),
            const SizedBox(width: 8),
          ],
        ),
        drawer: NavDrawer(
          nav: _nav,
          onSelectIndex: (i) => _openInline(i),
          isAtHome: !showingEmbeddedPage,
          onGoHome: () => setState(() => _activeIndex = null),
        ),
        body: SafeArea(
          child: showingEmbeddedPage
              ? Navigator(
                  key: _embeddedNavKey,
                  // Provide an initial route if the stack is empty.
                  // This ensures first entry shows the right child.
                  onGenerateInitialRoutes: (_, __) {
                    final idx = _activeIndex!;
                    final builder = _nav[idx].builder;
                    return [MaterialPageRoute(builder: (ctx) => builder(ctx))];
                  },
                  onGenerateRoute: (settings) {
                    // Fallback; typically unused because we drive pushes explicitly.
                    final idx = _activeIndex!;
                    final builder = _nav[idx].builder;
                    return MaterialPageRoute(builder: (ctx) => builder(ctx));
                  },
                )
              : _LandingMenu(
                  isOnline: _isOnline,
                  nav: _nav,
                  searchController: _searchController,
                  onOpenInline: _openInline,
                ),
        ),
        floatingActionButton: showingEmbeddedPage
            ? FloatingActionButton.extended(
                onPressed: () async {
                  final nav = _embeddedNavKey.currentState;
                  if (nav != null && await nav.maybePop()) {
                    return; // popped inner page
                  }
                  setState(() => _activeIndex = null); // exit embedded
                },
                icon: const Icon(Icons.arrow_back),
                label: const Text('Back'),
              )
            : null,
        
        bottomNavigationBar: !showingEmbeddedPage
          ? Padding(
              padding: const EdgeInsets.all(16.0),
              child: ElevatedButton.icon(
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('Log out?'),
                      content: const Text('Are you sure you want to end your session?'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                        ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Log Out')),
                      ],
                    ),
                  );

                  if (confirm != true) return;

                  try {
                    await logto.signOut('archaeosight://home');

                    await SessionStorage.clearSession();

                    if (context.mounted) {
                      Navigator.pushReplacementNamed(context, '/');
                    }
                  } catch (e) {
                    debugPrint('Logout failed: $e');
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Failed to log out. Please try again.')),
                      );
                    }
                  }
                },


                icon: const Icon(Icons.logout),
                label: const Text('Log Out'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(50),
                ),
              ),
            )
          : null,

      ),
    );
  }
}

class _LandingMenu extends StatelessWidget {
  const _LandingMenu({
    required this.isOnline,
    required this.nav,
    required this.searchController,
    required this.onOpenInline,
  });

  final bool isOnline;
  final List<NavItem> nav;
  final TextEditingController searchController;
  final ValueChanged<int> onOpenInline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!isOnline)
                Material(
                  color: theme.colorScheme.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        Icon(Icons.wifi_off, color: theme.colorScheme.onErrorContainer),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Offline mode: cached data only. Data synchronization will resume when online.',
                            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onErrorContainer),
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            final landingState = context.findAncestorStateOfType<_LandingPageState>();
                            if (landingState != null) {
                              landingState._openInline(2); 
                            }
                          },
                          child: const Text('View queue'),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              // Padding(
              //   padding: const EdgeInsets.symmetric(horizontal: 16),
              //   child: _SearchBar(
              //     controller: searchController,
              //     onSubmitted: (q) => Navigator.pushNamed(context, '/search', arguments: q),
              //   ),
              // ),
              // const SizedBox(height: 12),
              // Padding(
              //   padding: const EdgeInsets.symmetric(horizontal: 16),
              //   child: _QuickActions(
              //     onNewProject: () => Navigator.pushNamed(context, '/projects/new'),
              //     onNewPXRF: () => Navigator.pushNamed(context, '/pxrf/new'),
              //     onImport: () => Navigator.pushNamed(context, '/import'),
              //   ),
              // ),
              // const SizedBox(height: 8),
            ],
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          sliver: SliverLayoutBuilder(
            builder: (context, constraints) {
              int count = 2;
              if (constraints.crossAxisExtent >= 1200) {
                count = 4;
              } else if (constraints.crossAxisExtent >= 800) {
                count = 3;
              }
              return SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: count,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: 1.2,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) => NavCard(item: nav[i], onOpenInline: () => onOpenInline(i)),
                  childCount: nav.length,
                ),
              );
            },
          ),
        )
      ],
    );
  }
}

// class _QuickActions extends StatelessWidget {
//   const _QuickActions({required this.onNewProject, required this.onNewPXRF, required this.onImport});
//   final VoidCallback onNewProject;
//   final VoidCallback onNewPXRF;
//   final VoidCallback onImport;
//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context);
//     return Wrap(
//       spacing: 8,
//       runSpacing: 8,
//       children: [
//         _QuickBtn(icon: Icons.create_new_folder_outlined, label: 'New Project', onTap: onNewProject),
//         _QuickBtn(icon: Icons.science_outlined, label: 'New pXRF Entry', onTap: onNewPXRF),
//         _QuickBtn(icon: Icons.file_upload_outlined, label: 'Import CSV', onTap: onImport),
//         Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('Quick actions', style: theme.textTheme.labelMedium?.copyWith(color: theme.hintColor)))
//       ],
//     );
//   }
// }

// class _QuickBtn extends StatelessWidget {
//   const _QuickBtn({required this.icon, required this.label, required this.onTap});
//   final IconData icon;
//   final String label;
//   final VoidCallback onTap;
//   @override
//   Widget build(BuildContext context) => FilledButton.icon(onPressed: onTap, icon: Icon(icon), label: Text(label));
// }

// class _SearchBar extends StatelessWidget {
//   const _SearchBar({required this.controller, required this.onSubmitted});
//   final TextEditingController controller;
//   final ValueChanged<String> onSubmitted;
//   @override
//   Widget build(BuildContext context) => TextField(
//         controller: controller,
//         textInputAction: TextInputAction.search,
//         onSubmitted: onSubmitted,
//         decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search projects, sites, samples…', border: OutlineInputBorder(), isDense: true),
//       );
// }

class _OnlineStatusPill extends StatelessWidget {
  const _OnlineStatusPill({required this.isOnline});
  final bool isOnline;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isOnline ? theme.colorScheme.tertiaryContainer : theme.colorScheme.errorContainer;
    final onColor = isOnline ? theme.colorScheme.onTertiaryContainer : theme.colorScheme.onErrorContainer;
    final label = isOnline ? 'Online' : 'Offline';
    final icon = isOnline ? Icons.cloud_done_outlined : Icons.cloud_off_outlined;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(100)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 16, color: onColor),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(color: onColor, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class _EmbeddedPlaceholder extends StatelessWidget {
  const _EmbeddedPlaceholder({required this.title});
  final String title;
  @override
  Widget build(BuildContext context) => Center(child: Text('$title (embedded view placeholder)'));
}
