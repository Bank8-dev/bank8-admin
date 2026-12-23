// SPDX-FileCopyrightText: Copyright Logically Magic Inc. <hello@logicallymagic.com>
// SPDX-FileCopyrightText: Copyright Hamid Jahanzad <Hamid@Jahanzad.com>
// SPDX-FileCopyrightText: Copyright Contributors to the Bank8:Admin
// SPDX-License-Identifier: Apache-2.0

// Bank8:Admin shell - main scaffold with sidebar navigation
//
// Hash-based routing: #/ledger/products, #/payments/rules, #/open-banking/provider, etc.
// Sidebar shows: Overview, Ledger (expandable), Payments (expandable), Open Banking (expandable).

import 'package:flutter/material.dart';
import 'dart:js_interop';
import 'package:web/web.dart' as web;
import '../theme.dart';
import '../app_context.dart';
import '../auth_provider.dart';
import '../services.dart';
import '../sdui/sdui_page.dart';
import 'overview_page.dart';
import 'settings_page.dart';
import 'open_banking/open_banking_pages.dart';

class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  String _route = '/';
  bool _railCollapsed = false;

  /// Persisted rail state (localStorage) - the sidebar starts collapsed when
  /// the operator left it that way.
  static const _railKey = 'bank8-admin.rail.collapsed';

  @override
  void initState() {
    super.initState();
    // Read initial route from hash (for deep linking).
    final hash = web.window.location.hash;
    final route = hash.replaceFirst('#', '');
    _route = route.isEmpty ? '/' : route;
    try {
      _railCollapsed = web.window.localStorage.getItem(_railKey) == 'true';
    } catch (_) {}

    // Listen for hash changes (e.g. when tests or external code
    // set window.location.hash). Without this, hash navigation
    // only works on initial load.
    web.window.addEventListener('hashchange', (web.Event e) {
      final newHash = web.window.location.hash;
      final newRoute = newHash.replaceFirst('#', '');
      if (newRoute.isNotEmpty && newRoute != _route) {
        setState(() {
          _route = newRoute;
        });
      }
    }.toJS);
  }

  @override
  void dispose() {
    super.dispose();
  }

  void _navigate(String route) {
    final target = route.isEmpty ? '/' : route;
    debugPrint('[AdminShell] _navigate: $target (was $_route)');
    // Update the URL hash without triggering Flutter's Navigator.
    web.window.history.replaceState(null, '', '#$target');
    // Update state immediately.
    setState(() {
      _route = target;
    });
  }

  void _toggleRail() {
    setState(() => _railCollapsed = !_railCollapsed);
    try {
      web.window.localStorage.setItem(_railKey, _railCollapsed.toString());
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    debugPrint('[AdminShell] build: route=$_route');
    final ctx = AdminContextProvider.of(context);
    final auth = ctx?.auth;
    final isSignedIn = auth?.state.isSignedIn ?? false;

    // The surface's name is deploy-time DATA (the installed instance's
    // name), never a compiled constant: one console build serves every
    // tenant, and the brand reaches it through the runtime context. The
    // generic product name is only the pre-bootstrap fallback.
    final rc = ctx?.runtimeContext;
    final displayName = rc?.displayName ?? 'Bank8:Admin';
    // The sidebar brand: the tenant's logo beside the APP's own name. The
    // tenant is represented by the logo alone, never by its name.
    final appName =
        (rc?.appName.isNotEmpty ?? false) ? rc!.appName : 'Bank8:Admin';
    final logoUrl = rc?.brandLogoUrl ?? '';

    if (!isSignedIn) {
      return _SignInPage(
          auth: auth, displayName: displayName, logoUrl: logoUrl);
    }

    return Scaffold(
      body: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: _railCollapsed ? 72 : 260,
            child: _Sidebar(
              route: _route,
              onNavigate: _navigate,
              appName: appName,
              logoUrl: logoUrl,
              auth: auth,
              collapsed: _railCollapsed,
              onToggleRail: _toggleRail,
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: _PageContent(route: _route, onNavigate: _navigate)),
        ],
      ),
    );
  }
}

class _SignInPage extends StatelessWidget {
  final dynamic auth;
  final String displayName;
  final String logoUrl;
  const _SignInPage(
      {this.auth, this.displayName = 'Bank8:Admin', this.logoUrl = ''});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (logoUrl.isNotEmpty)
              networkLogo(
                logoUrl,
                size: 96,
                fallbackWidget: Icon(Icons.admin_panel_settings,
                    size: 96, color: Theme.of(context).colorScheme.primary),
              )
            else
              Icon(Icons.admin_panel_settings,
                  size: 64, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 24),
            Text(displayName, style: Sentin8Text.headlineLarge),
            const SizedBox(height: 8),
            const Text('Staff access only', style: Sentin8Text.bodyMedium),
            const SizedBox(height: 32),
            FilledButton.icon(
              onPressed: () => auth?.signInWithAuth(),
              icon: const Icon(Icons.login),
              label: const Text('Staff Sign In'),
            ),
            const SizedBox(height: 16),
            const Text('Staff access only - single sign-on', style: Sentin8Text.labelSmall),
          ],
        ),
      ),
    );
  }
}

class _NavItem {
  final String label;
  final IconData icon;
  final String route;
  final List<_NavItem>? children;
  const _NavItem(this.label, this.icon, this.route, {this.children});
}

class _Sidebar extends StatelessWidget {
  final String route;
  final void Function(String) onNavigate;
  final String appName;
  final String logoUrl;
  final BffAuthProvider? auth;
  final bool collapsed;
  final VoidCallback onToggleRail;

  const _Sidebar({
    required this.route,
    required this.onNavigate,
    this.appName = 'Bank8:Admin',
    this.logoUrl = '',
    this.auth,
    this.collapsed = false,
    required this.onToggleRail,
  });

  /// The compiled fallback: the service groups with hand-written page
  /// trees, used when the platform's enrolled-services listing is
  /// unreachable (offline dev, a signed-out session). The listing, when
  /// it lands, is the truth: a composed vertical's pages render from its
  /// registration with zero app code.
  static List<_NavItem> _fallbackNavItems() => [
    _NavItem('Overview', Icons.dashboard, '/'),
    _NavItem('Ledger', Icons.account_balance, '/ledger', children: [
      _NavItem('Accounts', Icons.account_balance_wallet, '/ledger/accounts'),
      _NavItem('Products', Icons.inventory_2, '/ledger/products'),
      _NavItem('Postings', Icons.receipt_long, '/ledger/postings'),
      _NavItem('Schedules', Icons.schedule, '/ledger/schedules'),
      _NavItem('DLQ', Icons.error_outline, '/ledger/dlq'),
      _NavItem('Reconcile', Icons.balance, '/ledger/reconcile'),
      _NavItem('Balances', Icons.bar_chart, '/ledger/balances'),
      _NavItem('Customers', Icons.people, '/ledger/customers'),
      _NavItem('Audit', Icons.fact_check, '/ledger/audit'),
      _NavItem('Settings', Icons.settings, '/ledger/settings'),
    ]),
    _NavItem('Payments', Icons.payments, '/payments', children: [
      _NavItem('Instructions', Icons.assignment, '/payments/instructions'),
      _NavItem('Rules', Icons.rule, '/payments/rules'),
      _NavItem('Cards', Icons.credit_card, '/payments/cards'),
      _NavItem('Card book', Icons.menu_book, '/payments/card-book'),
      _NavItem('Files', Icons.folder, '/payments/files'),
      _NavItem('Integrations', Icons.integration_instructions, '/payments/integrations'),
      _NavItem('Decisions', Icons.gavel, '/payments/decisions'),
      _NavItem('Mandates', Icons.assignment_turned_in, '/payments/mandates'),
      _NavItem('Templates', Icons.copy, '/payments/templates'),
      _NavItem('Calendars', Icons.calendar_month, '/payments/calendars'),
      _NavItem('Dashboards', Icons.dashboard_customize, '/payments/dashboards'),
      _NavItem('Settings', Icons.settings, '/payments/settings'),
    ]),
    _NavItem('Open Banking', Icons.sync_alt, '/open-banking', children: [
      _NavItem('Provider', Icons.cloud, '/open-banking/provider'),
      _NavItem('Recipients', Icons.group, '/open-banking/recipients'),
      _NavItem('Consents', Icons.lock, '/open-banking/consents'),
      _NavItem('CSDF', Icons.data_object, '/open-banking/csdf'),
      _NavItem('Settings', Icons.settings, '/open-banking/settings'),
    ]),
    _NavItem('Reporting', Icons.description, '/reporting', children: [
      _NavItem('Calendar', Icons.calendar_month, '/reporting/calendar'),
      _NavItem('Runs', Icons.fact_check, '/reporting/runs'),
    ]),
    _NavItem('Risk', Icons.warning_amber, '/risk', children: [
      _NavItem('Limits', Icons.speed, '/risk/limits'),
      _NavItem('Stress', Icons.science, '/risk/stress'),
    ]),
    _NavItem('Compliance', Icons.shield, '/compliance', children: [
      _NavItem('Alerts', Icons.notifications_active, '/compliance/alerts'),
      _NavItem('Cases', Icons.folder_shared, '/compliance/cases'),
    ]),
    _NavItem('Accounting', Icons.menu_book, '/accounting', children: [
      _NavItem('Chart of Accounts', Icons.account_tree, '/accounting/coa'),
      _NavItem('Mapping', Icons.shuffle, '/accounting/mapping'),
      _NavItem('Journal', Icons.book, '/accounting/journal'),
      _NavItem('Trial Balance', Icons.balance, '/accounting/trial-balance'),
      _NavItem('Statements', Icons.description, '/accounting/statements'),
      _NavItem('Periods', Icons.event_available, '/accounting/periods'),
      _NavItem('FX Rates', Icons.currency_exchange, '/accounting/fx'),
      _NavItem('Revaluation', Icons.autorenew, '/accounting/revaluation'),
    ]),
    _NavItem('Lending', Icons.request_quote, '/lending', children: [
      _NavItem('Products', Icons.inventory_2, '/lending/products'),
      _NavItem('Templates', Icons.copy, '/lending/templates'),
      _NavItem('Applications', Icons.assignment, '/lending/applications'),
      _NavItem('Loans', Icons.account_balance, '/lending/loans'),
      _NavItem('Collections', Icons.warning_amber, '/lending/collections'),
      _NavItem('Collateral', Icons.lock, '/lending/collateral'),
      _NavItem('Configuration', Icons.settings, '/lending/config'),
    ]),
    _NavItem('Branch', Icons.store, '/branch', children: [
      _NavItem('Offices', Icons.business, '/branch/offices'),
      _NavItem('Staff', Icons.badge, '/branch/staff'),
      _NavItem('Tellers', Icons.point_of_sale, '/branch/tellers'),
      _NavItem('Cashier Sessions', Icons.timer, '/branch/sessions'),
      _NavItem('Vault', Icons.savings, '/branch/vault'),
      _NavItem('Denominations', Icons.payments, '/branch/denominations'),
    ]),
    // Agent plane. Approvals sits first because an approval is a BLOCKED
    // run, not a report - it is the only queue here with a customer
    // waiting on the other end.
    _NavItem('AI', Icons.smart_toy, '/ai', children: [
      _NavItem('Approvals', Icons.fact_check, '/ai/approvals'),
      _NavItem('Prompts', Icons.article, '/ai/prompts'),
      _NavItem('Providers', Icons.hub, '/ai/providers'),
      _NavItem('Traces', Icons.timeline, '/ai/traces'),
      _NavItem('Budgets', Icons.account_balance_wallet, '/ai/budgets'),
      _NavItem('Evaluations', Icons.science, '/ai/evaluations'),
      _NavItem('DLQ', Icons.error_outline, '/ai/dlq'),
    ]),
    _NavItem('Settings', Icons.settings, '/settings'),
  ];

  /// The service order used when the registry drives the sidebar: the
  /// composed verticals, then the platform extras. The registry's own
  /// entries carry their pages; ordering here keeps a stable console.
  static const _registryOrder = [
    'bank8-ledger',
    'bank8-payments',
    'openfin8-ca',
    'bank8-reporting',
    'bank8-risk',
    'bank8-compliance',
    'bank8-accounting',
    'bank8-lending',
    'bank8-branch',
    'ai',
  ];

  /// Build the nav items from the registry when loaded. Composed
  /// verticals the order does not name append after it - a new vertical
  /// appears at the end without an app change.
  static List<_NavItem> _registryNavItems(ServiceRegistry registry) {
    final items = <_NavItem>[
      _NavItem('Overview', Icons.dashboard, '/'),
    ];
    final seen = <String>{};
    Iterable<RegisteredService> ordered = registry.services
        .where((s) => _registryOrder.contains(s.subdomain))
        .toList()
      ..sort((a, b) => _registryOrder
          .indexOf(a.subdomain)
          .compareTo(_registryOrder.indexOf(b.subdomain)));
    for (final svc in ordered) {
      seen.add(svc.subdomain);
      items.add(_NavItem(
        svc.label,
        Icons.extension,
        '/${svc.subdomain}',
        children: svc.pages
            .map((p) => _NavItem(
                  p.label,
                  Icons.chevron_right,
                  '/${svc.subdomain}/${p.route}',
                ))
            .toList(),
      ));
    }
    // A composed vertical outside the known order still renders.
    for (final svc in registry.services) {
      if (seen.contains(svc.subdomain)) continue;
      items.add(_NavItem(
        svc.label,
        Icons.extension,
        '/${svc.subdomain}',
        children: svc.pages
            .map((p) => _NavItem(
                  p.label,
                  Icons.chevron_right,
                  '/${svc.subdomain}/${p.route}',
                ))
            .toList(),
      ));
    }
    items.add(_NavItem('Settings', Icons.settings, '/settings'));
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final ctx = AdminContextProvider.of(context);
    final navItems = (ctx?.registry?.loaded == true)
        ? _registryNavItems(ctx!.registry!)
        : _fallbackNavItems();
    final rail = Theme.of(context).colorScheme.surfaceContainer;
    if (collapsed) {
      return Material(
        color: rail,
        child: Column(
          children: [
            SidebarBrand(
              logoUrl: logoUrl,
              appName: appName,
              fallbackIcon: Icons.admin_panel_settings,
              collapsed: true,
              onToggle: onToggleRail,
            ),
            const Divider(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: Sentin8Spacing.sm),
                children: [
                  for (final item in navItems)
                    if (item.children != null)
                      _SimpleNavItem(
                        item: item,
                        route: route,
                        onNavigate: onNavigate,
                        collapsed: true,
                        sectionActive: route.startsWith(item.route),
                      )
                    else
                      _SimpleNavItem(
                        item: item,
                        route: route,
                        onNavigate: onNavigate,
                        collapsed: true,
                      ),
                ],
              ),
            ),
            if (auth != null) ...[
              const Divider(),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Sentin8Spacing.xs),
                child: UserMenu(auth: auth!, collapsed: true),
              ),
            ],
          ],
        ),
      );
    }

    return Material(
      color: rail,
      child: Column(
        children: [
          SidebarBrand(
            logoUrl: logoUrl,
            appName: appName,
            fallbackIcon: Icons.admin_panel_settings,
            onToggle: onToggleRail,
          ),
          const Divider(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: Sentin8Spacing.lg),
              children: [
                for (final item in navItems) ...[
                  if (item.children != null)
                    _ExpansionNavItem(item: item, route: route, onNavigate: onNavigate)
                  else
                    _SimpleNavItem(item: item, route: route, onNavigate: onNavigate),
                ],
              ],
            ),
          ),
          const Divider(),
          if (auth != null) UserMenu(auth: auth!),
        ],
      ),
    );
  }
}

class _SimpleNavItem extends StatelessWidget {
  final _NavItem item;
  final String route;
  final void Function(String) onNavigate;
  final bool collapsed;
  final bool sectionActive;
  const _SimpleNavItem({
    required this.item,
    required this.route,
    required this.onNavigate,
    this.collapsed = false,
    this.sectionActive = false,
  });

  @override
  Widget build(BuildContext context) {
    final selected = route == item.route || sectionActive;
    if (collapsed) {
      return Semantics(
        button: true,
        selected: selected,
        label: item.label,
        child: Center(
          child: IconButton(
            icon: Icon(item.icon,
                size: 22,
                color: selected ? Theme.of(context).colorScheme.primary : null),
            tooltip: item.label,
            onPressed: () => onNavigate(item.route),
          ),
        ),
      );
    }
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      child: ListTile(
        leading: Icon(item.icon, size: 20, color: selected ? Theme.of(context).colorScheme.primary : null),
        title: Text(item.label, style: TextStyle(fontWeight: selected ? FontWeight.bold : FontWeight.normal)),
        selected: selected,
        onTap: () => onNavigate(item.route),
      ),
    );
  }
}

class _ExpansionNavItem extends StatefulWidget {
  final _NavItem item;
  final String route;
  final void Function(String) onNavigate;
  const _ExpansionNavItem({required this.item, required this.route, required this.onNavigate});

  @override
  State<_ExpansionNavItem> createState() => _ExpansionNavItemState();
}

class _ExpansionNavItemState extends State<_ExpansionNavItem> {
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    _expanded = widget.route.startsWith(widget.item.route);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header - uses InkWell for reliable CanvasKit click handling.
        InkWell(
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Icon(widget.item.icon, size: 20),
                const SizedBox(width: 12),
                Text(widget.item.label, style: Sentin8Text.bodyMedium),
                const Spacer(),
                Icon(_expanded ? Icons.expand_less : Icons.expand_more, size: 20),
              ],
            ),
          ),
        ),
        // Children - shown when expanded.
        if (_expanded)
          for (final child in widget.item.children!)
            InkWell(
              onTap: () => widget.onNavigate(child.route),
              child: Padding(
                padding: const EdgeInsets.only(left: 56, right: 16, top: 8, bottom: 8),
                child: Row(
                  children: [
                    Icon(child.icon, size: 16),
                    const SizedBox(width: 8),
                    Text(child.label, style: const TextStyle(fontSize: 13)),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _PageContent extends StatelessWidget {
  final String route;
  final void Function(String) onNavigate;
  const _PageContent({required this.route, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    debugPrint('[PageContent] build: route=$route');
    if (route == '/' || route.isEmpty) {
      return const OverviewPage();
    }

    // Settings route - keep the hand-written settings page.
    if (route == '/settings') return const SettingsPage();

    // The open-banking group has hand-written pages (a curated provider/
    // recipients/consents surface), not SDUI - it stays a compiled
    // exception under the registry-driven routing.
    if (route == '/open-banking') return const OpenBankingOverviewPage();
    if (route.startsWith('/open-banking/')) {
      return OpenBankingSectionPage(
          section: route.replaceFirst('/open-banking/', ''));
    }

    // Service routes render via SDUI. When the registry is loaded the
    // service list is DATA (a composed vertical's pages render with no
    // app code); the compiled list is the fallback for an unreachable
    // listing (offline dev, a signed-out session).
    final ctx = AdminContextProvider.of(context);
    final services = (ctx?.registry?.loaded == true)
        ? ctx!.registry!.services.map((s) => s.subdomain).toList()
        : [
            'ledger',
            'payments',
            'openfin8-ca',
            'reporting',
            'risk',
            'compliance',
            'accounting',
            'lending',
            'branch',
            // Platform agent plane: the service owns its pages, this console is a
            // rendering host (no bank8-specific knowledge baked in).
            'ai',
          ];
    for (final service in services) {
      final prefix = '/$service';
      if (route == prefix) {
        return Bank8SduiPage(service: service, page: 'overview', onNavigate: onNavigate);
      }
      if (route.startsWith('$prefix/')) {
        final fullPage = route.replaceFirst('$prefix/', '');
        // Parse query params (e.g. "products/new?type=current_account")
        // and pass them as extraProps to the SDUI page.
        Map<String, dynamic>? extraProps;
        String page = fullPage;
        if (fullPage.contains('?')) {
          final uri = Uri.parse(fullPage);
          page = uri.path;
          for (final entry in uri.queryParameters.entries) {
            extraProps ??= {};
            extraProps[entry.key] = entry.value;
          }
        }
        return Bank8SduiPage(service: service, page: page, onNavigate: onNavigate, extraProps: extraProps);
      }
    }

    return const Center(child: Text('Page not found'));
  }
}