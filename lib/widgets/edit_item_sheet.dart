import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/bill_models.dart';
import '../services/bill_processor.dart';
import '../services/receipt_text_parser.dart';

/// Bottom sheet for adding an item, or correcting a scanned one's name,
/// quantity or price.
///
/// What can be typed is kept within [maxQuantity] and [maxPriceDigits], a
/// problem shows under its own field, the line total shows as you type, and
/// an item far bigger than the rest of the bill is checked once before it
/// goes in.
class EditItemSheet extends StatefulWidget {
  final BillItem item;
  final BillItem originalItem; // Original item before any edits
  final String currency;
  final ValueChanged<BillItem> onSave;

  /// Adding a new item rather than editing a scanned one: empty fields, no
  /// "originally" hints, and "Add item" for the title and button.
  final bool isNew;

  /// The biggest line total among the bill's other items, to tell an item
  /// that is far out of line with them; null or 0 when there are none.
  final double? biggestOtherItem;

  const EditItemSheet({
    super.key,
    required this.item,
    required this.originalItem,
    required this.currency,
    required this.onSave,
    this.isNew = false,
    this.biggestOtherItem,
  });

  static const maxQuantity = 999;
  static const maxPriceDigits = 9;

  /// An item over this many times the biggest other item is checked.
  static const bigItemFactor = 10;

  /// Whether [total] is big enough to ask about before adding it: over
  /// [bigItemFactor] times the biggest other item, or, on an empty bill,
  /// over 100,000 (10,000,000 where amounts have no decimals, like yen or
  /// rupiah). Never for small amounts, so a coffee then a meal isn't asked.
  static bool isUnusuallyBig(
    double total, {
    required double? biggestOther,
    required String currency,
  }) {
    final wholeOnly = BillProcessor.decimalsFor(currency) == 0;
    final floor = wholeOnly ? 100000.0 : 1000.0;
    if (total < floor) return false;
    if (biggestOther != null && biggestOther > 0) {
      return total > biggestOther * bigItemFactor;
    }
    return total > (wholeOnly ? 10000000 : 100000);
  }

  @override
  State<EditItemSheet> createState() => _EditItemSheetState();
}

class _EditItemSheetState extends State<EditItemSheet> {
  late final TextEditingController _descriptionController;
  late final TextEditingController _quantityController;
  late final TextEditingController _unitPriceController;
  final _descriptionFocus = FocusNode();
  final _quantityFocus = FocusNode();
  final _priceFocus = FocusNode();

  /// Add was tapped: show every problem, including empty fields.
  bool _tried = false;

  /// A keystroke was refused for being over a limit.
  bool _hitLimit = false;

  /// The big-item check is showing.
  bool _checking = false;

  late final int _decimals = BillProcessor.decimalsFor(widget.currency);

  @override
  void initState() {
    super.initState();
    _descriptionController = TextEditingController(
      text: widget.isNew ? '' : widget.item.description,
    );
    _quantityController = TextEditingController(
      text: widget.item.quantity.toString(),
    );
    _unitPriceController = TextEditingController(
      text: widget.isNew ? '' : _unitPriceNow.toStringAsFixed(_decimals),
    );
  }

  /// The unit price before this edit, as exact as the item's total: 26.32
  /// for 3 is 8.7733 each, though the field shows 8.77.
  double get _unitPriceNow => widget.item.totalPrice / widget.item.quantity;

  double get _originalUnitPrice =>
      widget.originalItem.unitPrice ??
      (widget.originalItem.totalPrice / widget.originalItem.quantity);

  @override
  void dispose() {
    _descriptionController.dispose();
    _quantityController.dispose();
    _unitPriceController.dispose();
    _descriptionFocus.dispose();
    _quantityFocus.dispose();
    _priceFocus.dispose();
    super.dispose();
  }

  String get _description => _descriptionController.text.trim();
  int? get _quantity => parseQuantity(_quantityController.text);
  double? get _price => parsePrice(_unitPriceController.text);

  String? get _descriptionError =>
      _tried && _description.isEmpty ? context.l10n.needItemName : null;

  String? get _quantityError {
    final text = _quantityController.text.trim();
    if (text.isEmpty && !_tried) return null;
    final q = _quantity;
    return q == null || q < 1 || q > EditItemSheet.maxQuantity
        ? context.l10n.quantityRange(EditItemSheet.maxQuantity)
        : null;
  }

  String? get _priceError {
    final text = _unitPriceController.text.trim();
    if (text.isEmpty && !_tried) return null;
    final p = _price;
    return p == null || p <= 0 ? context.l10n.needPrice : null;
  }

  bool get _valid =>
      _description.isNotEmpty &&
      (_quantity ?? 0) >= 1 &&
      (_quantity ?? 0) <= EditItemSheet.maxQuantity &&
      (_price ?? 0) > 0;

  BillItem? get _built {
    if (!_valid) return null;
    final quantity = _quantity!;
    // An untouched price stays exact, so fixing a name or a quantity
    // doesn't move the item's total by a cent.
    final untouched =
        !widget.isNew &&
        _unitPriceController.text == _unitPriceNow.toStringAsFixed(_decimals);
    final price = untouched ? _unitPriceNow : _price!;
    final total = quantity == widget.item.quantity && untouched
        ? widget.item.totalPrice
        : double.parse((quantity * price).toStringAsFixed(_decimals));
    return BillItem(
      id: widget.item.id,
      description: _description,
      quantity: quantity,
      unitPrice: untouched ? widget.item.unitPrice ?? price : price,
      totalPrice: total,
      assignedQuantity: widget.item.assignedQuantity,
    );
  }

  void _changed() {
    setState(() {
      _hitLimit = false;
      _checking = false;
    });
  }

  void _overLimit() {
    if (!_hitLimit) setState(() => _hitLimit = true);
    HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final hintStyle = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: colors.onSurfaceVariant, fontStyle: FontStyle.italic);
    final item = _built;
    return GestureDetector(
      onTap: () {
        // Dismiss keyboard when tapping outside text fields
        FocusScope.of(context).unfocus();
      },
      child: Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: colors.surface,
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
                    widget.isNew ? l10n.addItem : l10n.editItem,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: Colors.black,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                    style: IconButton.styleFrom(
                      backgroundColor: colors.surfaceContainerHighest,
                      foregroundColor: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              Text(l10n.itemDescription, style: _labelStyle(context)),
              const SizedBox(height: 8),
              TextField(
                autofocus: widget.isNew,
                focusNode: _descriptionFocus,
                controller: _descriptionController,
                decoration: InputDecoration(
                  hintText: l10n.itemDescriptionHint,
                  border: const OutlineInputBorder(),
                  errorText: _descriptionError,
                ),
                maxLines: 2,
                minLines: 1,
                maxLength: 80,
                buildCounter: _noCounter,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                onChanged: (_) => _changed(),
                onSubmitted: (_) => _quantityFocus.requestFocus(),
              ),
              const SizedBox(height: 16),

              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 34,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.quantity, style: _labelStyle(context)),
                        const SizedBox(height: 8),
                        TextField(
                          focusNode: _quantityFocus,
                          controller: _quantityController,
                          decoration: InputDecoration(
                            border: const OutlineInputBorder(),
                            errorText: _quantityError,
                            errorMaxLines: 2,
                          ),
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            QuantityInputFormatter(onRefused: _overLimit),
                          ],
                          textInputAction: TextInputAction.next,
                          onChanged: (_) => _changed(),
                          onSubmitted: (_) => _priceFocus.requestFocus(),
                        ),
                        if (!widget.isNew) ...[
                          const SizedBox(height: 6),
                          Text(
                            l10n.originalQuantity(widget.originalItem.quantity),
                            style: hintStyle,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 66,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.unitPrice, style: _labelStyle(context)),
                        const SizedBox(height: 8),
                        TextField(
                          focusNode: _priceFocus,
                          controller: _unitPriceController,
                          decoration: InputDecoration(
                            hintText: l10n.unitPriceHint,
                            border: const OutlineInputBorder(),
                            errorText: _priceError,
                          ),
                          keyboardType: TextInputType.numberWithOptions(
                            decimal: _decimals > 0,
                          ),
                          inputFormatters: [
                            PriceInputFormatter(
                              decimals: _decimals,
                              onRefused: _overLimit,
                            ),
                          ],
                          textInputAction: TextInputAction.done,
                          onChanged: (_) => _changed(),
                          onSubmitted: (_) => _save(),
                        ),
                        if (!widget.isNew) ...[
                          const SizedBox(height: 6),
                          Text(
                            l10n.originalUnitPrice(
                              BillProcessor.formatCurrency(
                                _originalUnitPrice,
                                widget.currency,
                              ),
                            ),
                            style: hintStyle,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (_hitLimit) ...[
                const SizedBox(height: 6),
                Text(
                  l10n.itemLimits(
                    EditItemSheet.maxQuantity,
                    EditItemSheet.maxPriceDigits,
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],

              if (item != null) ...[
                const SizedBox(height: 14),
                _LineTotal(item: item, currency: widget.currency),
              ],

              const SizedBox(height: 18),
              if (_checking && item != null)
                _BigItemCheck(
                  total: BillProcessor.formatCurrency(
                    item.totalPrice,
                    widget.currency,
                  ),
                  comparedWithOthers: (widget.biggestOtherItem ?? 0) > 0,
                  confirmLabel: widget.isNew ? l10n.addIt : l10n.saveIt,
                  onFix: () {
                    setState(() => _checking = false);
                    _priceFocus.requestFocus();
                  },
                  onConfirm: () => _save(confirmed: true),
                )
              else
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.check, size: 18),
                    label: Text(widget.isNew ? l10n.addItem : l10n.saveChanges),
                    style: FilledButton.styleFrom(
                      // Dim until everything is valid; a tap still shows
                      // what's missing.
                      backgroundColor: _valid
                          ? Colors.orange
                          : Colors.orange.withValues(alpha: 0.35),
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

  TextStyle? _labelStyle(BuildContext context) =>
      Theme.of(context).textTheme.titleMedium;

  void _save({bool confirmed = false}) {
    final item = _built;
    if (item == null) {
      setState(() => _tried = true);
      HapticFeedback.mediumImpact();
      if (_description.isEmpty) {
        _descriptionFocus.requestFocus();
      } else if (_quantityError != null) {
        _quantityFocus.requestFocus();
      } else {
        _priceFocus.requestFocus();
      }
      return;
    }
    if (!confirmed &&
        EditItemSheet.isUnusuallyBig(
          item.totalPrice,
          biggestOther: widget.biggestOtherItem,
          currency: widget.currency,
        )) {
      FocusScope.of(context).unfocus();
      HapticFeedback.mediumImpact();
      setState(() => _checking = true);
      return;
    }
    widget.onSave(item);
    Navigator.pop(context);
  }
}

Widget? _noCounter(
  BuildContext context, {
  required int currentLength,
  required bool isFocused,
  required int? maxLength,
}) => null;

/// "2 × 5.50" and the line's total, under the fields.
class _LineTotal extends StatelessWidget {
  const _LineTotal({required this.item, required this.currency});

  final BillItem item;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.quantityTimesPrice(
                item.quantity,
                BillProcessor.formatCurrency(item.unitPrice, currency),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 10),
          // A huge total shrinks to fit rather than pushing the line out.
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.5,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                BillProcessor.formatCurrency(item.totalPrice, currency),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "125,000.00 for one item: is that right?", with Fix it and Add it.
class _BigItemCheck extends StatelessWidget {
  const _BigItemCheck({
    required this.total,
    required this.comparedWithOthers,
    required this.confirmLabel,
    required this.onFix,
    required this.onConfirm,
  });

  final String total;
  final bool comparedWithOthers;
  final String confirmLabel;
  final VoidCallback onFix;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF7E8),
            border: Border.all(color: const Color(0xFFF5D9A8)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: total,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Colors.black,
                  ),
                ),
                TextSpan(
                  text:
                      ' ${comparedWithOthers ? l10n.bigItemCheckOthers(EditItemSheet.bigItemFactor) : l10n.bigItemCheck}',
                ),
              ],
            ),
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.4,
              color: Color(0xFF5B3B06),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: onFix,
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(l10n.fixIt),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: onConfirm,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(confirmLabel),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A typed quantity, with Arabic digits read as 0–9; null if it isn't a
/// whole number.
int? parseQuantity(String text) {
  final t = ReceiptTextParser.normalizeDigits(text).trim();
  return RegExp(r'^\d{1,9}$').hasMatch(t) ? int.parse(t) : null;
}

/// A typed price: digits with at most one decimal mark, "." or "," (or the
/// Arabic ٫), so "5,50" and "٥٫٥٠" are 5.50. Null for anything else,
/// including "1e9", "NaN", "Infinity", "-5" and "1,234.50".
double? parsePrice(String text) {
  final t = ReceiptTextParser.normalizeDigits(text).trim();
  final m = RegExp(r'^(\d*)(?:[.,](\d*))?$').firstMatch(t);
  if (m == null) return null;
  final whole = m.group(1)!;
  final frac = m.group(2) ?? '';
  if (whole.isEmpty && frac.isEmpty) return null;
  return double.parse(
    '${whole.isEmpty ? '0' : whole}.${frac.isEmpty ? '0' : frac}',
  );
}

/// Lets through only digits, at most [EditItemSheet.maxQuantity] (3 digits).
class QuantityInputFormatter extends TextInputFormatter {
  QuantityInputFormatter({this.onRefused});

  final VoidCallback? onRefused;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final t = ReceiptTextParser.normalizeDigits(newValue.text).trim();
    if (t.isEmpty) return newValue;
    if (!RegExp(r'^\d+$').hasMatch(t)) return oldValue;
    if (t.length > EditItemSheet.maxQuantity.toString().length ||
        int.parse(t) > EditItemSheet.maxQuantity) {
      onRefused?.call();
      return oldValue;
    }
    return newValue;
  }
}

/// Lets through only a price: digits, one decimal mark ("." "," or "٫")
/// followed by at most [decimals] digits, and at most
/// [EditItemSheet.maxPriceDigits] digits before it. Anything else, typed or
/// pasted, leaves the field as it was.
class PriceInputFormatter extends TextInputFormatter {
  PriceInputFormatter({required this.decimals, this.onRefused});

  final int decimals;
  final VoidCallback? onRefused;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final t = ReceiptTextParser.normalizeDigits(newValue.text).trim();
    if (t.isEmpty) return newValue;
    final m = RegExp(r'^(\d*)(?:([.,])(\d*))?$').firstMatch(t);
    if (m == null) return oldValue;
    final whole = m.group(1)!;
    final hasMark = m.group(2) != null;
    final frac = m.group(3) ?? '';
    if (hasMark && decimals == 0) return oldValue;
    if (whole.length > EditItemSheet.maxPriceDigits || frac.length > decimals) {
      onRefused?.call();
      return oldValue;
    }
    return newValue;
  }
}
