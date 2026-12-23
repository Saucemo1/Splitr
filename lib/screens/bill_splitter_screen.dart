import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../controllers/bill_split_controller.dart';
import '../l10n/l10n.dart';
import '../models/bill_models.dart';
import '../services/app_update.dart';
import '../services/app_language.dart';
import '../services/live_receipt_scanner.dart';
import '../services/recent_names.dart';
import '../ui/slip_dialog.dart';
import '../widgets/alert_message.dart';
import '../ui/paper.dart';
import 'bill_splitter/home_page.dart';
import 'bill_splitter/item_editing.dart';
import 'bill_splitter/live_bar.dart';
import 'bill_splitter/people_sheet.dart';
import 'bill_splitter/receipt_section.dart';
import 'bill_splitter/tickets_section.dart';
import 'bill_splitter/total_header.dart';
import 'live_scan_screen.dart';

/// The longest side, in pixels, of a photo picked from the library.
const double maxPhotoSide = 4096;

/// The app's single screen: the home page to start a bill from, then the
/// bill itself as a printed receipt with everyone's tickets under it. State
/// and rules live in [BillSplitController]; this widget lays out the
/// sections and handles the image picker.
class BillSplitterScreen extends StatefulWidget {
  const BillSplitterScreen({
    super.key,
    this.controller,
    this.liveScanner = const LiveReceiptScanner(),
    this.recentNames,
    this.update,
  });

  /// Names from earlier bills; kept in a file on the phone unless given.
  final RecentNames? recentNames;

  /// Supplied by tests; the screen creates its own otherwise.
  final AppUpdate? update;

  /// Supplied by tests; the screen creates its own otherwise.
  final BillSplitController? controller;

  /// The live viewfinder the Camera button opens where it's supported.
  final LiveReceiptScanner liveScanner;

  @override
  State<BillSplitterScreen> createState() => _BillSplitterScreenState();
}

class _BillSplitterScreenState extends State<BillSplitterScreen> {
  late final BillSplitController _controller =
      widget.controller ?? BillSplitController();
  final _imagePicker = ImagePicker();
  late final RecentNames _recentNames = widget.recentNames ?? FileRecentNames();
  late final AppUpdate _update = widget.update ?? AppUpdate();
  late final AppLifecycleListener _lifecycle;
  final _editing = ItemEditing();
  ParsedBill? _lastBill;
  Object? _lastReceipt;

  /// The bill is still coming out of the printer.
  bool _printing = true;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_reportNewBill);
    _lifecycle = AppLifecycleListener(onResume: _update.check);
    _update.check();
  }

  /// Tells the app's language about each newly scanned receipt, so an
  /// Arabic receipt switches the app to Arabic.
  void _reportNewBill() {
    final bill = _controller.parsedBill;
    // An item added by hand goes on the receipt that is already out.
    final isNew = !identical(_controller.receipt, _lastReceipt);
    if (isNew) {
      _lastReceipt = _controller.receipt;
      _editing.close();
      _printing = true;
    }
    if (bill == null) {
      _lastBill = null;
      return;
    }
    if (!mounted || identical(bill, _lastBill)) return;
    _lastBill = bill;
    AppLanguageScope.read(context)?.receiptScanned(bill, isNew: isNew);
  }

  void _showPeople() {
    if (_editing.finish()) showPeopleSheet(context, _controller, _recentNames);
  }

  @override
  void dispose() {
    _controller.removeListener(_reportNewBill);
    _editing.dispose();
    _lifecycle.dispose();
    if (widget.update == null) _update.dispose();
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    if (source == ImageSource.camera &&
        await widget.liveScanner.isSupported()) {
      return _scanLive();
    }
    try {
      // Keep the photo sharp: small print reads far worse once shrunk.
      // Only photos past 4096 pixels (48 MP shots) are scaled down.
      final image = await _imagePicker.pickImage(
        source: source,
        maxWidth: maxPhotoSide,
        maxHeight: maxPhotoSide,
      );
      if (image == null) return;
      // On a bill, everything on it makes way for the new receipt.
      _controller.reset();
      await _controller.useImage(File(image.path));
    } catch (error) {
      final message = error.toString();
      if (message.contains('camera') || message.contains('permission')) {
        _showCameraPermissionDialog();
      } else {
        _controller.showError(
          'Could not open that image. Please try another one.',
          reason: 'image-unreadable',
        );
      }
    }
  }

  /// Opens the live viewfinder, which shows the receipt's total before the
  /// photo is taken, then scans the photo as usual.
  Future<void> _scanLive() async {
    if (!mounted) return;
    final result = await Navigator.of(context).push<LiveScanResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => LiveScanScreen(scanner: widget.liveScanner),
      ),
    );
    if (result == null) return;
    if (result.cameraUnavailable) return _showCameraPermissionDialog();
    final bill = result.bill;
    if (bill != null) {
      _controller
        ..reset()
        ..useScannedBill(bill);
      final photo = result.photo;
      if (photo != null) {
        _controller.attachPhoto(await _savePhoto(photo), to: bill);
      }
      return;
    }
  }

  /// Writes a camera photo to a file the bill can keep.
  Future<File> _savePhoto(Uint8List photo) async {
    final folder = await Directory.systemTemp.createTemp('receipt');
    final file = File('${folder.path}/receipt.jpg');
    await file.writeAsBytes(photo);
    return file;
  }

  /// Starts an empty bill, open at its first item.
  void _typeItIn() {
    _controller.startManualBill();
    _editing.add(_controller);
  }

  bool get _billIsEmpty =>
      _controller.billItems.isEmpty && _controller.people.isEmpty;

  /// Leaves the bill for the home screen. An empty one just goes.
  void _goHome() {
    if (_billIsEmpty) {
      _controller.reset();
    } else {
      _confirmReset();
    }
  }

  /// Opens the camera from a bill. The bill stays until a new receipt has
  /// been taken, so closing the camera loses nothing.
  Future<void> _scanAnother() async {
    if (!_billIsEmpty && !await _confirmNewBill()) return;
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    await _pickImage(ImageSource.camera);
  }

  void _showCameraPermissionDialog() {
    if (!mounted) return;
    final l10n = context.l10n;
    showSlip<void>(
      context,
      builder: (context) => SlipDialog(
        title: l10n.cameraPermissionTitle,
        text: l10n.cameraPermissionBody,
        action: l10n.openSettings,
        onAction: () {
          Navigator.of(context).pop();
          openAppSettings();
        },
        other: l10n.notNow,
        onOther: () => Navigator.of(context).pop(),
      ),
    );
  }

  /// Reset wipes the receipt, people and every assignment, so ask first.
  Future<void> _confirmReset() async {
    if (await _confirmNewBill() && mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      _controller.reset();
    }
  }

  Future<bool> _confirmNewBill() async {
    final l10n = context.l10n;
    final confirmed = await showSlip<bool>(
      context,
      builder: (context) => SlipDialog(
        title: l10n.newBillTitle,
        text: l10n.newBillBody,
        action: l10n.startOver,
        onAction: () => Navigator.of(context).pop(true),
        actionClears: true,
        other: l10n.keepBill,
        onOther: () => Navigator.of(context).pop(false),
      ),
    );
    return confirmed == true;
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    // Dark clock and battery on the pale background.
    value: SystemUiOverlayStyle.dark,
    child: ListenableBuilder(
      listenable: Listenable.merge([_controller, _editing, _update]),
      builder: (context, _) {
        final hasBill =
            _controller.parsedBill != null &&
            _controller.uploadState != UploadState.loading;
        return Scaffold(
          body: GestureDetector(
            // Tapping outside the text fields puts the keyboard away.
            onTap: () => FocusScope.of(context).unfocus(),
            child: hasBill
                ? _buildBill(context)
                : HomePage(
                    controller: _controller,
                    onScan: () => _pickImage(ImageSource.camera),
                    onFromPhotos: () => _pickImage(ImageSource.gallery),
                    onTypeIn: _typeItIn,
                    onUpdate: _update.available ? _update.open : null,
                    notice: _buildNotice(context),
                  ),
          ),
          bottomNavigationBar: hasBill && _controller.billItems.isNotEmpty
              ? LiveBar(controller: _controller, onPeople: _showPeople)
              : null,
        );
      },
    ),
  );

  Widget? _buildNotice(BuildContext context) {
    final error = _controller.error;
    if (error == null) return null;
    return AlertMessage(
      message: _errorMessage(context.l10n, _controller.errorReason, error),
      type: AlertType.error,
      onDismiss: _controller.dismissError,
      onRetry: _controller.imageFile != null ? _controller.retryScan : null,
    );
  }

  Widget _buildBill(BuildContext context) {
    final notice = _buildNotice(context);
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        TotalHeader(
          controller: _controller,
          printing: _printing,
          onPeople: _showPeople,
        ),
        // One piece, not a list built as it scrolls: a line being edited
        // must not be thrown away when it scrolls out of view.
        SliverToBoxAdapter(
          child: SafeArea(
            top: false,
            child: PrintOut(
              job: _controller.receipt,
              onPrinted: () {
                if (mounted) setState(() => _printing = false);
              },
              after: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_controller.billItems.isNotEmpty)
                      TicketsSection(
                        controller: _controller,
                        editing: _editing,
                      ),
                    const SizedBox(height: 20),
                    Center(
                      child: TextButton.icon(
                        onPressed: _confirmReset,
                        icon: const Icon(Icons.refresh),
                        label: Text(context.l10n.startNewBill),
                      ),
                    ),
                  ],
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  children: [
                    if (notice != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: notice,
                      ),
                    ReceiptSection(
                      controller: _controller,
                      editing: _editing,
                      onScan: _scanAnother,
                      onHome: _goHome,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The error in the app's language; an error with no known reason keeps
/// its own English text in English, and gets a general one in Arabic.
String _errorMessage(AppLocalizations l10n, String? reason, String message) {
  return switch (reason) {
    'no-file' => l10n.errorNoFile,
    'image-unreadable' => l10n.couldNotOpenImage,
    'unsupported' => l10n.errorUnsupported,
    'on-device-failed' || 'scan-failed' => l10n.errorUnreadable,
    'no-items' => l10n.errorNoItems,
    'network' => l10n.errorNetwork,
    _ when l10n.localeName == 'en' => message,
    _ => l10n.errorGeneric,
  };
}
