import 'package:flutter/material.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/models.dart';

/// Screen for entering vehicle and problem details.
class RequestDetailsScreen extends StatefulWidget {
  final LocationModel pickupLocation;
  
  const RequestDetailsScreen({
    super.key,
    required this.pickupLocation,
  });

  @override
  State<RequestDetailsScreen> createState() => _RequestDetailsScreenState();
}

class _RequestDetailsScreenState extends State<RequestDetailsScreen> {
  final _vehicleController = TextEditingController();
  final _problemController = TextEditingController();
  String? _selectedVehicleType;

  List<Map<String, dynamic>> _getVehicleTypes(AppLocalizations l10n) => [
    {'icon': '🚗', 'label': l10n.sedan},
    {'icon': '🚙', 'label': l10n.suv},
    {'icon': '🚐', 'label': l10n.van},
    {'icon': '🏎️', 'label': l10n.sportsCar},
    {'icon': '🛻', 'label': l10n.pickupTruck},
    {'icon': '🏍️', 'label': l10n.motorcycle},
  ];

  List<String> _getCommonProblems(AppLocalizations l10n) => [
    l10n.flatTire,
    l10n.engineWontStart,
    l10n.accident,
    l10n.outOfFuel,
    l10n.batteryDead,
    l10n.lockedOut,
    l10n.overheated,
    l10n.other,
  ];

  @override
  void dispose() {
    _vehicleController.dispose();
    _problemController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final vehicleTypes = _getVehicleTypes(l10n);
    final commonProblems = _getCommonProblems(l10n);
    
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          l10n.requestDetails,
          style: const TextStyle(
            fontFamily: 'Outfit',
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Location summary
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.accent.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: const BoxDecoration(
                      color: AppColors.accent,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.location_on,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.pickupLocation,
                          style: const TextStyle(
                            fontFamily: 'Outfit',
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.pickupLocation.latitude.toStringAsFixed(4)}, ${widget.pickupLocation.longitude.toStringAsFixed(4)}',
                          style: const TextStyle(
                            fontFamily: 'Outfit',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit, color: AppColors.accent),
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: l10n.changeLocation,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 32),

            // Vehicle type selection
            Text(
              l10n.whatTypeOfVehicle,
              style: const TextStyle(
                fontFamily: 'Outfit',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: vehicleTypes.map((type) {
                final isSelected = _selectedVehicleType == type['label'];
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedVehicleType = type['label'];
                      if (_vehicleController.text.isEmpty) {
                        _vehicleController.text = type['label'];
                      }
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: isSelected 
                          ? AppColors.accent.withValues(alpha: 0.1)
                          : AppColors.surfaceVariant,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected ? AppColors.accent : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(type['icon'], style: const TextStyle(fontSize: 20)),
                        const SizedBox(width: 8),
                        Text(
                          type['label'],
                          style: TextStyle(
                            fontFamily: 'Outfit',
                            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                            color: isSelected ? AppColors.accent : AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: 24),

            // Vehicle description
            TextField(
              controller: _vehicleController,
              decoration: InputDecoration(
                labelText: l10n.vehicleDescription,
                hintText: 'e.g., White Toyota Camry 2020',
                prefixIcon: const Icon(Icons.directions_car),
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: AppColors.accent, width: 2),
                ),
              ),
            ),

            const SizedBox(height: 32),

            // Problem selection
            Text(
              l10n.whatsTheProblem,
              style: const TextStyle(
                fontFamily: 'Outfit',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: commonProblems.map((problem) {
                final isSelected = _problemController.text == problem;
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _problemController.text = problem;
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: isSelected 
                          ? AppColors.warning.withValues(alpha: 0.1)
                          : AppColors.surfaceVariant,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isSelected ? AppColors.warning : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: Text(
                      problem,
                      style: TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: 14,
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                        color: isSelected ? AppColors.warning : AppColors.textPrimary,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: 16),

            // Additional details
            TextField(
              controller: _problemController,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: l10n.additionalDetails,
                hintText: '...',
                prefixIcon: const Padding(
                  padding: EdgeInsets.only(bottom: 48),
                  child: Icon(Icons.description),
                ),
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: AppColors.accent, width: 2),
                ),
              ),
            ),

            const SizedBox(height: 32),

            // Submit button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _submitRequest,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.local_shipping),
                    const SizedBox(width: 12),
                    Text(
                      l10n.requestTowingNow,
                      style: const TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Quick submit option
            Center(
              child: TextButton(
                onPressed: _submitRequest,
                child: Text(
                  l10n.skipDetails,
                  style: const TextStyle(
                    fontFamily: 'Outfit',
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  void _submitRequest() {
    Navigator.of(context).pop(RequestDetails(
      vehicleDescription: _vehicleController.text.isNotEmpty 
          ? _vehicleController.text 
          : _selectedVehicleType,
      problemDescription: _problemController.text.isNotEmpty 
          ? _problemController.text 
          : null,
    ));
  }
}

/// Data class to hold request details
class RequestDetails {
  final String? vehicleDescription;
  final String? problemDescription;

  RequestDetails({
    this.vehicleDescription,
    this.problemDescription,
  });
}
