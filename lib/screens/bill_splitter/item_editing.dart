import 'package:flutter/widgets.dart';

import '../../controllers/bill_split_controller.dart';
import '../../models/bill_models.dart';
import '../../widgets/item_editor.dart';

/// Which line of the bill is open for writing over. Only one is at a time:
/// moving on to something else saves it first.
class ItemEditing extends ChangeNotifier {
  BillItem? _item;
  bool _isNew = false;
  GlobalKey<ItemEditorState> _editor = GlobalKey();

  /// The item being edited, or the blank one being added.
  BillItem? get item => _item;
  bool get isNew => _item != null && _isNew;
  GlobalKey<ItemEditorState> get editorKey => _editor;

  /// The item last added by hand, which prints onto the end of the receipt.
  String? get justAdded => _justAdded;
  String? _justAdded;

  /// Closes the blank line, now that it is the item [itemId].
  void added(String itemId) {
    _justAdded = itemId;
    close();
  }

  bool isEditing(String itemId) => !_isNew && _item?.id == itemId;

  void edit(BillItem item) => _open(item, isNew: false);

  /// Opens a blank line at the end of the bill.
  void add(BillSplitController controller) => _open(
    BillItem(
      id: controller.newItemId(),
      description: '',
      quantity: 1,
      totalPrice: 0,
    ),
    isNew: true,
  );

  void _open(BillItem item, {required bool isNew}) {
    if (!finish()) return;
    _item = item;
    _isNew = isNew;
    _justAdded = null;
    _editor = GlobalKey();
    notifyListeners();
  }

  /// Saves what's open. False if it can't be saved yet; it then stays open
  /// and says why. An untouched new line just goes.
  bool finish() {
    final editor = _editor.currentState;
    if (_item == null) return true;
    if (editor == null || (_isNew && editor.isBlank)) {
      close();
      return true;
    }
    return editor.save();
  }

  void close() {
    if (_item == null) return;
    _item = null;
    notifyListeners();
  }
}
