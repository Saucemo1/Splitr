import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../models/bill_models.dart';
import '../services/bill_processor.dart';
import '../services/receipt_text_parser.dart';
import '../ui/text_size.dart';

/// A line of the bill open for writing over: its name, quantity and price
/// each, right on the receipt. Also how a new item is typed in.
///
/// What can be typed is kept within [maxQuantity] and [maxPriceDigits], a
/// problem shows under its own field, the line total shows as you type, and
/// an item far bigger than the rest of the bill is checked once before it
/// goes in.
class ItemEditor extends StatefulWidget {
  final BillItem item;
  final BillItem originalItem; // Original item before any edits
  final String currency;
  final ValueChanged<BillItem> onSave;
  final VoidCallback onCancel;

  /// Adding a new item rather than editing a scanned one: empty fields and
  /// no "Was …" line.
  final bool isNew;

  /// The biggest line total among the bill's other items, to tell an item
  /// that is far out of line with them; null or 0 when there are none.
  final double? biggestOtherItem;

  const ItemEditor({
    super.key,
    required this.item,
    required this.originalItem,
    required this.currency,
    required this.onSave,
    required this.onCancel,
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
  State<ItemEditor> createState() => ItemEditorState();
}

class ItemEditorState extends State<ItemEditor> {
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

  /// Nothing has been typed, for a new item.
  bool get isBlank =>
      _description.isEmpty && _unitPriceController.text.trim().isEmpty;

  /// Saves the line, or shows what's wrong with it and returns false.
  bool save() => _save();

  void _step(int by) {
    final quantity = ((_quantity ?? 1) + by).clamp(1, ItemEditor.maxQuantity);
    HapticFeedback.selectionClick();
    _quantityController.text = '$quantity';
    _changed();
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
    return q == null || q < 1 || q > ItemEditor.maxQuantity
        ? context.l10n.quantityRange(ItemEditor.maxQuantity)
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
      (_quantity ?? 0) <= ItemEditor.maxQuantity &&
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

  static const _text = TextStyle(fontSize: 17, fontWeight: FontWeight.w500);

  /// Room under a field, so Done stays in view above the keyboard.
  static const _scrollPadding = EdgeInsets.fromLTRB(20, 80, 20, 150);

  InputDecoration _decoration(String hint, {bool wrong = false}) {
    final colors = Theme.of(context).colorScheme;
    UnderlineInputBorder line(Color color) =>
        UnderlineInputBorder(borderSide: BorderSide(color: color, width: 2));
    final color = wrong ? colors.error : colors.primary;
    return InputDecoration(
      isDense: true,
      filled: false,
      hintText: hint,
      contentPadding: const EdgeInsets.symmetric(vertical: 6),
      enabledBorder: line(color.withValues(alpha: wrong ? 1 : 0.35)),
      focusedBorder: line(color),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final item = _built;
    final edited =
        !widget.isNew &&
        (widget.originalItem.quantity != widget.item.quantity ||
            widget.originalItem.totalPrice != widget.item.totalPrice);

    Widget note(String text, [Color? color]) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        text,
        style: TextStyle(fontSize: 13, color: color ?? colors.onSurfaceVariant),
      ),
    );

    final name = Semantics(
      label: l10n.itemDescription,
      child: TextField(
        autofocus: widget.isNew,
        focusNode: _descriptionFocus,
        controller: _descriptionController,
        style: _text,
        scrollPadding: _scrollPadding,
        decoration: _decoration(
          l10n.itemDescriptionHint,
          wrong: _descriptionError != null,
        ),
        maxLines: 2,
        minLines: 1,
        maxLength: 80,
        buildCounter: _noCounter,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.next,
        onChanged: (_) => _changed(),
        onSubmitted: (_) => _priceFocus.requestFocus(),
      ),
    );

    final quantity = Container(
      decoration: BoxDecoration(
        border: Border.all(
          color: _quantityError == null
              ? const Color(0xFFD9D3FA)
              : colors.error,
          width: 1.5,
        ),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StepButton(
            icon: Icons.remove,
            label: l10n.oneLess,
            onTap: (_quantity ?? 1) > 1 ? () => _step(-1) : null,
          ),
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(34),
            child: Semantics(
              label: l10n.quantity,
              child: TextField(
                focusNode: _quantityFocus,
                controller: _quantityController,
                textAlign: TextAlign.center,
                style: _text.copyWith(fontWeight: FontWeight.w700),
                scrollPadding: _scrollPadding,
                decoration: const InputDecoration(
                  isDense: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 8),
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [
                  QuantityInputFormatter(onRefused: _overLimit),
                ],
                textInputAction: TextInputAction.next,
                onChanged: (_) => _changed(),
                onSubmitted: (_) => _priceFocus.requestFocus(),
              ),
            ),
          ),
          _StepButton(
            icon: Icons.add,
            label: l10n.oneMore,
            onTap: (_quantity ?? 1) < ItemEditor.maxQuantity
                ? () => _step(1)
                : null,
          ),
        ],
      ),
    );

    final price = Semantics(
      label: l10n.unitPrice,
      child: TextField(
        focusNode: _priceFocus,
        controller: _unitPriceController,
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        style: _text.copyWith(fontWeight: FontWeight.w700),
        scrollPadding: _scrollPadding,
        decoration: _decoration(l10n.unitPriceHint, wrong: _priceError != null),
        keyboardType: TextInputType.numberWithOptions(decimal: _decimals > 0),
        inputFormatters: [
          PriceInputFormatter(decimals: _decimals, onRefused: _overLimit),
        ],
        textInputAction: TextInputAction.done,
        onChanged: (_) => _changed(),
        onSubmitted: (_) => _save(),
      ),
    );

    final total = item == null
        ? const SizedBox.shrink()
        : FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerEnd,
            child: Row(
              children: [
                Text('= ', style: _text.copyWith(fontWeight: FontWeight.w700)),
                Text(
                  BillProcessor.formatCurrency(
                    item.totalPrice,
                    widget.currency,
                  ),
                  style: _text.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          );

    final problems = [?_descriptionError, ?_quantityError, ?_priceError];

    return ColoredBox(
      color: const Color(0xFFF8F6FF),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            name,
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, size) {
                // The total moves under the fields where there's no room.
                final narrow = size.maxWidth < 320 || isBigText(context);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        quantity,
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Text('×', style: TextStyle(fontSize: 16)),
                        ),
                        Expanded(child: price),
                        if (!narrow) ...[
                          const SizedBox(width: 8),
                          Expanded(child: total),
                        ],
                      ],
                    ),
                    if (narrow) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: total,
                      ),
                    ],
                  ],
                );
              },
            ),
            for (final problem in problems) note(problem, colors.error),
            if (_hitLimit)
              note(
                l10n.itemLimits(
                  ItemEditor.maxQuantity,
                  ItemEditor.maxPriceDigits,
                ),
              ),
            if (edited)
              note(
                l10n.originalUnitPrice(
                  l10n.quantityTimesPrice(
                    widget.originalItem.quantity,
                    BillProcessor.formatCurrency(
                      _originalUnitPrice,
                      widget.currency,
                    ),
                  ),
                ),
              ),
            if (_checking && item != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: _BigItemCheck(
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
                ),
              )
            else
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: widget.onCancel,
                    style: TextButton.styleFrom(
                      foregroundColor: colors.onSurfaceVariant,
                    ),
                    child: Text(l10n.cancel),
                  ),
                  TextButton(onPressed: _save, child: Text(l10n.done)),
                ],
              ),
          ],
        ),
      ),
    );
  }

  bool _save({bool confirmed = false}) {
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
      return false;
    }
    if (!confirmed &&
        ItemEditor.isUnusuallyBig(
          item.totalPrice,
          biggestOther: widget.biggestOtherItem,
          currency: widget.currency,
        )) {
      FocusScope.of(context).unfocus();
      HapticFeedback.mediumImpact();
      setState(() => _checking = true);
      return false;
    }
    widget.onSave(item);
    return true;
  }
}

Widget? _noCounter(
  BuildContext context, {
  required int currentLength,
  required bool isFocused,
  required int? maxLength,
}) => null;

/// − or + beside the quantity.
class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onTap,
    tooltip: label,
    icon: Icon(icon, size: 19),
    color: Theme.of(context).colorScheme.primary,
    constraints: const BoxConstraints.tightFor(width: 42, height: 42),
    padding: EdgeInsets.zero,
  );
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
                      ' ${comparedWithOthers ? l10n.bigItemCheckOthers(ItemEditor.bigItemFactor) : l10n.bigItemCheck}',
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

/// Lets through only digits, at most [ItemEditor.maxQuantity] (3 digits).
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
    if (t.length > ItemEditor.maxQuantity.toString().length ||
        int.parse(t) > ItemEditor.maxQuantity) {
      onRefused?.call();
      return oldValue;
    }
    return newValue;
  }
}

/// Lets through only a price: digits, one decimal mark ("." "," or "٫")
/// followed by at most [decimals] digits, and at most
/// [ItemEditor.maxPriceDigits] digits before it. Anything else, typed or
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
    if (whole.length > ItemEditor.maxPriceDigits || frac.length > decimals) {
      onRefused?.call();
      return oldValue;
    }
    return newValue;
  }
}
