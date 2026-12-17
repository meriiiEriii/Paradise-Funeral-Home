import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'auth/app_user.dart';
import 'auth/auth_session.dart';
import 'auth/firebase_auth_session.dart';
import 'data/app_preferences.dart';
import 'data/customer_store.dart';
import 'data/firestore_customer_repository.dart';
import 'firebase_options.dart';
import 'theme/app_theme.dart';
import 'utils/back_handlers.dart';
import 'widgets/app_drawer.dart';
import 'widgets/app_logo.dart';
import 'widgets/app_sidebar.dart';
import 'screens/add_customer_screen.dart';
import 'screens/approvals_screen.dart';
import 'screens/auth_screens.dart';
import 'screens/completed_archive_screen.dart';
import 'screens/customer_profile_screen.dart';
import 'screens/customer_view_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/delayed_accounts_screen.dart';
import 'screens/drafts_screen.dart';
import 'screens/admin_login_dialog.dart';
import 'screens/notifications_screen.dart';
import 'screens/paid_accounts_screen.dart';
import 'screens/payment_screen.dart';
import 'screens/payments_screen.dart';
import 'screens/payment_request_detail_screen.dart';
import 'screens/search_customer_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/staff_requests_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  final preferences = await AppPreferences.load();
  final store = CustomerStore(repository: FirestoreCustomerRepository());
  await store.initialize();

  final session = FirebaseAuthSession();
  await session.initialize();

  runApp(
    CIPMSApp(
      store: store,
      session: session,
      preferences: preferences,
      initialThemeMode: preferences.loadThemeMode(),
      onThemeChanged: preferences.saveThemeMode,
    ),
  );
}

class CIPMSApp extends StatefulWidget {
  final CustomerStore store;
  final AuthSession session;
  final AppPreferences? preferences;
  final ThemeMode initialThemeMode;
  final ValueChanged<ThemeMode>? onThemeChanged;
  final double initialTextScale;
  final ValueChanged<double>? onTextScaleChanged;
  final String initialLocation;

  const CIPMSApp({
    super.key,
    required this.store,
    required this.session,
    this.preferences,
    this.initialThemeMode = ThemeMode.light,
    this.onThemeChanged,
    this.initialTextScale = 1.15,
    this.onTextScaleChanged,
    this.initialLocation = '/dashboard',
  });

  @override
  State<CIPMSApp> createState() => _CIPMSAppState();
}

class _CIPMSAppState extends State<CIPMSApp> {
  late ThemeMode _themeMode;
  late double _textScale;
  late final GoRouter _router;

  bool get _isDark => _themeMode == ThemeMode.dark;

  @override
  void initState() {
    super.initState();
    _themeMode = widget.initialThemeMode;
    _textScale = widget.initialTextScale;
    _router = _buildRouter();
    _lastAccountUid = widget.session.accountUser?.uid;
    widget.session.addListener(_onSessionChanged);
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSessionChanged);
    super.dispose();
  }

  String? _lastAccountUid;

  void _onSessionChanged() {
    // Re-apply the persisted theme on session events (sign-in, sign-out, or
    // a restored session) so dark mode never resets during the transition.
    final storedTheme = widget.preferences?.loadThemeMode();
    if (storedTheme != null && storedTheme != _themeMode) {
      setState(() => _themeMode = storedTheme);
    }
    widget.store.setActorUser(widget.session.accountUser);
    widget.store.setNotificationRole(widget.session.user?.role);
    final uid = widget.session.accountUser?.uid;
    if (uid != _lastAccountUid) {
      _lastAccountUid = uid;
      if (uid != null) {
        widget.store.reload();
      }
    }
  }

  void _toggleTheme() {
    setState(() {
      _themeMode = _isDark ? ThemeMode.light : ThemeMode.dark;
    });
    widget.onThemeChanged?.call(_themeMode);
  }

  void _setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    setState(() => _themeMode = mode);
    widget.onThemeChanged?.call(mode);
  }

  GoRouter _buildRouter() {
    final store = widget.store;
    final session = widget.session;

    return GoRouter(
      initialLocation: widget.initialLocation,
      refreshListenable: session,
      redirect: (context, state) {
        final location = state.matchedLocation;
        final atAuth = location == '/login' || location == '/register';

        // The public customer receipt portal must be reachable without
        // signing in, straight from a QR scan.
        if (location.startsWith('/view')) return null;

        if (session.isInitializing) {
          return location == '/splash' ? null : '/splash';
        }

        final user = session.user;
        if (user == null) {
          return atAuth ? null : '/login';
        }

        if (atAuth || location == '/splash') {
          return '/dashboard';
        }

        final adminOnly =
            location == '/approvals' || location == '/staff-requests';
        if (adminOnly && !user.isAdmin) {
          return '/dashboard';
        }

        return null;
      },
      routes: [
        GoRoute(
          path: '/splash',
          builder: (context, state) => const SplashScreen(),
        ),
        GoRoute(
          path: '/login',
          builder: (context, state) => LoginScreen(session: session),
        ),
        GoRoute(
          path: '/register',
          builder: (context, state) => RegisterScreen(session: session),
        ),
        ShellRoute(
          builder: (context, state, child) {
            final user = session.user;
            if (user == null) return const SizedBox.shrink();
            return HomeScreen(
              store: store,
              session: session,
              user: user,
              currentRoute: _routeName(state.uri.path),
              onToggleTheme: _toggleTheme,
              onSignOut: session.signOut,
              child: child,
            );
          },
          routes: [
            GoRoute(
              path: '/dashboard',
              pageBuilder: (context, state) => _shellPage(
                state,
                DashboardScreen(
                  store: store,
                  preferences: widget.preferences,
                  isAdmin: session.user?.isAdmin ?? false,
                ),
              ),
            ),
            GoRoute(
              path: '/search',
              pageBuilder: (context, state) =>
                  _shellPage(state, SearchCustomerScreen(store: store)),
            ),
            GoRoute(
              path: '/add',
              pageBuilder: (context, state) => _shellPage(
                state,
                AddCustomerScreen(
                  store: store,
                  isAdmin: session.user?.isAdmin ?? false,
                  preferences: widget.preferences,
                  draftId: state.uri.queryParameters['draft'] ?? '',
                  onBack: () => context.go('/dashboard'),
                ),
              ),
            ),
            GoRoute(
              path: '/drafts',
              pageBuilder: (context, state) => _shellPage(
                state,
                DraftsScreen(preferences: widget.preferences),
              ),
            ),
            GoRoute(
              path: '/payment',
              pageBuilder: (context, state) => _shellPage(
                state,
                PaymentScreen(
                  store: store,
                  embedded: true,
                  isAdmin: session.user?.isAdmin ?? false,
                ),
              ),
            ),
            GoRoute(
              path: '/delayed',
              pageBuilder: (context, state) => _shellPage(
                state,
                DelayedAccountsScreen(
                  store: store,
                  canEdit: session.user?.isAdmin ?? false,
                ),
              ),
            ),
            GoRoute(
              path: '/approvals',
              pageBuilder: (context, state) =>
                  _shellPage(state, ApprovalsScreen(store: store)),
            ),
            GoRoute(
              path: '/staff-requests',
              pageBuilder: (context, state) =>
                  _shellPage(state, StaffRequestsScreen(store: store)),
            ),
            GoRoute(
              path: '/completed',
              pageBuilder: (context, state) =>
                  _shellPage(state, CompletedArchiveScreen(store: store)),
            ),
            GoRoute(
              path: '/settings',
              pageBuilder: (context, state) {
                final user = session.user;
                if (user == null) {
                  return _shellPage(state, const SizedBox.shrink());
                }
                return _shellPage(
                  state,
                  SettingsScreen(
                    user: user,
                    store: store,
                    preferences: widget.preferences,
                    themeMode: _themeMode,
                    onSetThemeMode: _setThemeMode,
                    textScale: _textScale,
                    onTextScaleChanged: _setTextScale,
                    onSignOut: () => session.signOut(),
                  ),
                );
              },
            ),
            GoRoute(
              path: '/payments',
              pageBuilder: (context, state) =>
                  _shellPage(state, PaymentsScreen(store: store)),
            ),
            GoRoute(
              path: '/payments/:requestId',
              pageBuilder: (context, state) {
                final user = session.user;
                if (user == null) {
                  return _shellPage(state, const SizedBox.shrink());
                }
                return _shellPage(
                  state,
                  PaymentRequestDetailScreen(
                    store: store,
                    user: user,
                    requestId: state.pathParameters['requestId'] ?? '',
                  ),
                );
              },
            ),
            GoRoute(
              path: '/paid',
              pageBuilder: (context, state) {
                final user = session.user;
                if (user == null) {
                  return _shellPage(state, const SizedBox.shrink());
                }
                return _shellPage(
                  state,
                  PaidAccountsScreen(store: store, user: user),
                );
              },
            ),
          ],
        ),
        GoRoute(
          path: '/customer/:id',
          builder: (context, state) => CustomerProfileScreen(
            store: store,
            customerId: state.pathParameters['id'] ?? '',
            canRecordPayment: session.user != null,
            canRequestDiscount: session.user != null && !session.user!.isAdmin,
            canShareQr: session.user != null,
            isAdmin: session.user?.isAdmin ?? false,
            // The real account decides, so the archive actions stay put
            // while an administrator previews the staff view.
            canManageArchive: session.accountUser?.isAdmin ?? false,
          ),
        ),
        GoRoute(
          path: '/paid/:id',
          builder: (context, state) {
            final user = session.user;
            if (user == null) return const SizedBox.shrink();
            return PaidAccountDetailScreen(
              store: store,
              user: user,
              customerId: state.pathParameters['id'] ?? '',
            );
          },
        ),
        GoRoute(
          path: '/delayed/:id',
          builder: (context, state) {
            final user = session.user;
            if (user == null) return const SizedBox.shrink();
            return DelayedAccountDetailScreen(
              store: store,
              customerId: state.pathParameters['id'] ?? '',
              canEdit: user.isAdmin,
            );
          },
        ),
        GoRoute(
          path: '/view/:id',
          builder: (context, state) => CustomerViewScreen(
            customerId: state.pathParameters['id'] ?? '',
            viewKey: state.uri.queryParameters['k'] ?? '',
          ),
        ),
        GoRoute(
          path: '/notifications',
          builder: (context, state) {
            final user = session.accountUser ?? session.user;
            if (user == null) return const SizedBox.shrink();
            return NotificationsScreen(store: store, user: user);
          },
        ),
        GoRoute(
          path: '/customer/:id/payment',
          builder: (context, state) {
            final id = state.pathParameters['id'] ?? '';
            return PaymentScreen(
              store: store,
              customer: store.getCustomerById(id),
              isAdmin: session.user?.isAdmin ?? false,
            );
          },
        ),
        GoRoute(path: '/', redirect: (context, state) => '/dashboard'),
      ],
    );
  }

  String _routeName(String path) {
    if (path == '/' || path.isEmpty) return 'dashboard';
    return path.replaceFirst('/', '');
  }

  Page<void> _shellPage(GoRouterState state, Widget child) {
    return CustomTransitionPage<void>(
      key: state.pageKey,
      child: child,
      transitionDuration: const Duration(milliseconds: 220),
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.015),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
  }

  void _setTextScale(double scale) {
    if (_textScale == scale) return;
    setState(() => _textScale = scale);
    widget.onTextScaleChanged?.call(scale);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Paradise Funeral Home: Management System',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: _themeMode,
      builder: (context, child) {
        // Every text in the app - labels, buttons, capsules, rows - scales
        // with the client's chosen text size.
        return MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(_textScale)),
          child: child!,
        );
      },
      routerConfig: _router,
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [palette.heroStart, palette.heroEnd],
          ),
        ),
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppLogo(size: 80),
              SizedBox(height: 18),
              Text(
                'Paradise Funeral Home',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Lora',
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Management System',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  letterSpacing: 0.8,
                ),
              ),
              SizedBox(height: 20),
              SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final CustomerStore store;
  final AuthSession session;
  final AppUser user;
  final String currentRoute;
  final VoidCallback onToggleTheme;
  final Future<void> Function() onSignOut;
  final Widget child;

  const HomeScreen({
    super.key,
    required this.store,
    required this.session,
    required this.user,
    required this.currentRoute,
    required this.onToggleTheme,
    required this.onSignOut,
    required this.child,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _sidebarOpen = false;
  Timer? _overdueTimer;

  AppUser get _user => widget.session.user ?? widget.user;

  /// The real signed-in account. Notifications follow it, so an
  /// administrator previewing the staff view still sees the notices they
  /// received as an administrator.
  AppUser get _accountUser => widget.session.accountUser ?? widget.user;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStoreChanged);
    widget.session.addListener(_onSessionChanged);
    // Overdue accounts are announced to the admin and the staff once a day.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.store.checkOverdueNotifications();
      _overdueTimer = Timer.periodic(const Duration(minutes: 30), (_) {
        widget.store.checkOverdueNotifications();
      });
    });
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  void _onSessionChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _overdueTimer?.cancel();
    widget.store.removeListener(_onStoreChanged);
    widget.session.removeListener(_onSessionChanged);
    super.dispose();
  }

  Future<void> _handleAppBarBack() async {
    final handler = routeBackHandlers[widget.currentRoute];
    if (handler != null && await handler()) return;
    if (!mounted) return;
    context.go('/dashboard');
  }

  void _navigate(String route) {
    if (route == 'logout') {
      _scaffoldKey.currentState?.closeDrawer();
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          icon: Icon(
            Icons.logout_rounded,
            color: Theme.of(ctx).colorScheme.error,
            size: 28,
          ),
          title: const Text('Logout'),
          content: const Text(
            'Are you sure you want to logout of the management console?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                widget.onSignOut();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(ctx).colorScheme.error,
                foregroundColor: Theme.of(ctx).colorScheme.onError,
              ),
              child: const Text('Logout'),
            ),
          ],
        ),
      );
      return;
    }

    _scaffoldKey.currentState?.closeDrawer();
    context.go(_pathFor(route));
  }

  Future<void> _selectRole(AppRole role) async {
    if (role == _user.role) {
      _scaffoldKey.currentState?.closeDrawer();
      return;
    }

    if (role == AppRole.staff) {
      _scaffoldKey.currentState?.closeDrawer();
      widget.session.viewAsStaff();
      widget.store.setNotificationRole(AppRole.staff);
      // Role switching always hides the sidebar.
      if (mounted) setState(() => _sidebarOpen = false);
      context.go('/dashboard');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.fixed,
            content: Text('Switched to the staff view.'),
          ),
        );
      }
      return;
    }

    _scaffoldKey.currentState?.closeDrawer();
    final unlocked = await showAdminLoginDialog(context, widget.session);
    if (!mounted || !unlocked) return;
    widget.store.setNotificationRole(widget.session.user?.role);
    if (mounted) setState(() => _sidebarOpen = false);
    context.go('/dashboard');
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        behavior: SnackBarBehavior.fixed,
        content: Text('Administrator access granted.'),
      ),
    );
  }

  String _pathFor(String route) {
    switch (route) {
      case 'search':
        return '/search';
      case 'drafts':
        return '/drafts';
      case 'delayed':
        return '/delayed';
      case 'paid':
        return '/paid';
      case 'completed':
        return '/completed';
      case 'approvals':
        return '/approvals';
      case 'payments':
        return '/payments';
      case 'staff-requests':
        return '/staff-requests';
      case 'settings':
        return '/settings';
      default:
        return '/dashboard';
    }
  }

  String get _title {
    switch (widget.currentRoute) {
      case 'dashboard':
        return 'Dashboard';
      case 'search':
        return 'Masterlist';
      case 'add':
        return 'Add New Customer';
      case 'payment':
        return 'Payment';
      case 'delayed':
        return 'Delayed Accounts';
      case 'drafts':
        return 'Drafts';
      case 'paid':
        return _user.isAdmin
            ? 'Fully Paid (Pending approvals)'
            : 'Paid (Pending admin approvals)';
      case 'completed':
        return 'Completed / Archive';
      case 'approvals':
        return 'Discount Approvals';
      case 'payments':
        return 'Partial Payments';
      case 'staff-requests':
        return 'Staff';
      case 'settings':
        return 'Settings';
      default:
        return 'Paradise Funeral Home: Management System';
    }
  }

  bool get _showFab => widget.currentRoute == 'dashboard';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isDashboard = widget.currentRoute == 'dashboard';

    // Web-first layout: wide screens get a permanent sidebar; narrow screens
    // keep the slide-in drawer, and phone-sized screens also get a bottom
    // navigation bar.
    final isWide = MediaQuery.of(context).size.width >= 1100;
    final isPhone = MediaQuery.of(context).size.width < 700;

    final bodyContent = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            theme.colorScheme.primary.withValues(alpha: 0.04),
            Colors.transparent,
          ],
          stops: const [0, 0.3],
        ),
      ),
      child: widget.child,
    );

    final appBar = AppBar(
      leadingWidth: isWide ? (isDashboard ? 72 : 114) : null,
      leading: isWide
          ? Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.currentRoute != 'add')
                    IconButton(
                      tooltip: 'Open menu',
                      icon: const Icon(Icons.menu_rounded),
                      onPressed: () =>
                          setState(() => _sidebarOpen = !_sidebarOpen),
                    ),
                  if (!isDashboard)
                    IconButton(
                      tooltip: 'Back',
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: _handleAppBarBack,
                    ),
                ],
              ),
            )
          : IconButton(
              tooltip: isDashboard ? 'Open menu' : 'Back',
              icon: Icon(
                isDashboard ? Icons.menu_rounded : Icons.arrow_back_rounded,
              ),
              onPressed: isDashboard
                  ? () => _scaffoldKey.currentState?.openDrawer()
                  : _handleAppBarBack,
            ),
      title: Row(
        children: [
          const AppLogo(size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Paradise Funeral Home',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    letterSpacing: 0.6,
                  ),
                ),
                Text(
                  _title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: palette.muted,
                    fontWeight: FontWeight.w500,
                    fontSize: 10.5,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        if (widget.currentRoute == 'dashboard')
          IconButton(
            tooltip: 'Search',
            icon: const Icon(Icons.search_rounded),
            onPressed: () => context.go('/search'),
          ),
        IconButton(
          tooltip: 'Notifications',
          onPressed: () {
            // Opening notifications always hides the sidebar.
            setState(() => _sidebarOpen = false);
            context.push('/notifications');
          },
          icon: Badge(
            isLabelVisible:
                widget.store.unreadNotificationCount(_accountUser) > 0,
            label: Text(
              '${widget.store.unreadNotificationCount(_accountUser)}',
            ),
            child: const Icon(Icons.notifications_none_rounded),
          ),
        ),
        IconButton(
          tooltip: isDark ? 'Switch to light mode' : 'Switch to dark mode',
          icon: Icon(
            isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
          ),
          onPressed: widget.onToggleTheme,
        ),
        const SizedBox(width: 6),
      ],
    );

    if (isWide) {
      // The New Customer page never shows the sidebar.
      final sidebarVisible = _sidebarOpen && widget.currentRoute != 'add';
      // The app bar spans the full window so the burger stays in a fixed
      // top-left position whether the sidebar is open or closed.
      return Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PreferredSize(preferredSize: appBar.preferredSize, child: appBar),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (sidebarVisible) ...[
                    AppSidebar(
                      user: _user,
                      currentRoute: widget.currentRoute,
                      onNavigate: _navigate,
                      onSelectRole: _selectRole,
                      isDark: isDark,
                      onToggleTheme: widget.onToggleTheme,
                    ),
                    VerticalDivider(
                      width: 1,
                      thickness: 1,
                      color: palette.border,
                    ),
                  ],
                  Expanded(child: bodyContent),
                ],
              ),
            ),
          ],
        ),
        floatingActionButton: _showFab
            ? FloatingActionButton.extended(
                onPressed: () => context.go('/add'),
                tooltip: 'Add Customer',
                icon: const Icon(Icons.add_rounded, size: 22),
                label: const Text('New Customer'),
              )
            : null,
      );
    }

    return Scaffold(
      key: _scaffoldKey,
      appBar: appBar,
      drawer: AppDrawer(
        user: _user,
        currentRoute: widget.currentRoute,
        onNavigate: _navigate,
        onSelectRole: _selectRole,
        isDark: isDark,
        onToggleTheme: widget.onToggleTheme,
      ),
      body: bodyContent,
      bottomNavigationBar: isPhone ? _buildPhoneNav() : null,
      floatingActionButton: _showFab
          ? FloatingActionButton.extended(
              onPressed: () => context.go('/add'),
              tooltip: 'Add Customer',
              icon: const Icon(Icons.add_rounded, size: 22),
              label: const Text('New Customer'),
            )
          : null,
    );
  }

  /// Phone-sized screens get a thumb-friendly bottom bar. The drawer stays
  /// available through the Menu tab, so nothing is lost on small screens.
  Widget _buildPhoneNav() {
    var currentIndex = 2;
    if (widget.currentRoute == 'dashboard') {
      currentIndex = 0;
    } else if (widget.currentRoute == 'search') {
      currentIndex = 1;
    }
    return BottomNavigationBar(
      type: BottomNavigationBarType.fixed,
      currentIndex: currentIndex,
      onTap: (index) {
        switch (index) {
          case 0:
            context.go('/dashboard');
            break;
          case 1:
            context.go('/search');
            break;
          default:
            setState(() => _sidebarOpen = false);
            _scaffoldKey.currentState?.openDrawer();
        }
      },
      items: const [
        BottomNavigationBarItem(
          icon: Icon(Icons.dashboard_outlined),
          label: 'Dashboard',
        ),
        BottomNavigationBarItem(
          icon: Icon(Icons.people_outline_rounded),
          label: 'Customers',
        ),
        BottomNavigationBarItem(icon: Icon(Icons.menu_rounded), label: 'Menu'),
      ],
    );
  }
}
