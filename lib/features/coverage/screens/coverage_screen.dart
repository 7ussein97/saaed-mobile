import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/services/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/models.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/widgets/widgets.dart';
import '../widgets/payer_picker_sheet.dart';
import 'vehicles_screen.dart';

/// A list read that answers honestly. [ApiService] folds a dropped connection,
/// a 401 and a 500 into the same empty list, so a screen that calls it would
/// tell a customer who HAS cover saved that they have none. The GET is made
/// here instead: null means the read failed, and a list is the backend's own
/// answer.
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

/// The customer's side of the arrangement that already exists between their
/// insurer and its approved tow operators: which car is covered by whom.
///
/// Attaching one of these to a request is what keeps the customer away from a
/// truck their insurer will not pay — so the insurer is always picked from the
/// canonical list, never typed.
class CoverageScreen extends StatefulWidget {
  const CoverageScreen({super.key});

  @override
  State<CoverageScreen> createState() => _CoverageScreenState();
}

class _CoverageScreenState extends State<CoverageScreen> {
  bool _loading = true;

  /// At least one of the three reads did not answer. Nothing on this screen may
  /// then be presented as a fact about what the customer has on file.
  bool _failed = false;
  List<CoverageProfileModel> _coverage = const [];
  List<PayerModel> _payers = const [];
  List<VehicleModel> _vehicles = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _loading = _coverage.isEmpty);
    final token = context.read<AppState>().apiService.authToken;
    final coverage = await _readList(
      Uri.parse(ApiConstants.coverage),
      token,
      CoverageProfileModel.fromJson,
    );
    final payers = await _readList(
      Uri.parse(ApiConstants.payers),
      token,
      PayerModel.fromJson,
    );
    final vehicles = await _readList(
      Uri.parse(ApiConstants.vehicles),
      token,
      VehicleModel.fromJson,
    );
    if (!mounted) return;
    setState(() {
      // What came back replaces what was held; what did not is left alone, so
      // a failed refresh never empties a list the backend already answered.
      if (coverage != null) _coverage = coverage;
      if (payers != null) _payers = payers;
      if (vehicles != null) _vehicles = vehicles;
      _failed = coverage == null || payers == null || vehicles == null;
      _loading = false;
    });
  }

  /// A policy covers a car, so there is nothing to add until the customer has
  /// saved one — send them there rather than showing an empty picker.
  Future<void> _openForm() async {
    final l10n = AppLocalizations.of(context);
    // The insurers and the cars are what this form is made of. Neither can be
    // picked out of a read that failed, and an empty picker would read as "you
    // have none".
    if (_failed) {
      _showReadFailed(l10n);
      return;
    }
    if (_vehicles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.noVehiclesYet)),
      );
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const VehiclesScreen()),
      );
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      if (_failed) {
        _showReadFailed(l10n);
        return;
      }
      if (_vehicles.isEmpty) return;
    }

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _CoverageFormSheet(payers: _payers, vehicles: _vehicles),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _confirmRemove(CoverageProfileModel profile) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.removeCoverage),
        content: Text(
          '${profile.payer.name} · ${profile.vehicle.plateNumber}'
          '\n\n${l10n.confirmDelete}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              MaterialLocalizations.of(dialogContext).cancelButtonLabel,
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: Text(l10n.removeCoverage),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final removed =
        await context.read<AppState>().apiService.deleteCoverage(profile.id);
    if (!mounted) return;
    if (!removed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.error), backgroundColor: AppColors.error),
      );
      return;
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(l10n.myInsurance),
        actions: [
          IconButton(
            icon: const Icon(Icons.directions_car_outlined),
            tooltip: l10n.myVehicles,
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const VehiclesScreen()),
              );
              if (mounted) await _load();
            },
          ),
          const LanguageSwitcherAction(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openForm,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: Text(l10n.addInsurance),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _failed && _coverage.isEmpty
                ? _error(context, l10n)
                : _coverage.isEmpty
                    ? _empty(context, l10n)
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
                        itemCount: _coverage.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 12),
                        itemBuilder: (context, i) => _CoverageCard(
                          profile: _coverage[i],
                          onRemove: () => _confirmRemove(_coverage[i]),
                        ),
                      ),
      ),
    );
  }

  void _showReadFailed(AppLocalizations l10n) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${l10n.myInsurance} · ${l10n.noConnection}'),
          action: SnackBarAction(label: l10n.retry, onPressed: _load),
        ),
      );
  }

  /// The read did not answer. A customer whose policies are saved and on file
  /// must never be told they have none because a GET failed, so the question
  /// is left open with the read one tap away.
  Widget _error(BuildContext context, AppLocalizations l10n) {
    // ListView so pull-to-refresh still works.
    return ListView(
      padding: const EdgeInsets.all(40),
      children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.18),
        const Icon(Icons.cloud_off, size: 56, color: AppColors.error),
        const SizedBox(height: 16),
        Text(
          '${l10n.myInsurance} · ${l10n.noConnection}',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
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
    return ListView(
      padding: const EdgeInsets.all(40),
      children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.18),
        Icon(
          Icons.verified_user_outlined,
          size: 56,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: 16),
        Text(
          l10n.noCoverageYet,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 8),
        Text(
          l10n.youPayNothing,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// Name of a covered service in the reader's own language — [ServiceType]
/// carries only the wire value, which would leave these four words
/// untranslated inside an otherwise Arabic card.
String _serviceLabel(AppLocalizations l10n, ServiceType type) {
  switch (type) {
    case ServiceType.towing:
      return l10n.towTruck;
    case ServiceType.flatTire:
      return l10n.flatTire;
    case ServiceType.fuel:
      return l10n.outOfFuel;
    case ServiceType.jumpStart:
      return l10n.batteryDead;
  }
}

class _CoverageCard extends StatelessWidget {
  final CoverageProfileModel profile;
  final VoidCallback onRemove;

  const _CoverageCard({required this.profile, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final usable = profile.isUsable;
    final services = profile.coveredServices.isEmpty
        ? ServiceType.values.map((s) => _serviceLabel(l10n, s)).join(' · ')
        : profile.coveredServices
            .map((s) => _serviceLabel(l10n, s))
            .join(' · ');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: usable ? colorScheme.outline : AppColors.error,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.verified_user,
                  size: 22,
                  color: usable ? AppColors.primary : AppColors.error,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile.payer.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      profile.vehicle.plateNumber,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, color: AppColors.error),
                tooltip: l10n.removeCoverage,
                onPressed: onRemove,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (profile.policyNumber != null &&
              profile.policyNumber!.trim().isNotEmpty)
            _detail(context, l10n.policyLabel, profile.policyNumber!),
          if (profile.validUntil != null)
            _detail(
              context,
              l10n.validUntil,
              DateFormat('MMM d, yyyy').format(profile.validUntil!.toLocal()),
              highlight: profile.isExpired,
            ),
          _detail(context, l10n.coveredServices, services),
        ],
      ),
    );
  }

  Widget _detail(
    BuildContext context,
    String label,
    String value, {
    bool highlight = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: highlight ? AppColors.error : null,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Add one policy: a payer from the canonical list, one of the customer's cars,
/// and the optional details an insurer asks for on the phone.
class _CoverageFormSheet extends StatefulWidget {
  final List<PayerModel> payers;
  final List<VehicleModel> vehicles;

  const _CoverageFormSheet({required this.payers, required this.vehicles});

  @override
  State<_CoverageFormSheet> createState() => _CoverageFormSheetState();
}

class _CoverageFormSheetState extends State<_CoverageFormSheet> {
  final _policyController = TextEditingController();
  PayerModel? _payer;
  VehicleModel? _vehicle;
  DateTime? _validUntil;
  Set<ServiceType> _coveredServices = {};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final vehicle in widget.vehicles) {
      if (vehicle.isDefault) {
        _vehicle = vehicle;
        break;
      }
    }
    _vehicle ??= widget.vehicles.isEmpty ? null : widget.vehicles.first;
  }

  @override
  void dispose() {
    _policyController.dispose();
    super.dispose();
  }

  Future<void> _pickPayer() async {
    final picked = await PayerPickerSheet.show(
      context,
      payers: widget.payers,
      selected: _payer,
    );
    if (picked == null || !mounted) return;
    setState(() => _payer = picked);
  }

  Future<void> _pickVehicle() async {
    final l10n = AppLocalizations.of(context);
    final picked = await showModalBottomSheet<VehicleModel>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 16),
            Text(
              l10n.myVehicles,
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            ...widget.vehicles.map(
              (vehicle) => ListTile(
                leading: const Icon(Icons.directions_car,
                    color: AppColors.primary),
                title: Text(vehicle.plateNumber),
                subtitle: vehicle.description.isEmpty
                    ? null
                    : Text(vehicle.description),
                trailing: vehicle.id == _vehicle?.id
                    ? const Icon(Icons.check, color: AppColors.primary)
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(vehicle),
              ),
            ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _vehicle = picked);
  }

  Future<void> _pickValidUntil() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _validUntil ?? now.add(const Duration(days: 365)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365 * 10)),
    );
    if (picked == null || !mounted) return;
    setState(() => _validUntil = picked);
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final payer = _payer;
    final vehicle = _vehicle;
    if (_saving || payer == null || vehicle == null) return;

    final policy = _policyController.text.trim();
    setState(() => _saving = true);
    try {
      await context.read<AppState>().apiService.createCoverage(
            payerId: payer.id,
            vehicleId: vehicle.id,
            policyNumber: policy.isEmpty ? null : policy,
            validUntil: _validUntil,
            coveredServices: _coveredServices,
          );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('Error adding coverage: $e');
      if (!mounted) return;
      setState(() => _saving = false);
      // A prospect the owner has not approved yet matches no truck at all, so
      // the customer has to hear that it is the insurer that is waiting — a
      // generic failure would send them straight back into the same picker.
      final pendingPayer =
          e is ApiException && e.errorCode == 'payer_not_active';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            pendingPayer
                ? '${payer.name} · ${l10n.awaitingApprovalTitle}'
                    '\n${l10n.insurerRequested}'
                : e is ApiException
                    ? l10n.error
                    : l10n.noConnection,
          ),
          backgroundColor: pendingPayer ? AppColors.warning : AppColors.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: colorScheme.outline,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                l10n.addInsurance,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),

              // The insurer is PICKED, never typed — a name that does not match
              // the canonical list would match no approved truck at all.
              _pickerRow(
                context,
                icon: Icons.verified_user,
                label: l10n.insuranceProvider,
                value: _payer?.name,
                onTap: _pickPayer,
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: _pickPayer,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(l10n.insurerNotListed),
                ),
              ),
              const SizedBox(height: 8),

              _pickerRow(
                context,
                icon: Icons.directions_car,
                label: l10n.plateNumber,
                value: _vehicle?.plateNumber,
                onTap: _pickVehicle,
              ),
              const SizedBox(height: 12),

              TextField(
                controller: _policyController,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: l10n.policyNumber,
                  helperText: l10n.optionalLabel,
                ),
              ),
              const SizedBox(height: 12),

              _pickerRow(
                context,
                icon: Icons.event,
                label: l10n.validUntil,
                value: _validUntil == null
                    ? null
                    : DateFormat('MMM d, yyyy').format(_validUntil!),
                onTap: _pickValidUntil,
                onClear:
                    _validUntil == null ? null : () => setState(() => _validUntil = null),
              ),
              const SizedBox(height: 20),

              Row(
                children: [
                  Text(
                    l10n.coveredServices,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    l10n.optionalLabel,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              OfferedServicesChecklist(
                selected: _coveredServices,
                onChanged: (value) => setState(() => _coveredServices = value),
              ),
              const SizedBox(height: 8),

              ElevatedButton(
                onPressed: (_saving || _payer == null || _vehicle == null)
                    ? null
                    : _save,
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(l10n.save),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pickerRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String? value,
    required VoidCallback onTap,
    VoidCallback? onClear,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colorScheme.outline),
          ),
          child: Row(
            children: [
              Icon(icon, color: colorScheme.onSurfaceVariant),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 2),
                    Text(
                      value ?? '—',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              if (onClear != null)
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: onClear,
                )
              else
                Icon(Icons.chevron_right, color: colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
