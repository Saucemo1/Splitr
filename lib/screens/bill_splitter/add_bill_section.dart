import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../models/bill_models.dart';
import '../../widgets/upload_panel.dart';
import 'section_header.dart';

/// Step 1: pick or photograph a receipt and show the scan progress.
class AddBillSection extends StatelessWidget {
  const AddBillSection({
    super.key,
    required this.controller,
    required this.onPickImage,
  });

  final BillSplitController controller;
  final ValueChanged<ImageSource> onPickImage;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width - 40,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(step: 1, title: 'Add Bill'),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _ImagePickerButton(
                  icon: Icons.upload_file,
                  label: 'Upload',
                  enabled: !controller.isScanning,
                  onPressed: () => onPickImage(ImageSource.gallery),
                ),
                const SizedBox(width: 12),
                _ImagePickerButton(
                  icon: Icons.camera_alt,
                  label: 'Camera',
                  enabled: !controller.isScanning,
                  onPressed: () => onPickImage(ImageSource.camera),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Center(
              child: UploadPanel(
                state: controller.uploadState,
                previewFile: controller.imageFile,
                onUploadTap: () => onPickImage(ImageSource.gallery),
                onCameraTap: () => onPickImage(ImageSource.camera),
                onRetryTap: controller.retryScan,
                onCancelTap: controller.cancelScanning,
              ),
            ),
            if (controller.parsedBill case final bill?
                when bill.source == ScanSource.onDevice) ...[
              const SizedBox(height: 12),
              _ReadOnDeviceNote(note: bill.scanNote),
            ],
          ],
        ),
      ),
    );
  }
}

/// Says the receipt was read on the phone (less accurate than AI), and why
/// when an AI scan was refused, so people know to check the items.
class _ReadOnDeviceNote extends StatelessWidget {
  const _ReadOnDeviceNote({this.note});

  final String? note;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.phone_iphone, size: 20, color: colors.onSurfaceVariant),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Read on your phone. Check the items and prices.',
                    style: text.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                  if (note != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      note!,
                      style: text.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ImagePickerButton extends StatelessWidget {
  const _ImagePickerButton({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Container(
          width: 70,
          height: 70,
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.outline, width: 1),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: enabled ? onPressed : null,
              borderRadius: BorderRadius.circular(20),
              splashColor: colors.primary.withValues(alpha: 0.1),
              highlightColor: Colors.transparent,
              child: Icon(
                icon,
                size: 32,
                color: enabled ? colors.primary : colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: enabled ? colors.onSurface : colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
