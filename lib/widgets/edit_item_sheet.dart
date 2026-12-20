import '../services/receipt_text_parser.dart';
import '../l10n/l10n.dart';

import 'package:material_ui/material_ui.dart';

import '../models/bill_models.dart';
import '../services/bill_processor.dart';

/// Bottom sheet for correcting an item's description, quantity or price.
class EditItemSheet extends StatefulWidget {
  final BillItem item;
  final BillItem originalItem; // Original item before any edits
  final String currency;
  final ValueChanged<BillItem> onSave;
  final ValueChanged<BillItem>? onPreview; // New callback for real-time updates

  /// Adding a new item rather than editing a scanned one: empty fields, no
  /// "originally" hints, and "Add item" for the title and button.
  final bool isNew;

  const EditItemSheet({
    super.key,
    required this.item,
    required this.originalItem,
    required this.currency,
    required this.onSave,
    this.onPreview,
    this.isNew = false,
  });

  @override
  State<EditItemSheet> createState() => _EditItemSheetState();
}

class _EditItemSheetState extends State<EditItemSheet> {
  late TextEditingController _descriptionController;
  late TextEditingController _quantityController;
  late TextEditingController _unitPriceController;

  @override
  void initState() {
    super.initState();
    _descriptionController = TextEditingController(
      text: widget.isNew ? '' : widget.originalItem.description,
    );
    _quantityController = TextEditingController(
      text: widget.originalItem.quantity.toString(),
    );
    _unitPriceController = TextEditingController(
      text: widget.isNew
          ? ''
          : (widget.originalItem.unitPrice ??
                    (widget.originalItem.totalPrice /
                        widget.originalItem.quantity))
                .toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _quantityController.dispose();
    _unitPriceController.dispose();
    super.dispose();
  }

  void _previewChanges() {
    if (widget.onPreview != null) {
      final description = _descriptionController.text.trim();
      final quantity = int.tryParse(_number(_quantityController.text)) ?? 0;
      final unitPrice =
          double.tryParse(_number(_unitPriceController.text)) ?? 0.0;
      final totalPrice = quantity * unitPrice; // Calculate total automatically

      // Be more lenient - allow updates even with partial data
      if (description.isNotEmpty && quantity > 0) {
        final previewItem = BillItem(
          id: widget.item.id,
          description: description,
          quantity: quantity,
          unitPrice: unitPrice,
          totalPrice: totalPrice,
          assignedQuantity: widget.item.assignedQuantity,
        );
        widget.onPreview!(previewItem);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        // Dismiss keyboard when tapping outside text fields
        FocusScope.of(context).unfocus();
      },
      child: Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.1),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header with close button
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const SizedBox(width: 48), // Spacer to center the title
                  Text(
                    widget.isNew ? context.l10n.addItem : context.l10n.editItem,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: Colors.black,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                    style: IconButton.styleFrom(
                      backgroundColor: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      foregroundColor: Theme.of(context)
                          .colorScheme
                          .onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // Form fields
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Description
                  Text(
                    context.l10n.itemDescription,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    autofocus: widget.isNew,
                    controller: _descriptionController,
                    decoration: InputDecoration(
                      hintText: context.l10n.itemDescriptionHint,
                      border: const OutlineInputBorder(),
                    ),
                    maxLines: 2,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => _previewChanges(),
                    onSubmitted: (_) => FocusScope.of(context).nextFocus(),
                  ),
                  const SizedBox(height: 20),

                  // Quantity
                  Text(
                    context.l10n.quantity,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _quantityController,
                    decoration: InputDecoration(
                      hintText: context.l10n.quantityHint,
                      border: const OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) {
                      // Use a small delay to ensure the text controllers are updated
                      Future.delayed(const Duration(milliseconds: 10), () {
                        _previewChanges();
                      });
                    },
                    onSubmitted: (_) => FocusScope.of(context).nextFocus(),
                  ),
                  const SizedBox(height: 8),
                  // Original Quantity
                  if (!widget.isNew)
                    Text(
                      context.l10n.originalQuantity(
                        widget.originalItem.quantity,
                      ),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  const SizedBox(height: 20),

                  // Unit Price
                  Text(
                    context.l10n.unitPrice(
                      BillProcessor.currencyLabel(widget.currency),
                    ),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _unitPriceController,
                    decoration: InputDecoration(
                      hintText: context.l10n.unitPriceHint,
                      border: const OutlineInputBorder(),
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.done,
                    onChanged: (_) {
                      // Use a small delay to ensure the text controllers are updated
                      Future.delayed(const Duration(milliseconds: 10), () {
                        _previewChanges();
                      });
                    },
                    onSubmitted: (_) {
                      FocusScope.of(context).unfocus();
                      _saveChanges();
                    },
                  ),
                  const SizedBox(height: 8),
                  // Original Unit Price
                  if (!widget.isNew)
                    Text(
                      context.l10n.originalUnitPrice(
                        BillProcessor.formatCurrency(
                          widget.originalItem.unitPrice ??
                              (widget.originalItem.totalPrice /
                                  widget.originalItem.quantity),
                          widget.currency,
                        ),
                      ),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                ],
              ),

              // Save button (full width)
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saveChanges,
                  icon: const Icon(Icons.check, size: 18),
                  label: Text(
                    widget.isNew
                        ? context.l10n.addItem
                        : context.l10n.saveChanges,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.orange,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _saveChanges() {
    final description = _descriptionController.text.trim();
    final quantity = int.tryParse(_number(_quantityController.text)) ?? 0;
    final unitPrice =
        double.tryParse(_number(_unitPriceController.text)) ?? 0.0;
    final totalPrice = quantity * unitPrice; // Calculate total automatically

    if (description.isEmpty || quantity <= 0 || unitPrice <= 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l10n.invalidFields)));
      return;
    }

    final updatedItem = BillItem(
      id: widget.item.id,
      description: description,
      quantity: quantity,
      unitPrice: unitPrice,
      totalPrice: totalPrice,
      assignedQuantity: widget.item.assignedQuantity,
    );

    widget.onSave(updatedItem);
    Navigator.pop(context);
  }
}

/// Typed numbers with Arabic digits or the Arabic decimal sign (٥٫٥٠), as
/// the iOS number pad gives in Arabic, read as 5.50.
String _number(String text) => ReceiptTextParser.normalizeDigits(text).trim();
