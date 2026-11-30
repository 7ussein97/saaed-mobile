import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/services/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/models.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/widgets/widgets.dart';

/// A list read that answers honestly. [ApiService] folds a dropped connection,
/// a 401 and a 500 into the same empty list, so a screen that calls it would
/// show the driver an empty insurer checklist and no sign that anything went
/// wrong. The GET is made here instead: null means the read failed, and a list
/// is the backend's own answer.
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

/// Lets an authenticated provider edit their service radius, vehicle type,
/// vehicle plate, and display name at any time — not just at registration.
class ProviderSettingsScreen extends StatefulWidget {
  const ProviderSettingsScreen({super.key});

  @override
  State<ProviderSettingsScreen> createState() => _ProviderSettingsScreenState();
}

class _ProviderSettingsScreenState extends State<ProviderSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _plateController;
  late double _radius;
  late VehicleType _vehicleType;
  late Set<ServiceType> _offered;
  late Set<int> _acceptedPayers;
  List<PayerModel> _payers = [];
  bool _loadingPayers = true;

  /// The payer list did not answer. An empty checklist is then not a fact
  /// about which insurers exist, and the empty selection under it is not a
  /// choice the driver made.
  bool _payersFailed = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final provider = context.read<ProviderState>().currentProvider;
    _nameController = TextEditingController(text: provider?.name ?? '');
    _plateController = TextEditingController(text: provider?.vehiclePlate ?? '');
    _radius = provider?.serviceRadiusKm ?? 20;
    _vehicleType = provider?.vehicleType ?? VehicleType.flatbed;
    // Default a brand-new provider to offering everything.
    _offered = (provider?.offeredServices.isNotEmpty ?? false)
        ? Set<ServiceType>.from(provider!.offeredServices)
        : ServiceType.values.toSet();
    // The opposite default: approvals are granted, so nothing is pre-ticked.
    _acceptedPayers = Set<int>.from(provider?.acceptedPayers ?? const <int>{});
    _loadPayers();
  }

  /// The canonical payer list both sides pick from. A fetch that fails is said
  /// out loud and never touches [_acceptedPayers], so saving cannot silently
  /// drop approvals the provider already has.
  Future<void> _loadPayers() async {
    final payers = await _readList(
      Uri.parse(ApiConstants.payers),
      context.read<AppState>().apiService.authToken,
      PayerModel.fromJson,
    );
    if (!mounted) return;
    setState(() {
      if (payers != null) _payers = payers;
      _payersFailed = payers == null;
      _loadingPayers = false;
    });
  }

  void _retryPayers() {
    setState(() {
      _loadingPayers = true;
      _payersFailed = false;
    });
    _loadPayers();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _plateController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    final state = context.read<ProviderState>();
    final l10n = AppLocalizations.of(context);

    final ok = await state.updateProfile(
      serviceRadiusKm: _radius,
      vehicleType: _vehicleTypeApiValue(_vehicleType),
      vehiclePlate: _plateController.text.trim(),
      name: _nameController.text.trim(),
      offeredServices: _offered.map((s) => s.apiValue).toList(),
      // The insurer list never arrived, so the empty checklist on screen is
      // not a selection: send nothing for the field and leave the approvals
      // the provider already has exactly where they are. An empty set IS a
      // real choice — it takes him out of all insurance work — and that is
      // only ever his to make against a list he could actually see.
      acceptedPayers: _payersFailed ? null : _acceptedPayers,
    );

    if (!mounted) return;
    setState(() => _isSaving = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? l10n.profileUpdated : l10n.profileUpdateFailed),
        backgroundColor: ok ? AppColors.success : AppColors.error,
      ),
    );

    if (ok) Navigator.of(context).pop();
  }

  String _vehicleTypeApiValue(VehicleType type) {
    switch (type) {
      case VehicleType.flatbed:
        return 'Flatbed';
      case VehicleType.towTruck:
        return 'TowTruck';
      case VehicleType.crane:
        return 'Crane';
      case VehicleType.recovery:
        return 'Recovery';
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(l10n.settings),
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,
        actions: const [LanguageSwitcherAction()],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(l10n.providerSetup,
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(l10n.providerSetupDesc,
                  style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 12),
              _buildVerificationBadge(context),
              if (!(context.watch<ProviderState>().currentProvider?.isVerified ??
                  false)) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.awaitingApprovalMessage,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
              const SizedBox(height: 24),

              // Offered services (the core of provider setup).
              Text(l10n.offeredServices.toUpperCase(),
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              OfferedServicesChecklist(
                selected: _offered,
                onChanged: (s) => setState(() => _offered = s),
              ),
              const SizedBox(height: 20),

              // Insurers who have approved this truck as a vendor. Nothing
              // ticked means cash jobs only — the checklist says so itself.
              Text(l10n.approvedInsurers.toUpperCase(),
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(
                l10n.approvedInsurersHint,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 12),
              if (_loadingPayers)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              else if (_payersFailed)
                _buildPayersUnavailable(context, l10n)
              else
                ApprovedPayersChecklist(
                  payers: _payers,
                  selected: _acceptedPayers,
                  onChanged: (s) => setState(() => _acceptedPayers = s),
                ),
              const SizedBox(height: 20),

              // Name
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: l10n.fullName,
                  prefixIcon: const Icon(Icons.person),
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? l10n.pleaseEnterName : null,
              ),
              const SizedBox(height: 20),

              // Vehicle type
              Text(l10n.vehicleType,
                  style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: VehicleType.values.map((t) {
                  final selected = _vehicleType == t;
                  return ChoiceChip(
                    label: Text('${t.icon} ${t.labelFor(l10n)}'),
                    selected: selected,
                    onSelected: (_) => setState(() => _vehicleType = t),
                  );
                }).toList(),
              ),
              const SizedBox(height: 20),

              // Plate
              TextFormField(
                controller: _plateController,
                decoration: InputDecoration(
                  labelText: l10n.vehiclePlate,
                  hintText: '1234 A',
                  prefixIcon: const Icon(Icons.confirmation_number),
                  filled: true,
                  fillColor: Theme.of(context).colorScheme.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? l10n.pleaseEnterPlate : null,
              ),
              const SizedBox(height: 24),

              // Service radius slider
              Row(
                children: [
                  Expanded(
                    child: Text(l10n.serviceRadius,
                        style: Theme.of(context).textTheme.titleSmall),
                  ),
                  Text(
                    '${_radius.round()} ${l10n.km}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.accent,
                    ),
                  ),
                ],
              ),
              Slider(
                value: _radius,
                min: 5,
                max: 100,
                divisions: 19,
                label: '${_radius.round()} ${l10n.km}',
                activeColor: AppColors.accent,
                onChanged: (v) => setState(() => _radius = v),
              ),

              const SizedBox(height: 32),
              SizedBox(
                height: 56,
                child: ElevatedButton.icon(
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.save),
                  label: Text(l10n.saveChanges),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: _isSaving ? null : _save,
                ),
              ),

              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 16),

              // Theme (applies instantly, persisted across launches)
              Text(l10n.theme, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 12),
              Consumer<ThemeProvider>(
                builder: (context, themeProvider, _) =>
                    SegmentedButton<ThemeMode>(
                  segments: [
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text(l10n.themeSystem),
                      icon: const Icon(Icons.brightness_auto),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text(l10n.themeLight),
                      icon: const Icon(Icons.light_mode),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      label: Text(l10n.themeDark),
                      icon: const Icon(Icons.dark_mode),
                    ),
                  ],
                  selected: {themeProvider.mode},
                  onSelectionChanged: (selection) =>
                      themeProvider.setMode(selection.first),
                ),
              ),

              const SizedBox(height: 24),

              // Logout
              SizedBox(
                height: 56,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.logout, color: AppColors.error),
                  label: Text(l10n.logout,
                      style: const TextStyle(color: AppColors.error)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppColors.error),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: _logout,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The insurer list did not load. An empty checklist here reads as "no
  /// insurer works with this app", which would quietly talk a driver out of
  /// every covered job, so the failure is shown with the read one tap away.
  Widget _buildPayersUnavailable(BuildContext context, AppLocalizations l10n) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsetsDirectional.fromSTEB(14, 4, 4, 4),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off, size: 18, color: AppColors.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${l10n.approvedInsurers} · ${l10n.noConnection}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          TextButton(
            onPressed: _retryPayers,
            child: Text(l10n.retry),
          ),
        ],
      ),
    );
  }

  Widget _buildVerificationBadge(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isVerified =
        context.watch<ProviderState>().currentProvider?.isVerified ?? false;
    final color = isVerified
        ? AppColors.success
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isVerified ? Icons.verified : Icons.hourglass_top,
              size: 16,
              color: color,
            ),
            const SizedBox(width: 6),
            Text(
              isVerified ? l10n.verified : l10n.verificationPending,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _logout() async {
    await context.read<AuthService>().logout();
    if (!mounted) return;
    // AuthGate rebuilds to the login screen once isLoggedIn is false — just
    // unwind back to it.
    Navigator.of(context).popUntil((route) => route.isFirst);
  }
}
