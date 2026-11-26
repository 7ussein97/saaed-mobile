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
                        padding: const EdgeInsets.all(20),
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
    // ListView so pull-to-refresh still works.
    return ListView(
      children: [
        const SizedBox(height: 120),
        const Icon(Icons.cloud_off, size: 56, color: AppColors.error),
        const SizedBox(height: 16),
        Center(
          child: Text(l10n.historyError,
              style: Theme.of(context).textTheme.titleMedium),
        ),
        const SizedBox(height: 16),
        Center(
          child: OutlinedButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh),
            label: Text(l10n.retry),
          ),
        ),
      ],
    );
  }

  Widget _empty(BuildContext context, AppLocalizations l10n) {
    // ListView so pull-to-refresh still works when empty.
    return ListView(
      children: [
        const SizedBox(height: 120),
        Icon(Icons.history,
            size: 56, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(height: 16),
        Center(
          child: Text(l10n.noActivityYet,
              style: Theme.of(context).textTheme.titleMedium),
        ),
      ],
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
    final service = request.serviceType;
    final when = request.completedAt ?? request.createdAt;
    final fare = request.finalFare ?? request.estimatedFare;
    // A covered job is invoiced to the payer, so the customer's own history
    // shows no figure. The provider's history keeps it — that is the amount
    // they bill the insurer for.
    final showFare = request.status == RequestStatus.completed &&
        fare != null &&
        (isProvider || !request.isCovered);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
            child: Icon(service?.icon ?? Icons.local_shipping,
                color: AppColors.primary, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        service?.label ?? l10n.service,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    _StatusChip(
                      status: request.status,
                      isProvider: isProvider,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  DateFormat('MMM d, yyyy • h:mm a').format(when.toLocal()),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (request.assignedProvider != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.person,
                          size: 14,
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          request.assignedProvider!.name,
                          style: Theme.of(context).textTheme.bodySmall,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
                if (request.problemDescription != null &&
                    request.problemDescription!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    request.problemDescription!,
                    style: Theme.of(context).textTheme.bodySmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (request.isCovered) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      CoverageBadge(
                          payerName: request.payerName, compact: true),
                      if (request.isEscalated)
                        const EscalatedBadge(compact: true),
                    ],
                  ),
                ],
                if (showFare || request.customerRating != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (showFare)
                        Text(
                          '${fare.toStringAsFixed(3)} ${l10n.omr}',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                        ),
                      const Spacer(),
                      if (request.customerRating != null)
                        Row(
                          children: List.generate(5, (i) {
                            return Icon(
                              i < request.customerRating!
                                  ? Icons.star
                                  : Icons.star_border,
                              size: 14,
                              color: Colors.amber,
                            );
                          }),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final RequestStatus status;
  final bool isProvider;
  const _StatusChip({required this.status, this.isProvider = false});

  Color get _color {
    switch (status) {
      case RequestStatus.scheduled:
        return AppColors.navy;
      case RequestStatus.completed:
        return AppColors.success;
      case RequestStatus.cancelled:
        return AppColors.error;
      case RequestStatus.searching:
      case RequestStatus.pending:
        return AppColors.info;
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
    // The four trip states are wordier than the old one-word statuses, so the
    // chip is capped and ellipsized instead of pushing the service name out of
    // the row.
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 140),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: _color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          localizedStatusLabel(l10n, status, forProvider: isProvider),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: _color,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
