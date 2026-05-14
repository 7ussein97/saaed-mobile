import 'package:flutter/material.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/models.dart';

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
                  status.displayName,
                  style: TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: _getTextColor(),
                  ),
                ),
                if (showEta && etaMinutes != null && status.isActive) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Arriving in ~${etaMinutes!.ceil()} minutes',
                    style: TextStyle(
                      fontFamily: 'Outfit',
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
      case RequestStatus.searching:
      case RequestStatus.pending:
        return AppColors.info.withValues(alpha: 0.1);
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
      case RequestStatus.searching:
      case RequestStatus.pending:
        return AppColors.info;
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

    if (widget.status == RequestStatus.searching ||
        widget.status == RequestStatus.pending ||
        widget.status == RequestStatus.accepted) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(_StatusDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.status != oldWidget.status) {
      if (widget.status == RequestStatus.searching ||
          widget.status == RequestStatus.pending ||
          widget.status == RequestStatus.accepted) {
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
      case RequestStatus.searching:
      case RequestStatus.pending:
        return AppColors.info;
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
              : AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isAvailable ? AppColors.success : AppColors.border,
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
                          color: isAvailable ? AppColors.success : AppColors.textSecondary,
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
