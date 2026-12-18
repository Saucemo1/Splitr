import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../models/bill_models.dart';
import '../services/bill_processor.dart';
import '../services/gemini_service.dart';
import '../theme/person_colors.dart';
import '../widgets/upload_panel.dart';

/// Reads a receipt image and returns the parsed bill.
typedef BillScanner = Future<ParsedBill> Function(Uint8List imageBytes);

Future<ParsedBill> _geminiScanner(Uint8List imageBytes) =>
    GeminiService.extractBillDetails(base64Encode(imageBytes));

/// Bill totals after the user's edits and deletions.
class EffectiveTotals {
  final double subtotal;
  final double grandTotal;
  final double itemsTotal;

  const EffectiveTotals({
    required this.subtotal,
    required this.grandTotal,
    required this.itemsTotal,
  });
}

/// Holds the state of one bill split and the rules for changing it:
/// scanning, people, item assignments, edits and the resulting splits.
///
/// The screen only renders this state and forwards user actions here, so
/// the rules can be tested without building any widgets.
class BillSplitController extends ChangeNotifier {
  BillSplitController({BillScanner? scanner, Random? random})
    : _scanner = scanner ?? _geminiScanner,
      _random = random ?? Random();

  final BillScanner _scanner;
  final Random _random;
  int _nextId = 0;

  File? _imageFile;
  String? _error;
  UploadState _uploadState = UploadState.idle;

  ParsedBill? _parsedBill;
  List<BillItem> _originalScannedItems = [];
  final Map<String, BillItem> _editedItems = {};
  final Set<String> _deletedItems = {};

  final List<Person> _people = [];
  String? _addPersonError;

  ItemAssignments _itemAssignments = {};
  Map<String, bool> _itemUnitModes = {};
  Map<String, Map<String, int>> _unitAssignments = {};

  List<SplitCalculation> _splitCalculations = [];
  final List<String> _selectedForSumming = [];
  double? _summedTotal;
  final Set<String> _expandedSplitCards = {};

  List<BillItem>? _effectiveItemsCache;

  // ---------------------------------------------------------------------------
  // Read-only state
  // ---------------------------------------------------------------------------

  File? get imageFile => _imageFile;
  String? get error => _error;
  UploadState get uploadState => _uploadState;
  bool get isScanning => _uploadState == UploadState.loading;
  ParsedBill? get parsedBill => _parsedBill;
  List<Person> get people => List.unmodifiable(_people);
  String? get addPersonError => _addPersonError;
  List<SplitCalculation> get splitCalculations =>
      List.unmodifiable(_splitCalculations);
  List<String> get selectedForSumming => List.unmodifiable(_selectedForSumming);
  double? get summedTotal => _summedTotal;
  bool get hasAnyEditedItems => _editedItems.isNotEmpty;

  /// The long-press tip is shown on every multi-quantity item for now.
  bool get hasShownLongPressTip => false;

  bool isExpanded(String personId) => _expandedSplitCards.contains(personId);
  bool isSelectedForSumming(String personId) =>
      _selectedForSumming.contains(personId);
  bool isEdited(String itemId) => _editedItems.containsKey(itemId);
  bool isInUnitMode(String itemId) => _itemUnitModes[itemId] == true;

  List<String> costAssignmentFor(String itemId) =>
      List.unmodifiable((_itemAssignments[itemId] as List<String>?) ?? []);

  Map<String, int> unitAssignmentFor(String itemId) =>
      Map.unmodifiable(_unitAssignments[itemId] ?? const <String, int>{});

  int unitsFor(String itemId, String personId) =>
      _unitAssignments[itemId]?[personId] ?? 0;

  int totalAssignedUnits(String itemId) {
    final assignments = _unitAssignments[itemId];
    if (assignments == null) return 0;
    return assignments.values.fold<int>(0, (sum, units) => sum + units);
  }

  /// Items as the user sees them: scanned items with edits applied and
  /// deleted items left out.
  List<BillItem> get effectiveItems {
    final bill = _parsedBill;
    if (bill == null) return const [];
    return _effectiveItemsCache ??= List.unmodifiable(
      bill.items
          .where((item) => !_deletedItems.contains(item.id))
          .map((item) => _editedItems[item.id] ?? item),
    );
  }

  BillItem? itemById(String itemId) =>
      effectiveItems.where((i) => i.id == itemId).firstOrNull;

  Person? personById(String personId) =>
      _people.where((p) => p.id == personId).firstOrNull;

  /// The item exactly as it was scanned, before any edits.
  BillItem? originalScannedItem(String itemId) =>
      _originalScannedItems.where((i) => i.id == itemId).firstOrNull;

  EffectiveTotals get effectiveTotals {
    final bill = _parsedBill!;
    final itemsTotal = effectiveItems.fold<double>(
      0.0,
      (sum, item) => sum + item.totalPrice,
    );
    double sum(List<Charge> charges) =>
        charges.fold<double>(0.0, (s, c) => s + c.amount);
    return EffectiveTotals(
      subtotal: itemsTotal,
      grandTotal:
          itemsTotal +
          sum(bill.taxes) +
          sum(bill.serviceCharges) +
          sum(bill.otherCharges) -
          sum(bill.discounts),
      itemsTotal: itemsTotal,
    );
  }

  bool isDescriptionEdited(BillItem item) {
    final edited = _editedItems[item.id];
    return edited != null && edited.description != item.description;
  }

  bool isUnitPriceEdited(BillItem item) {
    final edited = _editedItems[item.id];
    return edited != null && _unitPrice(edited) != _unitPrice(item);
  }

  bool isQuantityOrUnitEdited(BillItem item) {
    final edited = _editedItems[item.id];
    return edited != null &&
        (edited.quantity != item.quantity ||
            _unitPrice(edited) != _unitPrice(item));
  }

  static double _unitPrice(BillItem item) =>
      item.unitPrice ?? (item.totalPrice / item.quantity);

  // ---------------------------------------------------------------------------
  // Scanning
  // ---------------------------------------------------------------------------

  /// Starts over with a newly picked image and scans it.
  Future<void> useImage(File file) async {
    _imageFile = file;
    _parsedBill = null;
    _error = null;
    _selectedForSumming.clear();
    _uploadState = UploadState.idle;
    notifyListeners();
    await scan(file);
  }

  Future<void> retryScan() async {
    final file = _imageFile;
    if (file != null) await scan(file);
  }

  Future<void> scan(File file) async {
    if (!file.existsSync()) {
      _error = 'No file provided for scanning.';
      notifyListeners();
      return;
    }

    _uploadState = UploadState.loading;
    _error = null;
    _parsedBill = null;
    _clearAssignments();
    _selectedForSumming.clear();
    _invalidate();
    notifyListeners();

    try {
      final bill = await _scanner(await file.readAsBytes());
      _parsedBill = bill;
      _uploadState = UploadState.ready;
      _originalScannedItems = List<BillItem>.from(bill.items);
      _itemAssignments = {for (final item in bill.items) item.id: <String>[]};
      _invalidate();
      // People are kept across scans, so their results restart from zero.
      _recalculate();
    } catch (error) {
      _error = error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
      _uploadState = UploadState.idle;
      notifyListeners();
    }
  }

  void cancelScanning() {
    _uploadState = UploadState.idle;
    _error = null;
    _parsedBill = null;
    _imageFile = null;
    _clearAssignments();
    _selectedForSumming.clear();
    _originalScannedItems = [];
    _invalidate();
    notifyListeners();
  }

  void showError(String message) {
    _error = message;
    notifyListeners();
  }

  void dismissError() {
    _error = null;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // People
  // ---------------------------------------------------------------------------

  /// Adds a person and returns true, or returns false and sets
  /// [addPersonError] when the name is already taken. An empty name adds
  /// nobody and clears the error.
  bool addPerson(String rawName) {
    final name = rawName.trim();

    if (name.isEmpty) {
      clearAddPersonError();
      return false;
    }

    if (_people.any((p) => p.name.toLowerCase() == name.toLowerCase())) {
      _addPersonError = 'A person with this name already exists.';
      notifyListeners();
      return false;
    }

    final usedColors = _people.map((p) => p.color).toSet();
    final available = PersonColors.colorNames
        .where((c) => !usedColors.contains(c))
        .toList();
    final palette = available.isNotEmpty ? available : PersonColors.colorNames;

    _people.add(
      Person(
        id: 'p${_nextId++}',
        name: name,
        color: palette[_random.nextInt(palette.length)],
      ),
    );
    _addPersonError = null;
    _recalculate();
    return true;
  }

  void clearAddPersonError() {
    if (_addPersonError == null) return;
    _addPersonError = null;
    notifyListeners();
  }

  void removePerson(String personId) {
    _people.removeWhere((p) => p.id == personId);
    _selectedForSumming.remove(personId);

    _itemAssignments = {
      for (final entry in _itemAssignments.entries)
        entry.key: switch (entry.value) {
          final List<String> ids => ids.where((id) => id != personId).toList(),
          final Map<String, int> units => Map<String, int>.from(
            units,
          )..remove(personId),
          final other => other,
        },
    };

    // Per-unit assignments are stored separately; drop this person there
    // too, otherwise split calculations reference someone who is gone.
    for (final itemId in _unitAssignments.keys.toList()) {
      _unitAssignments[itemId]!.remove(personId);
      if (_unitAssignments[itemId]!.isEmpty) {
        _unitAssignments.remove(itemId);
        _itemUnitModes.remove(itemId);
      }
    }
    _expandedSplitCards.remove(personId);
    _recalculate();
  }

  // ---------------------------------------------------------------------------
  // Assigning items
  // ---------------------------------------------------------------------------

  /// Handles a tap on a person's chip under an item. Returns true when the
  /// screen should open the unit selector for that person instead.
  bool tapPerson(String itemId, String personId) {
    final item = itemById(itemId);
    if (item == null) return false;

    if (isInUnitMode(itemId)) {
      if (unitsFor(itemId, personId) > 0) {
        // Tapping someone who has units clears them.
        _unitAssignments[itemId]!.remove(personId);
        if (totalAssignedUnits(itemId) == 0) _itemUnitModes[itemId] = false;
        _recalculate();
        return false;
      }

      final remaining = item.quantity - totalAssignedUnits(itemId);
      final unassignedPeople = _people
          .where((p) => unitsFor(itemId, p.id) == 0)
          .toList();

      // The last person without units gets whatever is left.
      if (unassignedPeople.length == 1 && remaining > 0) {
        _unitAssignments[itemId]![personId] = remaining;
        _recalculate();
        return false;
      }
      return true;
    }

    final selection = List<String>.from(costAssignmentFor(itemId));
    if (!selection.remove(personId)) selection.add(personId);
    _itemAssignments[itemId] = selection;
    _recalculate();
    return false;
  }

  /// Gives [personId] exactly [units] of the item, then hands any remaining
  /// units to the last person who has none.
  void setUnits(String itemId, String personId, int units) {
    final item = _parsedBill?.items.where((i) => i.id == itemId).firstOrNull;
    if (item == null) return;

    final assignments = _unitAssignments[itemId] ??= {};
    final current = assignments[personId] ?? 0;
    final newUnits = units.clamp(
      0,
      item.quantity - totalAssignedUnits(itemId) + current,
    );

    if (newUnits <= 0) {
      assignments.remove(personId);
    } else {
      assignments[personId] = newUnits;
    }

    _autoAssignRemainingUnits(itemId);
    _itemUnitModes[itemId] = totalAssignedUnits(itemId) > 0;
    _recalculate();
  }

  void _autoAssignRemainingUnits(String itemId) {
    final item = itemById(itemId);
    if (item == null || _people.isEmpty) return;

    final remaining = item.quantity - totalAssignedUnits(itemId);
    if (remaining <= 0) return;

    final unassignedPeople = _people
        .where((p) => unitsFor(itemId, p.id) == 0)
        .toList();
    if (unassignedPeople.length == 1) {
      _unitAssignments[itemId]![unassignedPeople.first.id] = remaining;
    }
  }

  /// Everyone shares the item; in unit mode this clears the units instead.
  void selectAll(String itemId) {
    if (_parsedBill?.items.any((i) => i.id == itemId) != true) return;

    if (isInUnitMode(itemId)) {
      _unitAssignments[itemId] = {};
      _itemUnitModes[itemId] = false;
    } else {
      _itemAssignments[itemId] = _people.map((p) => p.id).toList();
    }
    _recalculate();
  }

  void clearAssignment(String itemId) {
    _itemAssignments[itemId] = <String>[];
    _unitAssignments[itemId] = {};
    _itemUnitModes[itemId] = false;
    _recalculate();
  }

  // ---------------------------------------------------------------------------
  // Editing items
  // ---------------------------------------------------------------------------

  void deleteItem(String itemId) {
    _deletedItems.add(itemId);
    _itemAssignments.remove(itemId);
    _unitAssignments.remove(itemId);
    _itemUnitModes.remove(itemId);
    _invalidate();
    _recalculate();
  }

  /// Applies an edit. Unit assignments are dropped if the new quantity is
  /// smaller than the units already handed out.
  void editItem(String itemId, BillItem updated) {
    _editedItems[itemId] = updated;
    if (updated.quantity < totalAssignedUnits(itemId)) {
      _unitAssignments.remove(itemId);
      _itemUnitModes.remove(itemId);
    }
    _invalidate();
    _recalculate();
  }

  // ---------------------------------------------------------------------------
  // Results
  // ---------------------------------------------------------------------------

  void toggleSumSelection(String personId) {
    if (!_selectedForSumming.remove(personId)) {
      _selectedForSumming.add(personId);
    }
    _updateSummedTotal();
    notifyListeners();
  }

  void clearSumSelection() {
    _selectedForSumming.clear();
    _updateSummedTotal();
    notifyListeners();
  }

  void toggleExpanded(String personId) {
    if (!_expandedSplitCards.remove(personId)) {
      _expandedSplitCards.add(personId);
    }
    notifyListeners();
  }

  /// Clears everything and returns to the empty start screen.
  void reset() {
    _imageFile = null;
    _parsedBill = null;
    _people.clear();
    _clearAssignments();
    _splitCalculations = [];
    _selectedForSumming.clear();
    _summedTotal = null;
    _error = null;
    _addPersonError = null;
    _editedItems.clear();
    _deletedItems.clear();
    _originalScannedItems = [];
    _expandedSplitCards.clear();
    _uploadState = UploadState.idle;
    _invalidate();
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Internals
  // ---------------------------------------------------------------------------

  void _clearAssignments() {
    _itemAssignments = {};
    _itemUnitModes = {};
    _unitAssignments = {};
  }

  void _invalidate() => _effectiveItemsCache = null;

  void _recalculate() {
    final bill = _parsedBill;
    if (bill == null) {
      _splitCalculations = [];
      notifyListeners();
      return;
    }

    // Items in unit mode are split by units; the rest by who shares them.
    final assignments = Map<String, dynamic>.from(_itemAssignments);
    for (final itemId in _unitAssignments.keys) {
      if (isInUnitMode(itemId)) {
        assignments[itemId] = _unitAssignments[itemId]!;
      }
    }

    final effectiveBill = ParsedBill(
      items: effectiveItems,
      currency: bill.currency,
      subtotal: bill.subtotal,
      discounts: bill.discounts,
      taxes: bill.taxes,
      serviceCharges: bill.serviceCharges,
      otherCharges: bill.otherCharges,
      grandTotal: effectiveTotals.grandTotal,
    );

    _splitCalculations = BillProcessor.calculateSplits(
      effectiveBill,
      _people,
      assignments,
    );
    _updateSummedTotal();
    notifyListeners();
  }

  void _updateSummedTotal() {
    _summedTotal = _selectedForSumming.isEmpty
        ? null
        : _splitCalculations
              .where((s) => _selectedForSumming.contains(s.personId))
              .fold<double>(0.0, (sum, s) => sum + s.totalOwed);
  }
}
