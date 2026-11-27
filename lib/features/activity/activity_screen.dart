import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/services/services.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/models.dart';
import '../../shared/providers/providers.dart';
import '../../shared/widgets/status_indicator.dart';

/// A list read that answers honestly. [ApiService] folds a dropped connection,
/// a 401 and a 500 into the same empty list, so a screen that calls it can
/// never tell a failure from an empty history — and would render the failure
/// as "no activity yet". The GET is made here instead: null means the read
/// failed, and a list is the backend's own answer.
Future<List<T>?> _readList<T>(
  Uri uri,
  String? token,
  T Function(Map<String, dynamic>) parse,
) async {
  try {
    final response = await http.get(
      uri,
      headers: {
        'Content-Type': 'application/json',
        if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
      },
    ).timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) return null;
    return (jsonDecode(response.body) as List<dynamic>)
        .map((json) => parse(json as Map<String, dynamic>))
        .toList();
  } catch (_) {
    return null;
  }
}

/// Activity / history list. Records what the user did: their past service
/// requests (customer) or completed jobs (provider). Same screen for both —
/// pass [providerId] for the provider variant.
class ActivityScreen extends StatefulWidget {
  /// When set, shows the provider's job history; otherwise the customer's
  /// request history (by phone).
  final int? providerId;

  const ActivityScreen({super.key, this.providerId});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  bool _loading = true;
  bool _hasError = false;
  List<TowRequestModel> _items = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    final token = context.read<AppState>().apiService.authToken;
    final providerId = widget.providerId;
    setState(() {
      _loading = _items.isEmpty;
      _hasError = false;
    });
    final uri = Uri.parse(
      providerId != null
          ? ApiConstants.providerHistory(providerId)
          : ApiConstants.requestsMineHistory,
    ).replace(queryParameters: {'skip': '0', 'take': '50'});
    final items = await _readList(uri, token, ApiService.requestFromJson);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _hasError = items == null;
      if (items != null) _items = items;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: Text(l10n.activity)),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _hasError && _items.isEmpty
                ? _error(context, l10n)
                : _items.isEmpty
                    ? _empty(context, l10n)
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                        itemCount: _items.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 12),
                        itemBuilder: (context, i) => _ActivityCard(
                          request: _items[i],
                          isProvider: widget.providerId != null,
                        ),
                      ),
      ),
    );
  }

  Widget _error(BuildContext context, AppLocalizations l10n) {
    return _StateView(
      icon: Icons.cloud_off,
      tint: Theme.of(context).colorScheme.error,
      title: l10n.historyError,
      message: l10n.noConnection,
      action: OutlinedButton.icon(
        onPressed: _load,
        icon: const Icon(Icons.refresh, size: 20),
        label: Text(l10n.retry),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24),
        ),
      ),
    );
  }

  Widget _empty(BuildContext context, AppLocalizations l10n) {
    return _StateView(
      icon: Icons.history,
      tint: Theme.of(context).colorScheme.onSurfaceVariant,
      title: l10n.noActivityYet,
    );
  }
}

/// Empty / failure state. Scrollable so pull-to-refresh keeps working, and
/// vertically centred rather than pushed down by a fixed gap.
class _StateView extends StatelessWidget {
  final IconData icon;
  final Color tint;
  final String title;
  final String? message;
  final Widget? action;

  const _StateView({
    required this.icon,
    required this.tint,
    required this.title,
    this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      color: tint.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, size: 40, color: tint),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (message != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      message!,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                  if (action != null) ...[
                    const SizedBox(height: 24),
                    action!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActivityCard extends StatelessWidget {
  final TowRequestModel request;

  /// The provider's own job history keeps the operational status vocabulary;
  /// the customer's history reads the four trip states.
  final bool isProvider;

  const _ActivityCard({required this.request, this.isProvider = false});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final service = request.serviceType;
    final when = request.completedAt ?? request.createdAt;
    // A covered job is invoiced to the payer, so the customer's own history
    // shows no figure. The provider's history keeps it — that is the amount
    // they bill the insurer for.
    final fare = request.status == RequestStatus.completed &&
            (isProvider || !request.isCovered)
        ? request.finalFare ?? request.estimatedFare
        : null;
    final note = request.problemDescription?.trim();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(service?.icon ?? Icons.local_shipping,
                    color: AppColors.accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      service?.label ?? l10n.service,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      DateFormat('MMM d, yyyy • h:mm a').format(when.toLocal()),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _StatusChip(status: request.status, isProvider: isProvider),
            ],
          ),

          if (request.assignedProvider != null) ...[
            const SizedBox(height: 12),
            _MetaRow(
              icon: Icons.person_outline,
              text: request.assignedProvider!.name,
            ),
          ],

          if (note != null && note.isNotEmpty) ...[
            const SizedBox(height: 8),
            _MetaRow(icon: Icons.notes, text: note, maxLines: 2),
          ],

          if (request.isCovered) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                CoverageBadge(payerName: request.payerName, compact: true),
                if (request.isEscalated) const EscalatedBadge(compact: true),
              ],
            ),
          ],

          if (fare != null || request.customerRating != null) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: colorScheme.outline),
            const SizedBox(height: 12),
            Row(
              children: [
                if (fare != null)
                  Text(
                    '${fare.toStringAsFixed(3)} ${l10n.omr}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurface,
                    ),
                  ),
                const Spacer(),
                if (request.customerRating != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(5, (i) {
                      return Icon(
                        i < request.customerRating!
                            ? Icons.star
                            : Icons.star_border,
                        size: 16,
                        color: i < request.customerRating!
                            ? Colors.amber
                            : colorScheme.outline,
                      );
                    }),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// One secondary line inside a card: a muted icon and text that truncates
/// rather than pushing the card out of shape.
class _MetaRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final int maxLines;

  const _MetaRow({
    required this.icon,
    required this.text,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: colorScheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
          ),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  final RequestStatus status;
  final bool isProvider;
  const _StatusChip({required this.status, this.isProvider = false});

  /// Status colours stay brand constants, but the dark palette's own variants
  /// (and the scheme's secondary/tertiary) are used where the light tone would
  /// disappear against a dark card.
  Color _color(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    switch (status) {
      case RequestStatus.scheduled:
        return colorScheme.secondary;
      case RequestStatus.completed:
        return isDark ? AppColors.darkSuccess : AppColors.success;
      case RequestStatus.cancelled:
        return colorScheme.error;
      case RequestStatus.searching:
      case RequestStatus.pending:
        return colorScheme.tertiary;
      case RequestStatus.awaitingCustomer:
      case RequestStatus.accepted:
      case RequestStatus.arrived:
      case RequestStatus.inProgress:
        return AppColors.accent;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final color = _color(context);
    // The four trip states are wordier than the old one-word statuses, so the
    // chip is capped and ellipsized instead of pushing the service name out of
    // the row.
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 132),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(
          localizedStatusLabel(l10n, status, forProvider: isProvider),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
      ),
    );
  }
}
