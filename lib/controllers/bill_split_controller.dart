import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/bill_models.dart';
import '../services/bill_processor.dart';
import '../services/app_scanner.dart';
import '../services/scan_failure.dart';
import '../services/smart_scanner.dart';
import '../services/on_device_scanner.dart';
import '../theme/person_colors.dart';

/// Where the receipt step is: nothing yet, reading a photo, or a bill to split.
enum UploadState { idle, loading, ready }

/// Reads a receipt image and returns the parsed bill.
typedef BillScanner = ScanFunction;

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

/// What the user changed on the current bill (people, assignments, edits,
/// deletions), saved so a removal can be undone.
class BillSnapshot {
  const BillSnapshot._({
    required this.bill,
    required this.people,
    required this.itemAssignments,
    required this.itemUnitModes,
    required this.unitAssignments,
    required this.editedItems,
    required this.deletedItems,
    required this.selectedForSumming,
    required this.expandedSplitCards,
  });

  final ParsedBill? bill;
  final List<Person> people;
  final ItemAssignments itemAssignments;
  final Map<String, bool> itemUnitModes;
  final Map<String, Map<String, int>> unitAssignments;
  final Map<String, BillItem> editedItems;
  final Set<String> deletedItems;
  final List<String> selectedForSumming;
  final Set<String> expandedSplitCards;
}

/// Holds the state of one bill split and the rules for changing it:
/// scanning, people, item assignments, edits and the resulting splits.
///
/// The screen only renders this state and forwards user actions here, so
/// the rules can be tested without building any widgets.
class BillSplitController extends ChangeNotifier {
  BillSplitController({BillScanner? scanner, Random? random})
    : _scanner = scanner ?? ((bytes) => appScanner(bytes)),
      _random = random ?? Random();

  final BillScanner _scanner;
  final Random _random;
  int _nextId = 0;

  File? _imageFile;
  String? _error;
  String? _errorReason;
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

  /// Why [error] happened, such as 'no-items' or 'network', so the screen
  /// can say it in the app's language. Null for errors without a reason.
  String? get errorReason => _errorReason;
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

  /// Whether some or all of an item still has nobody paying for it.
  bool isUnassigned(String itemId) {
    final item = itemById(itemId);
    if (item == null) return false;
    if (isInUnitMode(itemId)) return totalAssignedUnits(itemId) < item.quantity;
    return costAssignmentFor(itemId).isEmpty;
  }

  /// Items that still have an unpaid part.
  int get unassignedItemCount =>
      effectiveItems.where((item) => isUnassigned(item.id)).length;

  /// What everyone owes together.
  double get assignedTotal =>
      _splitCalculations.fold<double>(0.0, (sum, s) => sum + s.totalOwed);

  /// How much of the bill total nobody is paying yet, to the cent.
  double get remainingToAssign {
    if (_parsedBill == null) return 0;
    final remaining = effectiveTotals.grandTotal - assignedTotal;
    final cents = (remaining * 100).round();
    return cents <= 0 ? 0 : cents / 100;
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
    _errorReason = null;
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
      _errorReason = 'no-file';
      notifyListeners();
      return;
    }

    _uploadState = UploadState.loading;
    _error = null;
    _errorReason = null;
    _parsedBill = null;
    _clearAssignments();
    _selectedForSumming.clear();
    _invalidate();
    notifyListeners();

    try {
      _useBill(await _scanner(await file.readAsBytes()));
    } catch (error) {
      _error = error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
      _errorReason = error is ScanFailure ? error.reason : null;
      _uploadState = UploadState.idle;
      notifyListeners();
    }
  }

  /// Uses a bill read some other way, such as from the live camera's text,
  /// with no photo to scan.
  void useScannedBill(ParsedBill bill) {
    _imageFile = null;
    _error = null;
    _errorReason = null;
    _clearAssignments();
    _selectedForSumming.clear();
    _useBill(bill);
  }

  /// Starts an empty bill to type in item by item, in the phone's currency.
  void startManualBill() {
    useScannedBill(
      ParsedBill(
        items: const [],
        discounts: const [],
        taxes: const [],
        serviceCharges: const [],
        otherCharges: const [],
        currency: OnDeviceScanner.localCurrency(),
        source: ScanSource.manual,
      ),
    );
  }

  /// Adds an item the scan missed, or one typed in.
  void addItem(BillItem item) {
    final bill = _parsedBill;
    if (bill == null) return;
    _parsedBill = ParsedBill(
      items: [...bill.items, item],
      subtotal: bill.subtotal,
      discounts: bill.discounts,
      taxes: bill.taxes,
      serviceCharges: bill.serviceCharges,
      otherCharges: bill.otherCharges,
      grandTotal: bill.grandTotal,
      currency: bill.currency,
      source: bill.source,
    );
    _originalScannedItems = [..._originalScannedItems, item];
    _itemAssignments[item.id] = <String>[];
    _invalidate();
    _recalculate();
  }

  /// A new id for an item the user adds.
  String newItemId() => 'added_${DateTime.now().microsecondsSinceEpoch}';

  void _useBill(ParsedBill bill) {
    _parsedBill = bill;
    _uploadState = UploadState.ready;
    _originalScannedItems = List<BillItem>.from(bill.items);
    _itemAssignments = {for (final item in bill.items) item.id: <String>[]};
    _invalidate();
    // People are kept across scans, so their results restart from zero.
    _recalculate();
  }

  void cancelScanning() {
    _uploadState = UploadState.idle;
    _error = null;
    _errorReason = null;
    _parsedBill = null;
    _imageFile = null;
    _clearAssignments();
    _selectedForSumming.clear();
    _originalScannedItems = [];
    _invalidate();
    notifyListeners();
  }

  void showError(String message, {String? reason}) {
    _error = message;
    _errorReason = reason;
    notifyListeners();
  }

  void dismissError() {
    _error = null;
    _errorReason = null;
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
  // Undo
  // ---------------------------------------------------------------------------

  static ItemAssignments _copyAssignments(ItemAssignments source) => {
    for (final entry in source.entries)
      entry.key: switch (entry.value) {
        final List<String> ids => List<String>.from(ids),
        final Map<String, int> units => Map<String, int>.from(units),
        final other => other,
      },
  };

  static Map<String, Map<String, int>> _copyUnits(
    Map<String, Map<String, int>> source,
  ) => {
    for (final entry in source.entries)
      entry.key: Map<String, int>.from(entry.value),
  };

  /// Saves the current people, assignments and edits. Take one just before
  /// removing a person or deleting an item, and pass it to [restore] to undo.
  BillSnapshot snapshot() => BillSnapshot._(
    bill: _parsedBill,
    people: List<Person>.from(_people),
    itemAssignments: _copyAssignments(_itemAssignments),
    itemUnitModes: Map<String, bool>.from(_itemUnitModes),
    unitAssignments: _copyUnits(_unitAssignments),
    editedItems: Map<String, BillItem>.from(_editedItems),
    deletedItems: Set<String>.from(_deletedItems),
    selectedForSumming: List<String>.from(_selectedForSumming),
    expandedSplitCards: Set<String>.from(_expandedSplitCards),
  );

  /// Puts back a [snapshot]. Returns false, changing nothing, if a different
  /// bill has been loaded or the screen was reset since.
  bool restore(BillSnapshot snapshot) {
    if (snapshot.bill == null || !identical(snapshot.bill, _parsedBill)) {
      return false;
    }
    _people
      ..clear()
      ..addAll(snapshot.people);
    _itemAssignments = _copyAssignments(snapshot.itemAssignments);
    _itemUnitModes = Map<String, bool>.from(snapshot.itemUnitModes);
    _unitAssignments = _copyUnits(snapshot.unitAssignments);
    _editedItems
      ..clear()
      ..addAll(snapshot.editedItems);
    _deletedItems
      ..clear()
      ..addAll(snapshot.deletedItems);
    _selectedForSumming
      ..clear()
      ..addAll(snapshot.selectedForSumming);
    _expandedSplitCards
      ..clear()
      ..addAll(snapshot.expandedSplitCards);
    _addPersonError = null;
    _invalidate();
    _recalculate();
    return true;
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
    _errorReason = null;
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
