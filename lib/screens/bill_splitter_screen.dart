import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../controllers/bill_split_controller.dart';
import '../services/gemini_service.dart';
import '../widgets/alert_message.dart';
import 'bill_splitter/add_bill_section.dart';
import 'bill_splitter/add_people_section.dart';
import 'bill_splitter/assign_items_section.dart';
import 'bill_splitter/assignment_status_bar.dart';
import 'bill_splitter/split_results_section.dart';

/// The app's single screen: add a bill, add people, assign items, see the
/// split. State and rules live in [BillSplitController]; this widget lays
/// out the sections and handles the image picker.
class BillSplitterScreen extends StatefulWidget {
  const BillSplitterScreen({super.key, this.controller});

  /// Supplied by tests; the screen creates its own otherwise.
  final BillSplitController? controller;

  @override
  State<BillSplitterScreen> createState() => _BillSplitterScreenState();
}

class _BillSplitterScreenState extends State<BillSplitterScreen> {
  late final BillSplitController _controller =
      widget.controller ?? BillSplitController();
  final _imagePicker = ImagePicker();

  @override
  void dispose() {
    if (widget.controller == null) {
      _controller.dispose();
      GeminiService.cleanup();
    }
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final image = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1080,
        imageQuality: 85,
      );
      if (image != null) await _controller.useImage(File(image.path));
    } catch (error) {
      final message = error.toString();
      if (message.contains('camera') || message.contains('permission')) {
        _showCameraPermissionDialog();
      } else {
        _controller.showError(
          'Could not open that image. Please try another one.',
        );
      }
    }
  }

  void _showCameraPermissionDialog() {
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Camera Permission Required'),
        content: const Text(
          'To take photos of bills, please allow camera access in Settings.',
          style: TextStyle(fontSize: 16),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              openAppSettings();
            },
            child: const Text('Open Settings'),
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
        title: const Text('Start a new bill?'),
        content: const Text(
          'This clears the receipt, the people and everything assigned.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep this bill'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Start over'),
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
      bottomNavigationBar: SafeArea(
        child: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) => AssignmentStatusBar(controller: _controller),
        ),
      ),
      appBar: AppBar(
        title: Text(
          'Splitr',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: colors.onSurface,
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
            message: error,
            type: AlertType.error,
            onDismiss: _controller.dismissError,
            onRetry: _controller.imageFile != null
                ? _controller.retryScan
                : null,
          ),
        AddBillSection(controller: _controller, onPickImage: _pickImage),
        const SizedBox(height: 12),
        if (hasBill) ...[
          AddPeopleSection(controller: _controller),
          const SizedBox(height: 12),
          AssignItemsSection(controller: _controller),
          const SizedBox(height: 12),
          if (_controller.splitCalculations.isNotEmpty)
            SplitResultsSection(controller: _controller),
          const SizedBox(height: 12),
          Center(
            child: FilledButton(
              onPressed: _confirmReset,
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              child: const Text('Start a new bill'),
            ),
          ),
        ],
      ],
    );
  }
}
