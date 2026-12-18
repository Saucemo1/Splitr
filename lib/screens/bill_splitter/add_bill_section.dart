import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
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
