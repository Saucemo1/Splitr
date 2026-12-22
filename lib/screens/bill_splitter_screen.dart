import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../controllers/bill_split_controller.dart';
import '../l10n/l10n.dart';
import '../models/bill_models.dart';
import '../services/app_language.dart';
import '../services/live_receipt_scanner.dart';
import '../services/recent_names.dart';
import '../widgets/alert_message.dart';
import 'bill_splitter/add_bill_section.dart';
import 'bill_splitter/assign_items_section.dart';
import 'bill_splitter/people_sheet.dart';
import 'bill_splitter/split_results_section.dart';
import 'live_scan_screen.dart';
import '../ui/text_size.dart';

/// The longest side, in pixels, of a photo picked from the library.
const double maxPhotoSide = 4096;

/// The app's single screen: add a bill, then one page with the items, who
/// had them and everyone's share. State and rules live in [BillSplitController]; this widget lays
/// out the sections and handles the image picker.
class BillSplitterScreen extends StatefulWidget {
  const BillSplitterScreen({
    super.key,
    this.controller,
    this.liveScanner = const LiveReceiptScanner(),
    this.recentNames,
  });

  /// Names from earlier bills; kept in a file on the phone unless given.
  final RecentNames? recentNames;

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
  ParsedBill? _lastBill;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_reportNewBill);
  }

  /// Tells the app's language about each newly scanned receipt, so an
  /// Arabic receipt switches the app to Arabic.
  void _reportNewBill() {
    final bill = _controller.parsedBill;
    if (bill == null) {
      _lastBill = null;
      return;
    }
    if (!mounted || identical(bill, _lastBill)) return;
    _lastBill = bill;
    AppLanguageScope.read(context)?.receiptScanned(bill);
  }

  void _showPeople() => showPeopleSheet(context, _controller, _recentNames);

  @override
  void dispose() {
    _controller.removeListener(_reportNewBill);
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
      if (image != null) await _controller.useImage(File(image.path));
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
      _controller.useScannedBill(bill);
      final photo = result.photo;
      if (photo != null) {
        _controller.attachPhoto(await _savePhoto(photo), to: bill);
      }
      return;
    }
    if (result.captureFailed) {
      _controller.showError(
        "Couldn't take the photo. Please try again.",
        reason: 'capture-failed',
      );
      return;
    }
    await _controller.useImage(await _savePhoto(result.photo!));
  }

  /// Writes a camera photo to a file the bill can keep.
  Future<File> _savePhoto(Uint8List photo) async {
    final folder = await Directory.systemTemp.createTemp('receipt');
    final file = File('${folder.path}/receipt.jpg');
    await file.writeAsBytes(photo);
    return file;
  }

  /// Starts an empty bill and asks for its first item.
  void _typeItIn() {
    _controller.startManualBill();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showAddItemSheet(context, _controller);
    });
  }

  void _showCameraPermissionDialog() {
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.cameraPermissionTitle),
        content: Text(
          context.l10n.cameraPermissionBody,
          style: const TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.l10n.cancel),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              openAppSettings();
            },
            child: Text(context.l10n.openSettings),
          ),
        ],
      ),
    );
  }

  /// Reset wipes the receipt, people and every assignment, so ask first.
  Future<void> _confirmReset() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l10n.newBillTitle),
        content: Text(context.l10n.newBillBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.keepBill),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: Text(context.l10n.startOver),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      _controller.reset();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      // The bar is laid out left-to-right in both languages, so the
      // language toggle stays in the top-right corner instead of jumping to
      // the other side when the app switches to Arabic.
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: barTextScale,
            child: AppBar(
              title: Text(
                'Splitr',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              centerTitle: true,
              elevation: 0,
              backgroundColor: Colors.transparent,
              foregroundColor: colors.onSurface,
              actions: [_LanguageToggle()],
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: GestureDetector(
          // Dismiss the keyboard when tapping outside text fields.
          onTap: () => FocusScope.of(context).unfocus(),
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: ListenableBuilder(
              listenable: _controller,
              builder: (context, _) => _buildSections(context),
            ),
          ),
        ),
      ),
      floatingActionButton: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => _controller.effectiveItems.isEmpty
            ? const SizedBox.shrink()
            : FloatingActionButton(
                onPressed: _showPeople,
                tooltip: context.l10n.peopleAndNames,
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
                shape: const CircleBorder(),
                child: const Icon(Icons.person_add_alt_1),
              ),
      ),
    );
  }

  Widget _buildSections(BuildContext context) {
    final error = _controller.error;
    final hasBill = _controller.parsedBill != null;
    final colors = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (error != null)
          AlertMessage(
            message: _errorMessage(
              context.l10n,
              _controller.errorReason,
              error,
            ),
            type: AlertType.error,
            onDismiss: _controller.dismissError,
            onRetry: _controller.imageFile != null
                ? _controller.retryScan
                : null,
          ),
        AddBillSection(
          controller: _controller,
          onPickImage: _pickImage,
          onTypeIn: _typeItIn,
        ),
        const SizedBox(height: 12),
        if (hasBill) ...[
          AssignItemsSection(controller: _controller),
          if (_controller.effectiveItems.isNotEmpty)
            SplitResultsSection(controller: _controller),
          const SizedBox(height: 24),
          Center(
            child: TextButton.icon(
              onPressed: _confirmReset,
              icon: const Icon(Icons.refresh),
              label: Text(context.l10n.startNewBill),
              style: TextButton.styleFrom(foregroundColor: colors.error),
            ),
          ),
          // Room to scroll the last buttons clear of the floating one.
          const SizedBox(height: 76),
        ],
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
    'capture-failed' => l10n.errorCaptureFailed,
    'unsupported' => l10n.errorUnsupported,
    'on-device-failed' || 'scan-failed' => l10n.errorUnreadable,
    'no-items' => l10n.errorNoItems,
    'network' => l10n.errorNetwork,
    _ when l10n.localeName == 'en' => message,
    _ => l10n.errorGeneric,
  };
}

/// Switches between English and Arabic. Shows the language it switches to,
/// written in that language, as iOS does.
class _LanguageToggle extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final language = AppLanguageScope.maybeOf(context);
    if (language == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        label: context.l10n.switchLanguageLabel,
        button: true,
        excludeSemantics: true,
        child: TextButton(
          onPressed: language.toggle,
          child: Text(context.l10n.switchLanguage),
        ),
      ),
    );
  }
}
