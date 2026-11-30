import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/services/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/providers/providers.dart';
import '../../../shared/widgets/language_switcher.dart';
import 'provider_home_screen.dart';

/// "Complete your provider profile" screen. The phone is already verified at
/// login (the backend takes it from the JWT), so this only collects vehicle
/// details and creates the profile.
class ProviderRegistrationScreen extends StatefulWidget {
  const ProviderRegistrationScreen({super.key});

  @override
  State<ProviderRegistrationScreen> createState() => _ProviderRegistrationScreenState();
}

class _ProviderRegistrationScreenState extends State<ProviderRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  late final TextEditingController _phoneController;
  final _plateController = TextEditingController();
  final _radiusController = TextEditingController(text: '20');

  String _selectedVehicleType = 'Flatbed';
  bool _isLoading = false;
  String? _errorMessage;

  final List<String> _vehicleTypes = ['Flatbed', 'TowTruck', 'Crane', 'Recovery'];

  @override
  void initState() {
    super.initState();
    // Phone comes from the logged-in identity.
    final auth = context.read<AuthService>();
    _phoneController = TextEditingController(text: auth.phone ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _plateController.dispose();
    _radiusController.dispose();
    super.dispose();
  }

  Future<void> _handleRegistration() async {
    if (!_formKey.currentState!.validate()) return;

    final l10n = AppLocalizations.of(context);
    final appState = context.read<AppState>();
    final auth = context.read<AuthService>();
    final location = appState.currentLocation;

    if (location == null) {
      setState(() {
        _errorMessage = l10n.unableToGetLocation;
      });
      return;
    }

    final phone = _phoneController.text.trim();

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // Create the provider profile (backend returns a fresh JWT with providerId).
      final provider = await appState.apiService.createProvider(
        name: _nameController.text.trim(),
        phoneNumber: phone,
        vehicleType: _selectedVehicleType,
        vehiclePlate: _plateController.text.trim(),
        latitude: location.latitude,
        longitude: location.longitude,
        serviceRadiusKm: double.tryParse(_radiusController.text) ?? 20.0,
      );

      // Persist the new token + remember the provider role.
      await auth.completeRegistration(provider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                '${l10n.welcomeRegistered}\n${l10n.registrationPendingApproval}'),
            backgroundColor: AppColors.success,
            duration: const Duration(seconds: 6),
          ),
        );

        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (context) =>
                ProviderHomeScreen(providerId: auth.providerId),
          ),
        );
      }
    } catch (e) {
      // Never surface the exception itself: it folds in the backend body, which
      // can be a whole ProblemDetails blob (traceId + validation map).
      debugPrint('Error registering provider: $e');
      if (!mounted) return;
      setState(() {
        _errorMessage =
            e is ApiException ? l10n.registrationFailed : l10n.noConnection;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: colorScheme.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: colorScheme.onSurface),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          l10n.registerYourService,
          style: TextStyle(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: const [LanguageSwitcherAction()],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.primary, AppColors.primaryDark],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.local_shipping,
                        size: 32,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.joinSaaed,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            l10n.registerAndReceiveJobs,
                            style: const TextStyle(
                              fontSize: 13,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 32),

              // Error message
              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: AppColors.error),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(color: AppColors.error),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],

              // Personal Information Section
              _buildSectionTitle(l10n.personalInfo),
              const SizedBox(height: 16),

              // Name field
              _buildTextField(
                controller: _nameController,
                label: l10n.fullName,
                hint: l10n.enterFullName,
                icon: Icons.person,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return l10n.pleaseEnterName;
                  }
                  return null;
                },
              ),

              const SizedBox(height: 16),

              // Phone field — verified identity, taken from the JWT (read-only)
              _buildTextField(
                controller: _phoneController,
                label: l10n.phoneNumber,
                hint: '+968 XXXX XXXX',
                icon: Icons.phone,
                keyboardType: TextInputType.phone,
                readOnly: true,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return l10n.pleaseEnterPhone;
                  }
                  return null;
                },
              ),

              const SizedBox(height: 32),

              // Vehicle Information Section
              _buildSectionTitle(l10n.vehicleInfo),
              const SizedBox(height: 16),

              // Vehicle type dropdown
              Container(
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colorScheme.outline),
                ),
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedVehicleType,
                  decoration: InputDecoration(
                    labelText: l10n.vehicleType,
                    prefixIcon: const Icon(Icons.local_shipping),
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                  ),
                  items: _vehicleTypes.map((type) {
                    return DropdownMenuItem(
                      value: type,
                      child: Text(_getVehicleDisplayName(l10n, type)),
                    );
                  }).toList(),
                  onChanged: (value) {
                    setState(() {
                      _selectedVehicleType = value!;
                    });
                  },
                ),
              ),

              const SizedBox(height: 16),

              // Vehicle plate field
              _buildTextField(
                controller: _plateController,
                label: l10n.vehiclePlate,
                hint: '1234 A',
                icon: Icons.confirmation_number,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return l10n.pleaseEnterPlate;
                  }
                  return null;
                },
              ),

              const SizedBox(height: 16),

              // Service radius field
              _buildTextField(
                controller: _radiusController,
                label: l10n.serviceRadius,
                hint: '20',
                icon: Icons.radar,
                keyboardType: TextInputType.number,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return l10n.pleaseEnterRadius;
                  }
                  final radius = double.tryParse(value);
                  if (radius == null || radius <= 0) {
                    return l10n.pleaseEnterValidRadius;
                  }
                  return null;
                },
              ),

              const SizedBox(height: 32),

              // Location info
              Consumer<AppState>(
                builder: (context, appState, _) {
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.info.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.location_on, color: AppColors.info),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.yourCurrentLocation,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.info,
                                ),
                              ),
                              Text(
                                appState.currentLocation != null
                                    ? '${appState.currentLocation!.latitude.toStringAsFixed(4)}, ${appState.currentLocation!.longitude.toStringAsFixed(4)}'
                                    // "Getting location..." is only honest
                                    // while an attempt is in flight. A refused
                                    // permission never resolves, so repeating
                                    // it would leave the applicant waiting on
                                    // a fix that is never coming.
                                    : appState.isLoading
                                        ? l10n.gettingLocation
                                        : appState.locationPermissionDenied
                                            ? l10n.locationPermissionMessage
                                            : appState.lastLocationError != null
                                                ? l10n.unableToGetLocation
                                                : l10n.gettingLocation,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.info.withValues(alpha: 0.8),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.refresh, color: AppColors.info),
                          onPressed: () => appState.refreshLocation(),
                        ),
                      ],
                    ),
                  );
                },
              ),

              const SizedBox(height: 32),

              // Register button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _handleRegistration,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          l10n.register,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),

              const SizedBox(height: 16),

              // Terms text
              Center(
                child: Text(
                  l10n.termsRegistration,
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),

              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: Theme.of(context).colorScheme.onSurface,
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
    bool readOnly = false,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      validator: validator,
      readOnly: readOnly,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon),
        suffixIcon: readOnly
            ? const Icon(Icons.lock_outline, size: 18)
            : null,
        filled: true,
        fillColor: readOnly
            ? colorScheme.surfaceContainerHighest
            : colorScheme.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: colorScheme.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.accent, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.error),
        ),
      ),
    );
  }

  String _getVehicleDisplayName(AppLocalizations l10n, String type) {
    switch (type) {
      case 'Flatbed':
        return '🚛 ${l10n.flatbed}';
      case 'TowTruck':
        return '🚗 ${l10n.towTruck}';
      case 'Crane':
        return '🏗️ ${l10n.crane}';
      case 'Recovery':
        return '🔧 ${l10n.recovery}';
      default:
        return type;
    }
  }
}
