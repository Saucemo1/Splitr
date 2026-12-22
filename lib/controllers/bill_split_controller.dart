import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/bill_models.dart';
import '../services/bill_processor.dart';
import '../services/scan_failure.dart';
import '../services/on_device_scanner.dart';
import '../theme/person_colors.dart';

/// Where the receipt step is: nothing yet, reading a photo, or a bill to split.
enum UploadState { idle, loading, ready }

/// Reads a receipt image and returns the parsed bill.
typedef BillScanner = Future<ParsedBill> Function(Uint8List imageBytes);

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
    required this.placeholderIds,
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
  final Set<String> placeholderIds;
}

/// Holds the state of one bill split and the rules for changing it:
/// scanning, people, item assignments, edits and the resulting splits.
///
/// The screen only renders this state and forwards user actions here, so
/// the rules can be tested without building any widgets.
class BillSplitController extends ChangeNotifier {
  BillSplitController({BillScanner? scanner, Random? random})
    : _scanner = scanner ?? OnDeviceScanner().scan,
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

  /// People picked at the top of the list: tapping an item then marks it
  /// as theirs (or unmarks it). Empty when nobody is picked.
  final Set<String> _selected = {};

  /// People added by headcount ("Person 3"), which a smaller headcount may
  /// remove again; people with typed names are never removed that way.
  final Set<String> _placeholderIds = {};

  bool _hasShared = false;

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

  /// The bill's totals as the items now stand. While nobody has changed a
  /// price, a receipt whose rounded item prices miss its own subtotal by a
  /// few cents keeps its printed subtotal and total: that is what gets
  /// paid, and the shares are scaled to it.
  EffectiveTotals get effectiveTotals {
    final bill = _parsedBill!;
    double sum(List<Charge> charges) =>
        charges.fold<double>(0.0, (s, c) => s + c.amount);
    double sumItems(List<BillItem> items) =>
        items.fold<double>(0.0, (s, item) => s + item.totalPrice);
    final extras =
        sum(bill.taxes) +
        sum(bill.serviceCharges) +
        sum(bill.otherCharges) -
        sum(bill.discounts);

    var itemsTotal = sumItems(effectiveItems);
    final subtotal = bill.subtotal;
    final printed = bill.grandTotal;
    if (subtotal != null &&
        printed != null &&
        effectiveItems.isNotEmpty &&
        (itemsTotal - sumItems(bill.items)).abs() < 0.005 &&
        (itemsTotal - subtotal).abs() <= 0.02 * bill.items.length + 0.005 &&
        (subtotal + extras - printed).abs() < 0.005) {
      itemsTotal = subtotal;
    }
    return EffectiveTotals(
      subtotal: itemsTotal,
      grandTotal: itemsTotal + extras,
      itemsTotal: itemsTotal,
    );
  }

  /// Whether some or all of an item still has nobody paying for it. An
  /// item nobody has claimed is shared by everyone, so only an item split
  /// by units with units left over, or any item before anyone is added,
  /// is unpaid.
  bool isUnassigned(String itemId) {
    final item = itemById(itemId);
    if (item == null) return false;
    if (_people.isEmpty) return true;
    if (isInUnitMode(itemId)) return totalAssignedUnits(itemId) < item.quantity;
    return false;
  }

  /// Nobody has claimed the item, so everyone shares it.
  bool isShared(String itemId) =>
      !isInUnitMode(itemId) && costAssignmentFor(itemId).isEmpty;

  /// Whether every item is shared by everyone: an even split.
  bool get isEvenSplit =>
      effectiveItems.isNotEmpty &&
      effectiveItems.every((item) => isShared(item.id));

  /// Who has claimed the item, in the order they were added; empty when
  /// it's shared by everyone.
  List<Person> claimersOf(String itemId) {
    final ids = isInUnitMode(itemId)
        ? unitAssignmentFor(itemId).keys.toSet()
        : costAssignmentFor(itemId).toSet();
    return [
      for (final p in _people)
        if (ids.contains(p.id)) p,
    ];
  }

  /// The picked people, in the order they were added.
  List<Person> get selectedPeople => [
    for (final p in _people)
      if (_selected.contains(p.id)) p,
  ];

  bool isSelected(String personId) => _selected.contains(personId);

  /// Whether this bill's split has been shared yet.
  bool get hasShared => _hasShared;

  void markShared() {
    if (_hasShared) return;
    _hasShared = true;
    notifyListeners();
  }

  /// Whether the person was added by headcount rather than by name.
  bool isPlaceholder(String personId) => _placeholderIds.contains(personId);

  /// Everyone's share, largest first.
  List<SplitCalculation> get splitsLargestFirst =>
      List.of(_splitCalculations)
        ..sort((a, b) => b.totalOwed.compareTo(a.totalOwed));

  /// Items that still have an unpaid part.
  int get unassignedItemCount =>
      effectiveItems.where((item) => isUnassigned(item.id)).length;

  /// What everyone owes together.
  double get assignedTotal =>
      _splitCalculations.fold<double>(0.0, (sum, s) => sum + s.totalOwed);

  /// How much of the bill total nobody is paying yet, to the currency's
  /// smallest unit.
  double get remainingToAssign {
    if (_parsedBill == null) return 0;
    final remaining = effectiveTotals.grandTotal - assignedTotal;
    final unit = [
      1,
      10,
      100,
      1000,
    ][BillProcessor.decimalsFor(_parsedBill!.currency)];
    final units = (remaining * unit).round();
    return units <= 0 ? 0 : units / unit;
  }

  // Each part of an item is "edited" when it differs from the item as it
  // was first read (or added). The list shows the edited version, so the
  // comparison must be with the original, never with the item shown.

  /// The original and the edited version of an edited item, or null.
  (BillItem, BillItem)? _editedPair(BillItem item) {
    final edited = _editedItems[item.id];
    final original = originalScannedItem(item.id);
    return edited == null || original == null ? null : (original, edited);
  }

  bool isDescriptionEdited(BillItem item) {
    final pair = _editedPair(item);
    return pair != null && pair.$1.description != pair.$2.description;
  }

  /// The "3 x 5.00" line: its quantity or its price each changed.
  bool isUnitPriceEdited(BillItem item) {
    final pair = _editedPair(item);
    return pair != null &&
        (pair.$1.quantity != pair.$2.quantity ||
            _unitPrice(pair.$1) != _unitPrice(pair.$2));
  }

  /// The item's total: its quantity or its price each changed.
  bool isQuantityOrUnitEdited(BillItem item) => isUnitPriceEdited(item);

  static double _unitPrice(BillItem item) =>
      item.unitPrice ?? (item.totalPrice / item.quantity);

  // ---------------------------------------------------------------------------
  // Scanning
  // ---------------------------------------------------------------------------

  /// Starts over with a newly picked image and scans it. If it can't be
  /// read, the bill there was before stays.
  Future<void> useImage(File file) async {
    final before = _snapshot();
    _imageFile = file;
    _parsedBill = null;
    _error = null;
    _errorReason = null;
    _selectedForSumming.clear();
    _uploadState = UploadState.idle;
    notifyListeners();
    await _scan(file, before);
  }

  /// Scans the photo that last failed again, else the bill's own photo.
  Future<void> retryScan() async {
    final failed = _failedImage;
    if (failed != null) return useImage(failed);
    final file = _imageFile;
    if (file != null) await scan(file);
  }

  /// The photo of the last scan that failed while an earlier bill stayed.
  File? _failedImage;

  Future<void> scan(File file) => _scan(file, _snapshot());

  Future<void> _scan(File file, _BillSnapshot? before) async {
    _failedImage = null;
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
      if (before != null) {
        // A bad photo doesn't cost the bill already being split.
        _restore(before);
        _failedImage = file;
      }
      notifyListeners();
    }
  }

  _BillSnapshot? _snapshot() {
    final bill = _parsedBill;
    if (bill == null || _uploadState != UploadState.ready) return null;
    return _BillSnapshot(
      imageFile: _imageFile,
      bill: bill,
      originalItems: List.of(_originalScannedItems),
      editedItems: Map.of(_editedItems),
      deletedItems: Set.of(_deletedItems),
      itemAssignments: {
        for (final e in _itemAssignments.entries)
          e.key: switch (e.value) {
            final List<String> ids => List<String>.of(ids),
            final other => other,
          },
      },
      itemUnitModes: Map.of(_itemUnitModes),
      unitAssignments: {
        for (final e in _unitAssignments.entries) e.key: Map.of(e.value),
      },
      selectedForSumming: List.of(_selectedForSumming),
      hasShared: _hasShared,
    );
  }

  void _restore(_BillSnapshot s) {
    _imageFile = s.imageFile;
    _parsedBill = s.bill;
    _originalScannedItems = s.originalItems;
    _editedItems
      ..clear()
      ..addAll(s.editedItems);
    _deletedItems
      ..clear()
      ..addAll(s.deletedItems);
    _itemAssignments = s.itemAssignments;
    _itemUnitModes = s.itemUnitModes;
    _unitAssignments = s.unitAssignments;
    _selectedForSumming
      ..clear()
      ..addAll(s.selectedForSumming);
    _hasShared = s.hasShared;
    _uploadState = UploadState.ready;
    _invalidate();
    _recalculate();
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

  /// Shows [photo] as the picture of [bill], if that is still the bill.
  void attachPhoto(File photo, {required ParsedBill to}) {
    if (!identical(_parsedBill, to)) return;
    _imageFile = photo;
    notifyListeners();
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
    _hasShared = false;
    _selected.clear();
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

  /// Adds [name] as the first person when nobody has been added yet, so a
  /// new bill starts with the phone's owner.
  /// Starts the group with one unnamed person ("P1") for whoever is
  /// splitting, if nobody has been added yet.
  void addNumberedIfEmpty(String Function(int number) nameFor) {
    if (_people.isEmpty) addNumbered(nameFor);
  }

  /// Renames a person; false (and [addPersonError]) if the name is taken.
  bool renamePerson(String personId, String rawName) {
    final name = rawName.trim();
    final index = _people.indexWhere((p) => p.id == personId);
    if (index < 0 || name.isEmpty) return false;
    if (_people.any(
      (p) => p.id != personId && p.name.toLowerCase() == name.toLowerCase(),
    )) {
      _addPersonError = 'A person with this name already exists.';
      notifyListeners();
      return false;
    }
    _people[index] = _people[index].copyWith(name: name);
    _placeholderIds.remove(personId);
    _addPersonError = null;
    _recalculate();
    return true;
  }

  /// Adds the next unnamed person, named by [nameFor] (such as "P3"):
  /// numbered after the group's size, skipping numbers already taken.
  /// They can be named later; until then they go by their number.
  bool addNumbered(String Function(int number) nameFor) {
    var number = _people.length + 1;
    // Give up rather than loop if [nameFor] keeps returning taken names.
    for (var tries = 0; tries < 1000; tries++) {
      if (!_people.any(
        (p) => p.name.toLowerCase() == nameFor(number).toLowerCase(),
      )) {
        break;
      }
      number++;
    }
    if (!addPerson(nameFor(number))) return false;
    _placeholderIds.add(_people.last.id);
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
    _selected.remove(personId);
    _placeholderIds.remove(personId);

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

  /// Picks or unpicks a person at the top of the list.
  void toggleSelected(String personId) {
    if (!_selected.remove(personId)) _selected.add(personId);
    notifyListeners();
  }

  void clearSelection() {
    if (_selected.isEmpty) return;
    _selected.clear();
    notifyListeners();
  }

  /// With people picked, a tap on an item marks it as theirs, or unmarks it
  /// if they all have it already. An item claimed by everyone, or by
  /// nobody, is shared. Returns false when nobody is picked.
  bool claim(String itemId) {
    if (_selected.isEmpty || itemById(itemId) == null) return false;
    final picked = _selected.toList();
    final claimers = isInUnitMode(itemId)
        ? <String>[]
        : List<String>.from(costAssignmentFor(itemId));
    _unitAssignments.remove(itemId);
    _itemUnitModes.remove(itemId);
    if (picked.every(claimers.contains)) {
      claimers.removeWhere(picked.contains);
    } else {
      for (final id in picked) {
        if (!claimers.contains(id)) claimers.add(id);
      }
    }
    _itemAssignments[itemId] = _normalized(claimers);
    _recalculate();
    return true;
  }

  /// Everyone named is the same as shared, which also takes in anyone
  /// added later.
  List<String> _normalized(List<String> claimers) =>
      _people.isNotEmpty && _people.every((p) => claimers.contains(p.id))
      ? <String>[]
      : claimers;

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
    _itemAssignments[itemId] = _normalized(selection);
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

  /// Everyone shares the item (claims and units cleared).
  void selectAll(String itemId) {
    if (_parsedBill?.items.any((i) => i.id == itemId) != true) return;
    _itemAssignments[itemId] = <String>[];
    _unitAssignments[itemId] = {};
    _itemUnitModes[itemId] = false;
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
    placeholderIds: Set<String>.from(_placeholderIds),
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
    _placeholderIds
      ..clear()
      ..addAll(snapshot.placeholderIds);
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
    _selected.clear();
    _placeholderIds.clear();
    _hasShared = false;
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
    // An item nobody has claimed is shared by everyone.
    final everyone = [for (final p in _people) p.id];
    for (final item in effectiveItems) {
      if (isShared(item.id)) assignments[item.id] = everyone;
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

/// A bill as it was before a scan, to go back to if the scan fails.
class _BillSnapshot {
  _BillSnapshot({
    required this.imageFile,
    required this.bill,
    required this.originalItems,
    required this.editedItems,
    required this.deletedItems,
    required this.itemAssignments,
    required this.itemUnitModes,
    required this.unitAssignments,
    required this.selectedForSumming,
    required this.hasShared,
  });

  final File? imageFile;
  final ParsedBill bill;
  final List<BillItem> originalItems;
  final Map<String, BillItem> editedItems;
  final Set<String> deletedItems;
  final ItemAssignments itemAssignments;
  final Map<String, bool> itemUnitModes;
  final Map<String, Map<String, int>> unitAssignments;
  final List<String> selectedForSumming;
  final bool hasShared;
}
