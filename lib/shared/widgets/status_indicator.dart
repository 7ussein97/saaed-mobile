import 'package:flutter/material.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/models.dart';

/// Localized display label for a request status.
///
/// The customer reads exactly four trip states — finding a driver, driver on
/// the way, driver arrived, service in progress (plus the terminal complete /
/// cancelled). `AwaitingCustomer` deliberately has no name of its own: it is a
/// decision the customer still has to make, so it folds into the
/// finding-a-driver state here and is rendered as a decision by
/// [customerStatusHeadline] and the tracking screen.
///
/// [forProvider] keeps the operational vocabulary for the provider's own job
/// history, where "your driver is on the way" would be nonsense.
String localizedStatusLabel(
  AppLocalizations l10n,
  RequestStatus status, {
  bool forProvider = false,
}) {
  if (forProvider) {
    switch (status) {
      case RequestStatus.scheduled:
        return l10n.statusScheduled;
      case RequestStatus.searching:
        return l10n.searching;
      case RequestStatus.pending:
        return l10n.waitingForResponse;
      case RequestStatus.awaitingCustomer:
        return l10n.providerFoundConfirm;
      case RequestStatus.accepted:
        return l10n.helpIsOnTheWay;
      case RequestStatus.arrived:
        return l10n.providerArrived;
      case RequestStatus.inProgress:
        return l10n.towingInProgress;
      case RequestStatus.completed:
        return l10n.completed;
      case RequestStatus.cancelled:
        return l10n.cancelled;
    }
  }
  switch (status) {
    case RequestStatus.scheduled:
    case RequestStatus.searching:
    case RequestStatus.pending:
    case RequestStatus.awaitingCustomer:
      return l10n.tripFindingDriver;
    case RequestStatus.accepted:
      return l10n.tripDriverOnWay;
    case RequestStatus.arrived:
      return l10n.tripDriverArrived;
    case RequestStatus.inProgress:
      return l10n.tripInService;
    case RequestStatus.completed:
      return l10n.tripCompleted;
    case RequestStatus.cancelled:
      return l10n.cancelled;
  }
}

/// Headline shown above a live trip. Same four states as
/// [localizedStatusLabel], except at `AwaitingCustomer` where it reads as the
/// decision the customer is being asked to make.
String customerStatusHeadline(AppLocalizations l10n, RequestStatus status) =>
    status == RequestStatus.awaitingCustomer
        ? l10n.providerWantsToHelp
        : localizedStatusLabel(l10n, status);

/// Marks a job the customer does not pay for: the insurer or auto club named
/// on the request is invoiced instead, through a relationship that already
/// exists between them and the operator.
class CoverageBadge extends StatelessWidget {
  final String? payerName;

  /// Tighter type and padding for dense rows such as the activity list.
  final bool compact;

  const CoverageBadge({super.key, this.payerName, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final name = payerName?.trim();
    return _BadgePill(
      icon: Icons.verified_user,
      label: name == null || name.isEmpty
          ? l10n.coveredBadge
          : '${l10n.coveredBadge} · $name',
      color: AppColors.success,
      compact: compact,
    );
  }
}

/// Explains a longer wait: the customer chose to reach the nearest approved
/// truck even though they fall outside its declared service zone.
class EscalatedBadge extends StatelessWidget {
  final bool compact;

  const EscalatedBadge({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return _BadgePill(
      icon: Icons.travel_explore,
      label: AppLocalizations.of(context).escalatedBadge,
      color: AppColors.warning,
      compact: compact,
    );
  }
}

class _BadgePill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool compact;

  const _BadgePill({
    required this.icon,
    required this.label,
    required this.color,
    required this.compact,
  });

  @override
  Widget build(BuildContext context) {
    // A payer name can be long, and these sit inside Wraps that hand out
    // unbounded width — cap the pill so it ellipsizes instead of overflowing.
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: compact ? 170 : 240),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 10,
          vertical: compact ? 3 : 5,
        ),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: compact ? 12 : 14, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: compact ? 11 : 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Displays the current status of a request with visual feedback.
class StatusIndicator extends StatelessWidget {
  final RequestStatus status;
  final double? etaMinutes;
  final bool showEta;

  const StatusIndicator({
    super.key,
    required this.status,
    this.etaMinutes,
    this.showEta = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: _getBackgroundColor(),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          _StatusDot(status: status),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  customerStatusHeadline(l10n, status),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: _getTextColor(),
                  ),
                ),
                if (showEta && etaMinutes != null && status.isActive) ...[
                  const SizedBox(height: 4),
                  Text(
                    '${l10n.arrivingInMinutes} ~${etaMinutes!.ceil()} ${l10n.minutesShort}',
                    style: TextStyle(
                      fontSize: 14,
                      color: _getTextColor().withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (status == RequestStatus.searching || status == RequestStatus.pending)
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _getTextColor(),
              ),
            ),
          if (status == RequestStatus.scheduled)
            Icon(
              Icons.calendar_month,
              color: _getTextColor(),
              size: 26,
            ),
          if (status == RequestStatus.awaitingCustomer)
            Icon(
              Icons.handshake,
              color: _getTextColor(),
              size: 26,
            ),
          if (status == RequestStatus.arrived)
            Icon(
              Icons.check_circle,
              color: _getTextColor(),
              size: 28,
            ),
        ],
      ),
    );
  }

  Color _getBackgroundColor() {
    switch (status) {
      case RequestStatus.scheduled:
        return AppColors.navy.withValues(alpha: 0.1);
      case RequestStatus.searching:
      case RequestStatus.pending:
        return AppColors.info.withValues(alpha: 0.1);
      case RequestStatus.awaitingCustomer:
      case RequestStatus.accepted:
        return AppColors.accent.withValues(alpha: 0.1);
      case RequestStatus.arrived:
        return AppColors.success.withValues(alpha: 0.1);
      case RequestStatus.inProgress:
        return AppColors.warning.withValues(alpha: 0.1);
      case RequestStatus.completed:
        return AppColors.success.withValues(alpha: 0.1);
      case RequestStatus.cancelled:
        return AppColors.error.withValues(alpha: 0.1);
    }
  }

  Color _getTextColor() {
    switch (status) {
      case RequestStatus.scheduled:
        return AppColors.navy;
      case RequestStatus.searching:
      case RequestStatus.pending:
        return AppColors.info;
      case RequestStatus.awaitingCustomer:
      case RequestStatus.accepted:
        return AppColors.accent;
      case RequestStatus.arrived:
        return AppColors.success;
      case RequestStatus.inProgress:
        return AppColors.warning;
      case RequestStatus.completed:
        return AppColors.success;
      case RequestStatus.cancelled:
        return AppColors.error;
    }
  }
}

class _StatusDot extends StatefulWidget {
  final RequestStatus status;

  const _StatusDot({required this.status});

  @override
  State<_StatusDot> createState() => _StatusDotState();
}

class _StatusDotState extends State<_StatusDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );
    _animation = Tween<double>(begin: 0.8, end: 1.2).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );

    if (_shouldPulse) {
      _controller.repeat(reverse: true);
    }
  }

  bool get _shouldPulse =>
      widget.status == RequestStatus.searching ||
      widget.status == RequestStatus.pending ||
      widget.status == RequestStatus.awaitingCustomer ||
      widget.status == RequestStatus.accepted;

  @override
  void didUpdateWidget(_StatusDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.status != oldWidget.status) {
      if (_shouldPulse) {
        _controller.repeat(reverse: true);
      } else {
        _controller.stop();
        _controller.reset();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color get _dotColor {
    switch (widget.status) {
      case RequestStatus.scheduled:
        return AppColors.navy;
      case RequestStatus.searching:
      case RequestStatus.pending:
        return AppColors.info;
      case RequestStatus.awaitingCustomer:
      case RequestStatus.accepted:
        return AppColors.accent;
      case RequestStatus.arrived:
        return AppColors.success;
      case RequestStatus.inProgress:
        return AppColors.warning;
      case RequestStatus.completed:
        return AppColors.success;
      case RequestStatus.cancelled:
        return AppColors.error;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Transform.scale(
          scale: _controller.isAnimating ? _animation.value : 1.0,
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: _dotColor,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: _dotColor.withValues(alpha: 0.5),
                  blurRadius: 8,
                  spreadRadius: 2,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Availability toggle switch for providers
class AvailabilityToggle extends StatelessWidget {
  final bool isAvailable;
  final ValueChanged<bool>? onChanged;
  final bool isLoading;

  const AvailabilityToggle({
    super.key,
    required this.isAvailable,
    this.onChanged,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isLoading ? null : () => onChanged?.call(!isAvailable),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: isAvailable
              ? AppColors.success.withValues(alpha: 0.1)
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isAvailable
                ? AppColors.success
                : Theme.of(context).colorScheme.outline,
            width: 2,
          ),
        ),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: isAvailable ? AppColors.success : AppColors.textTertiary,
                shape: BoxShape.circle,
              ),
              child: isLoading
                  ? const Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      ),
                    )
                  : Icon(
                      isAvailable ? Icons.check : Icons.close,
                      color: Colors.white,
                      size: 32,
                    ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Builder(
                builder: (context) {
                  final l10n = AppLocalizations.of(context);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isAvailable ? l10n.online : l10n.offline,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: isAvailable
                              ? AppColors.success
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isAvailable 
                            ? l10n.incomingRequests
                            : l10n.goOnline,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ],
                  );
                },
              ),
            ),
            Switch(
              value: isAvailable,
              onChanged: isLoading ? null : onChanged,
              activeTrackColor: AppColors.success,
              thumbColor: WidgetStateProperty.all(Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}
