import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/models.dart';
import '../../../shared/providers/providers.dart';

/// Searchable picker over the canonical payer list.
///
/// The customer never types an insurer name into their policy: a typo there
/// would silently stop every approved truck from matching. The only way out of
/// the list is "my insurer isn't listed", which files a prospect the owner has
/// to approve before anybody can pick it — so the request closes the sheet and
/// leaves the list exactly as it was.
class PayerPickerSheet extends StatefulWidget {
  final List<PayerModel> payers;
  final PayerModel? selected;

  const PayerPickerSheet({super.key, required this.payers, this.selected});

  static Future<PayerModel?> show(
    BuildContext context, {
    required List<PayerModel> payers,
    PayerModel? selected,
  }) {
    return showModalBottomSheet<PayerModel>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => PayerPickerSheet(payers: payers, selected: selected),
    );
  }

  @override
  State<PayerPickerSheet> createState() => _PayerPickerSheetState();
}

class _PayerPickerSheetState extends State<PayerPickerSheet> {
  final _searchController = TextEditingController();
  String _query = '';
  bool _requesting = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<PayerModel> get _filtered {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return widget.payers;
    return widget.payers
        .where((p) => p.name.toLowerCase().contains(query))
        .toList();
  }

  Future<void> _requestInsurer() async {
    final l10n = AppLocalizations.of(context);
    final controller =
        TextEditingController(text: _searchController.text.trim());
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.requestInsurer),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: l10n.insuranceProvider),
          onSubmitted: (value) =>
              Navigator.of(dialogContext).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(
              MaterialLocalizations.of(dialogContext).cancelButtonLabel,
            ),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: Text(l10n.send),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty || !mounted) return;

    setState(() => _requesting = true);
    final recorded =
        await context.read<AppState>().apiService.requestPayer(name);
    if (!mounted) return;
    setState(() => _requesting = false);

    if (!recorded) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.error), backgroundColor: AppColors.error),
      );
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(name),
        content: Text(l10n.insurerRequested),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.done),
          ),
        ],
      ),
    );
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final items = _filtered;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: colorScheme.outline,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  l10n.insuranceProvider,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: l10n.insuranceProvider,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          l10n.insurerNotListed,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: items.length,
                      itemBuilder: (context, i) {
                        final payer = items[i];
                        final isSelected = payer.id == widget.selected?.id;
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: colorScheme.surfaceContainerHighest,
                            child: const Icon(
                              Icons.verified_user,
                              color: AppColors.primary,
                              size: 20,
                            ),
                          ),
                          title: Text(payer.name),
                          trailing: isSelected
                              ? const Icon(Icons.check,
                                  color: AppColors.primary)
                              : null,
                          onTap: () => Navigator.of(context).pop(payer),
                        );
                      },
                    ),
            ),
            const Divider(height: 1),
            SafeArea(
              top: false,
              child: ListTile(
                leading: _requesting
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add_business, color: AppColors.primary),
                title: Text(l10n.insurerNotListed),
                subtitle: Text(l10n.requestInsurer),
                onTap: _requesting ? null : _requestInsurer,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
