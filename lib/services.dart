// SPDX-FileCopyrightText: Copyright Logically Magic Inc. <hello@logicallymagic.com>
// SPDX-FileCopyrightText: Copyright Hamid Jahanzad <Hamid@Jahanzad.com>
// SPDX-FileCopyrightText: Copyright Contributors to the Bank8:Admin
// SPDX-License-Identifier: Apache-2.0

// Bank8:Admin services - BFF proxy access layer
//
// All API calls go through the BFF proxy: {bff}/proxy/{serviceName}{path}
// The BffApiClient uses credentials: 'include' so the HttpOnly bff-session
// cookie is sent automatically (SSO with Dash via shared cookie domain).

export 'package:sentin8/sentin8.dart'
    show BffApiClient, ApiResponse, generateCorrelationId;

import 'package:sentin8/sentin8.dart';

/// One registered vertical service as the platform reports it: its proxy
/// subdomain, its console label, its icon, whether it is enabled in this
/// environment, and its SDUI pages.
///
/// The registry is DATA: the sidebar, the service registry and the page
/// routing are all derived from it, so a composed vertical's console
/// pages render with zero app code. The enrolled services come from the
/// platform's registry endpoint; the app derives nothing.
class RegisteredService {
  final String subdomain;
  final String label;
  final String icon;
  final String serviceFlag;
  final bool enabled;
  final List<RegisteredPage> pages;

  const RegisteredService({
    required this.subdomain,
    required this.label,
    required this.icon,
    required this.serviceFlag,
    required this.enabled,
    required this.pages,
  });

  factory RegisteredService.fromJson(Map<String, dynamic> json) {
    final rawPages = json['pages'];
    final pages = <RegisteredPage>[];
    if (rawPages is List) {
      for (final p in rawPages) {
        if (p is Map<String, dynamic>) pages.add(RegisteredPage.fromJson(p));
      }
    }
    return RegisteredService(
      subdomain: (json['subdomain'] ?? '') as String,
      label: (json['label'] ?? json['service'] ?? '') as String,
      icon: (json['icon'] ?? 'extension') as String,
      serviceFlag: (json['service_flag'] ?? '') as String,
      enabled: (json['enabled'] ?? false) as bool,
      pages: pages,
    );
  }
}

/// One SDUI page inside a registered service.
class RegisteredPage {
  final String route;
  final String label;
  final String icon;

  const RegisteredPage({required this.route, required this.label, required this.icon});

  factory RegisteredPage.fromJson(Map<String, dynamic> json) => RegisteredPage(
        route: (json['route'] ?? '') as String,
        label: (json['label'] ?? json['route'] ?? '') as String,
        icon: (json['icon'] ?? 'extension') as String,
      );
}

/// The data-driven service registry.
///
/// Fetches the platform's enrolled-services listing
/// (`GET /proxy/sys/v1/verticals/services?org_id=&env_id=`) once after
/// sign-in and exposes:
/// - a BFF client per service subdomain (lazily built, cached);
/// - the page tree for the sidebar.
///
/// When the listing is unreachable (offline dev, a platform without the
/// endpoint yet, a signed-out session) the registry stays empty and the
/// shell falls back to the compiled nav list - so an old deployment is
/// never blank, and a new composed vertical renders as soon as the
/// platform answers.
class ServiceRegistry {
  final String bffBaseUrl;
  final String? csrfToken;
  final String? correlationId;
  final String? orgId;
  final String? envId;

  final Map<String, BffApiClient> _clients = {};
  final List<RegisteredService> services = [];
  bool loaded = false;
  String? error;

  ServiceRegistry({
    required this.bffBaseUrl,
    required this.csrfToken,
    required this.correlationId,
    this.orgId,
    this.envId,
  });

  BffApiClient? clientFor(String subdomain) => _clients[subdomain];

  /// Fetch the enrolled services and build the client map. Safe to call
  /// repeatedly: a failed fetch leaves the previous state intact.
  Future<void> load() {
    final sys = BffApiClient(
      bffBaseUrl: bffBaseUrl.replaceAll(RegExp(r'/+$'), ''),
      serviceName: 'sys',
      csrfToken: csrfToken,
      correlationId: correlationId,
    );
    return sys.get('/v1/verticals/services').then((resp) {
      // A bare JSON array (this endpoint's shape) arrives wrapped:
      // `data['data']` - see `ApiResponse.fromStatusBody`.
      final List<dynamic>? raw = (resp.statusCode == 200 && resp.data != null)
          ? resp.data!['data'] as List<dynamic>?
          : null;
      if (raw is! List) {
        error = resp.error ?? 'registry responded ${resp.statusCode}';
        return;
      }
      services
        ..clear()
        ..addAll(raw
            .whereType<Map<String, dynamic>>()
            .map(RegisteredService.fromJson)
            // Only services the console can actually reach: an entry
            // without a subdomain cannot be proxied.
            .where((s) => s.subdomain.isNotEmpty));
      for (final svc in services) {
        _clients.putIfAbsent(
          svc.subdomain,
          () => BffApiClient(
            bffBaseUrl: bffBaseUrl.replaceAll(RegExp(r'/+$'), ''),
            serviceName: svc.subdomain,
            csrfToken: csrfToken,
            correlationId: correlationId,
          ),
        );
      }
      loaded = true;
      error = null;
    }).catchError((e) {
      error = '$e';
    });
  }
}

/// Centralized service registry for Bank8:Admin.
///
/// Provides typed API clients for each backend service, all routed through BFF.
class AdminServices {
  final BffApiClient ledger;
  final BffApiClient payments;
  /// Open banking rides OpenFin8 - the per-jurisdiction FDX provider
  // surfaces are openfin8-ca/us/uk/eu (here: the Canada deployment).
  final BffApiClient openBanking;
  final BffApiClient reporting;
  final BffApiClient risk;
  final BffApiClient compliance;
  /// Book of account: GL, mapping, journal, trial balance, periods, FX.
  final BffApiClient accounting;
  /// Lending: products, applications, loans, collections.
  final BffApiClient lending;
  /// Branch: offices, tellers, cashier sessions, vault.
  final BffApiClient branch;
  /// Agent plane: conversations, tools, agents, and the human-oversight
  /// approval queue an irreversible tool call parks in.
  final BffApiClient ai;
  final BffApiClient db;
  final BffApiClient storage;
  final BffApiClient post;

  AdminServices._({
    required this.ledger,
    required this.payments,
    required this.openBanking,
    required this.reporting,
    required this.risk,
    required this.compliance,
    required this.accounting,
    required this.lending,
    required this.branch,
    required this.ai,
    required this.db,
    required this.storage,
    required this.post,
  });

  /// Create AdminServices from runtime context + auth state.
  factory AdminServices({
    required String bffBaseUrl,
    String? csrfToken,
    String? correlationId,
  }) {
    final base = bffBaseUrl.replaceAll(RegExp(r'/+$'), '');
    return AdminServices._(
      ledger: BffApiClient(bffBaseUrl: base, serviceName: 'bank8-ledger', csrfToken: csrfToken, correlationId: correlationId),
      payments: BffApiClient(bffBaseUrl: base, serviceName: 'bank8-payments', csrfToken: csrfToken, correlationId: correlationId),
      openBanking: BffApiClient(bffBaseUrl: base, serviceName: 'openfin8-ca', csrfToken: csrfToken, correlationId: correlationId),
      reporting: BffApiClient(bffBaseUrl: base, serviceName: 'bank8-reporting', csrfToken: csrfToken, correlationId: correlationId),
      risk: BffApiClient(bffBaseUrl: base, serviceName: 'bank8-risk', csrfToken: csrfToken, correlationId: correlationId),
      compliance: BffApiClient(bffBaseUrl: base, serviceName: 'bank8-compliance', csrfToken: csrfToken, correlationId: correlationId),
      accounting: BffApiClient(bffBaseUrl: base, serviceName: 'bank8-accounting', csrfToken: csrfToken, correlationId: correlationId),
      lending: BffApiClient(bffBaseUrl: base, serviceName: 'bank8-lending', csrfToken: csrfToken, correlationId: correlationId),
      branch: BffApiClient(bffBaseUrl: base, serviceName: 'bank8-branch', csrfToken: csrfToken, correlationId: correlationId),
      // Platform service - the proxy resolves the bare subdomain.
      ai: BffApiClient(bffBaseUrl: base, serviceName: 'ai', csrfToken: csrfToken, correlationId: correlationId),
      db: BffApiClient(bffBaseUrl: base, serviceName: 'db', csrfToken: csrfToken, correlationId: correlationId),
      storage: BffApiClient(bffBaseUrl: base, serviceName: 'storage', csrfToken: csrfToken, correlationId: correlationId),
      post: BffApiClient(bffBaseUrl: base, serviceName: 'post', csrfToken: csrfToken, correlationId: correlationId),
    );
  }
}