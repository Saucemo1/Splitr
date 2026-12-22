import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show StringCharacters;

import '../models/bill_models.dart';
import '../services/bill_processor.dart';
import '../services/scan_failure.dart';
import '../services/on_device_scanner.dart';
import '../theme/fruits.dart';

/// Where the receipt step is: nothing yet, reading a photo, or a bill to split.
enum UploadState { idle, loading, ready }

/// Reads a receipt image and returns the parsed bill.
typedef BillScanner = Future<ParsedBill> Function(Uint8List imageBytes);

/// Bill totals after the user's edits, without the items crossed out.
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
/// items crossed out), saved so a removal can be undone.
class BillSnapshot {
  const BillSnapshot._({
    required this.bill,
    required this.people,
    required this.itemAssignments,
    required this.itemUnitModes,
    required this.unitAssignments,
    required this.editedItems,
    required this.crossedOut,
    required this.selectedForSumming,
    required this.placeholderIds,
    required this.addedOnItem,
  });

  final ParsedBill? bill;
  final List<Person> people;
  final ItemAssignments itemAssignments;
  final Map<String, bool> itemUnitModes;
  final Map<String, Map<String, int>> unitAssignments;
  final Map<String, BillItem> editedItems;
  final Set<String> crossedOut;
  final List<String> selectedForSumming;
  final Set<String> placeholderIds;
  final Set<String> addedOnItem;
}

/// Holds the state of one bill split and the rules for changing it:
/// scanning, people, item assignments, edits and the resulting splits.
///
/// The screen only renders this state and forwards user actions here, so
/// the rules can be tested without building any widgets.
class BillSplitController extends ChangeNotifier {
  BillSplitController({BillScanner? scanner})
    : _scanner = scanner ?? OnDeviceScanner().scan;

  final BillScanner _scanner;
  int _nextId = 0;

  File? _imageFile;
  String? _error;
  String? _errorReason;
  UploadState _uploadState = UploadState.idle;

  ParsedBill? _parsedBill;
  List<BillItem> _originalScannedItems = [];
  final Map<String, BillItem> _editedItems = {};
  final Set<String> _crossedOut = {};

  final List<Person> _people = [];
  String? _addPersonError;

  /// The longest name, in letters as people count them.
  static const maxNameLength = 30;

  /// The most people on one bill.
  static const maxPeople = 20;

  /// Whether the bill has as many people as it can take.
  bool get isFull => _people.length >= maxPeople;

  /// [name] as a person gets it: trimmed and cut to [maxNameLength].
  static String fitName(String name) =>
      name.trim().characters.take(maxNameLength).toString().trimRight();

  /// People nobody has named yet; they go by their fruit ("Kiwi").
  final Set<String> _placeholderIds = {};

  /// Unnamed people an item's + added. They're here only for what they had:
  /// taking them off their last item, or a new bill, removes them again.
  final Set<String> _addedOnItem = {};

  bool _hasShared = false;

  ItemAssignments _itemAssignments = {};
  Map<String, bool> _itemUnitModes = {};
  Map<String, Map<String, int>> _unitAssignments = {};

  List<SplitCalculation> _splitCalculations = [];
  final List<String> _selectedForSumming = [];
  double? _summedTotal;

  List<BillItem>? _billItemsCache;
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

  /// Stands for the receipt on screen: a new one for each bill started or
  /// scanned, the same one while items are added to it.
  Object? get receipt => _parsedBill == null ? null : _receipt;
  Object? _receipt;
  List<Person> get people => List.unmodifiable(_people);
  String? get addPersonError => _addPersonError;
  List<SplitCalculation> get splitCalculations =>
      List.unmodifiable(_splitCalculations);
  List<String> get selectedForSumming => List.unmodifiable(_selectedForSumming);
  double? get summedTotal => _summedTotal;
  bool get hasAnyEditedItems => _editedItems.isNotEmpty;

  /// The long-press tip is shown on every multi-quantity item for now.
  bool get hasShownLongPressTip => false;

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

  /// Every line of the bill with edits applied, crossed-out ones included.
  List<BillItem> get billItems => _billItemsCache ??= List.unmodifiable([
    for (final item in _parsedBill?.items ?? const <BillItem>[])
      _editedItems[item.id] ?? item,
  ]);

  /// The lines that count: those not crossed out.
  List<BillItem> get effectiveItems =>
      _effectiveItemsCache ??= List.unmodifiable(
        billItems.where((item) => !_crossedOut.contains(item.id)),
      );

  bool isCrossedOut(String itemId) => _crossedOut.contains(itemId);

  /// Whether anything on the bill was edited or crossed out.
  bool get isCorrected => hasAnyEditedItems || _crossedOut.isNotEmpty;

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

  /// Whether this bill's split has been shared yet.
  bool get hasShared => _hasShared;

  void markShared() {
    if (_hasShared) return;
    _hasShared = true;
    notifyListeners();
  }

  /// What each ticket said when it was sent.
  final Map<String, double> _sentAmounts = {};

  /// Whether this person was sent their ticket, and it still says the same.
  bool isSent(String personId) =>
      _sentAmounts.containsKey(personId) &&
      _splitCalculations.any(
        (s) => s.personId == personId && s.totalOwed == _sentAmounts[personId],
      );

  void markSent(String personId) {
    for (final s in _splitCalculations) {
      if (s.personId == personId) _sentAmounts[personId] = s.totalOwed;
    }
    notifyListeners();
  }

  /// How many people pay for an item that isn't split by units.
  int sharersOf(String itemId) =>
      isShared(itemId) ? _people.length : claimersOf(itemId).length;

  /// Whether nobody has named this person yet.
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
      crossedOut: Set.of(_crossedOut),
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
    _crossedOut
      ..clear()
      ..addAll(s.crossedOut);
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
    _receipt = Object();
    _uploadState = UploadState.ready;
    _hasShared = false;
    _sentAmounts.clear();
    _editedItems.clear();
    _crossedOut.clear();
    _people.removeWhere((p) => _addedOnItem.contains(p.id));
    _placeholderIds.removeAll(_addedOnItem);
    _addedOnItem.clear();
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
    if (isFull) return false;
    final name = fitName(rawName);

    if (name.isEmpty) {
      clearAddPersonError();
      return false;
    }

    if (_people.any((p) => p.name.toLowerCase() == name.toLowerCase())) {
      _addPersonError = 'A person with this name already exists.';
      notifyListeners();
      return false;
    }

    _people.add(
      Person(id: 'p${_nextId++}', name: name, color: _nextFruit.name),
    );
    _addPersonError = null;
    _recalculate();
    return true;
  }

  /// The first fruit the fewest people have, so they stay apart as long as
  /// they last and someone re-added gets theirs back.
  Fruit get _nextFruit {
    int uses(Fruit f) => _people.where((p) => p.color == f.name).length;
    return Fruit.values.reduce((best, f) => uses(f) < uses(best) ? f : best);
  }

  /// Renames a person; false (and [addPersonError]) if the name is taken.
  bool renamePerson(String personId, String rawName) {
    final name = fitName(rawName);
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
    _addedOnItem.remove(personId);
    _addPersonError = null;
    _recalculate();
    return true;
  }

  /// Takes a person's name away: they go by their fruit again.
  void unnamePerson(String personId, String Function(int number) nameFor) {
    final index = _people.indexWhere((p) => p.id == personId);
    if (index < 0 || isPlaceholder(personId)) return;
    _people[index] = _people[index].copyWith(
      name: _freeName(nameFor, Fruit.named(_people[index].color)),
    );
    _placeholderIds.add(personId);
    _addPersonError = null;
    _recalculate();
  }

  /// The first name for [fruit] nobody has. [nameFor] gives number 1 the
  /// first fruit's name, 2 the second's, and starts over after the last.
  String _freeName(String Function(int) nameFor, Fruit fruit) {
    var number = fruit.index + 1;
    // Give up rather than loop if [nameFor] keeps returning taken names.
    while (number < 1000 &&
        _people.any(
          (p) => p.name.toLowerCase() == nameFor(number).toLowerCase(),
        )) {
      number += Fruit.values.length;
    }
    return nameFor(number);
  }

  /// Adds the next unnamed person, called what [nameFor] says for their
  /// fruit's number. They can be named later.
  bool addNumbered(String Function(int number) nameFor) {
    if (!addPerson(_freeName(nameFor, _nextFruit))) {
      return false;
    }
    _placeholderIds.add(_people.last.id);
    return true;
  }

  /// An item's +: someone new had it. Returns their id when the screen
  /// should ask how many units they had, as [tapPerson] does.
  String? addPersonTo(String itemId, String Function(int number) nameFor) {
    if (itemById(itemId) == null || !addNumbered(nameFor)) return null;
    final id = _people.last.id;
    _addedOnItem.add(id);
    return tapPerson(itemId, id) ? id : null;
  }

  /// Removes someone an item's + added once they're on no item at all.
  void dropIfUnused(String personId) {
    if (!_addedOnItem.contains(personId)) return;
    final onAnItem =
        _itemAssignments.values.any((a) => a is List && a.contains(personId)) ||
        _unitAssignments.values.any((units) => (units[personId] ?? 0) > 0);
    if (!onAnItem) removePerson(personId);
  }

  void clearAddPersonError() {
    if (_addPersonError == null) return;
    _addPersonError = null;
    notifyListeners();
  }

  void removePerson(String personId) {
    _people.removeWhere((p) => p.id == personId);
    _selectedForSumming.remove(personId);
    _placeholderIds.remove(personId);
    _addedOnItem.remove(personId);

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
    _sentAmounts.remove(personId);
    _recalculate();
  }

  // ---------------------------------------------------------------------------
  // Assigning items
  // ---------------------------------------------------------------------------

  /// Handles a tap on a person's circle on an item. Returns true when the
  /// screen should open the unit selector for that person instead.
  ///
  /// Ticking everyone keeps them as ticked, rather than making the item
  /// "shared": people are added as the bill is split, and someone added
  /// later must not end up paying for it.
  bool tapPerson(String itemId, String personId) {
    final item = itemById(itemId);
    if (item == null) return false;

    if (isInUnitMode(itemId)) {
      if (unitsFor(itemId, personId) > 0) {
        // Tapping someone who has units clears them.
        _unitAssignments[itemId]!.remove(personId);
        if (totalAssignedUnits(itemId) == 0) _itemUnitModes[itemId] = false;
        _recalculate();
        dropIfUnused(personId);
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
    dropIfUnused(personId);
    return false;
  }

  /// The other people who have units of the item.
  List<String> _otherHolders(String itemId, String personId) => [
    for (final e in (_unitAssignments[itemId] ?? const {}).entries)
      if (e.key != personId && e.value > 0) e.key,
  ];

  /// The one other person with units of the item, whose units can be moved
  /// to [personId]; null when it's nobody, or unclear whose to take.
  Person? unitsComeFrom(String itemId, String personId) {
    final others = _otherHolders(itemId, personId);
    return others.length == 1 ? personById(others.single) : null;
  }

  /// The most units [personId] can be given: theirs, those nobody has, and
  /// those of [unitsComeFrom].
  int maxUnitsFor(String itemId, String personId) {
    final item = itemById(itemId);
    if (item == null) return 0;
    if (_otherHolders(itemId, personId).length < 2) return item.quantity;
    final left =
        item.quantity - totalAssignedUnits(itemId) + unitsFor(itemId, personId);
    return left < 0 ? 0 : left;
  }

  /// Gives [personId] exactly [units] of the item, taking them from the one
  /// other person who has some if too few are left. Any remaining units go
  /// to the other person ticked on the item, or the last one with none.
  void setUnits(String itemId, String personId, int units) {
    final item = itemById(itemId);
    if (item == null || personById(personId) == null) return;

    final newUnits = units.clamp(0, maxUnitsFor(itemId, personId));
    final assignments = _unitAssignments[itemId] ??= {};
    // Giving none to someone who had none leaves the item as it is.
    if (newUnits == 0 && !assignments.containsKey(personId)) return;

    final from = unitsComeFrom(itemId, personId)?.id;
    if (newUnits == 0) {
      assignments.remove(personId);
    } else {
      assignments[personId] = newUnits;
      final over = totalAssignedUnits(itemId) - item.quantity;
      if (over > 0 && from != null) {
        assignments[from] = assignments[from]! - over;
        if (assignments[from] == 0) assignments.remove(from);
      }
      _giveOutRemainingUnits(item, personId);
    }

    _itemUnitModes[itemId] = totalAssignedUnits(itemId) > 0;
    // Units say who had it now; old ticks must not come back later.
    _itemAssignments[itemId] = <String>[];
    _recalculate();
    dropIfUnused(personId);
    if (from != null) dropIfUnused(from);
  }

  void _giveOutRemainingUnits(BillItem item, String personId) {
    final remaining = item.quantity - totalAssignedUnits(item.id);
    if (remaining <= 0) return;
    final ticked = costAssignmentFor(item.id)
        .where((id) => id != personId)
        .toList();
    final without = [
      for (final p in _people)
        if (unitsFor(item.id, p.id) == 0) p.id,
    ];
    final next = ticked.isNotEmpty ? ticked : without;
    if (next.length == 1) _unitAssignments[item.id]![next.single] = remaining;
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

  /// Crosses an item out, or puts it back. Who had it is kept meanwhile, so
  /// putting it back changes nothing else.
  void setCrossedOut(String itemId, bool crossedOut) {
    if (crossedOut ? !_crossedOut.add(itemId) : !_crossedOut.remove(itemId)) {
      return;
    }
    _invalidate();
    _recalculate();
  }

  /// Applies an edit. Units given out stay as they are while the new
  /// quantity has room for them. When it doesn't, or there's only one unit
  /// left to split, the people who had units are ticked instead: they
  /// share the item, and nobody else pays for it.
  void editItem(String itemId, BillItem updated) {
    _editedItems[itemId] = updated;
    if (isInUnitMode(itemId) &&
        (updated.quantity == 1 ||
            updated.quantity < totalAssignedUnits(itemId))) {
      _itemAssignments[itemId] = [for (final p in claimersOf(itemId)) p.id];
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
    crossedOut: Set<String>.from(_crossedOut),
    selectedForSumming: List<String>.from(_selectedForSumming),
    placeholderIds: Set<String>.from(_placeholderIds),
    addedOnItem: Set<String>.from(_addedOnItem),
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
    _crossedOut
      ..clear()
      ..addAll(snapshot.crossedOut);
    _selectedForSumming
      ..clear()
      ..addAll(snapshot.selectedForSumming);
    _placeholderIds
      ..clear()
      ..addAll(snapshot.placeholderIds);
    _addedOnItem
      ..clear()
      ..addAll(snapshot.addedOnItem);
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

  /// Clears everything and returns to the empty start screen.
  void reset() {
    _imageFile = null;
    _parsedBill = null;
    _people.clear();
    _placeholderIds.clear();
    _addedOnItem.clear();
    _hasShared = false;
    _sentAmounts.clear();
    _clearAssignments();
    _splitCalculations = [];
    _selectedForSumming.clear();
    _summedTotal = null;
    _error = null;
    _errorReason = null;
    _addPersonError = null;
    _editedItems.clear();
    _crossedOut.clear();
    _originalScannedItems = [];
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

  void _invalidate() {
    _billItemsCache = null;
    _effectiveItemsCache = null;
  }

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
    required this.crossedOut,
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
  final Set<String> crossedOut;
  final ItemAssignments itemAssignments;
  final Map<String, bool> itemUnitModes;
  final Map<String, Map<String, int>> unitAssignments;
  final List<String> selectedForSumming;
  final bool hasShared;
}
