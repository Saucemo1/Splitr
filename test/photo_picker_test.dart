import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:split_the_check/controllers/bill_split_controller.dart';
import 'package:split_the_check/screens/bill_splitter_screen.dart';

/// Records what the screen asks the photo picker for, and picks nothing.
class _RecordingPicker extends ImagePickerPlatform {
  ImagePickerOptions? options;
  ImageSource? source;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    this.source = source;
    this.options = options;
    return null;
  }
}

void main() {
  testWidgets('photos from the library are read at full size', (tester) async {
    final original = ImagePickerPlatform.instance;
    addTearDown(() => ImagePickerPlatform.instance = original);
    final picker = _RecordingPicker();
    ImagePickerPlatform.instance = picker;

    await tester.pumpWidget(
      MaterialApp(
        home: BillSplitterScreen(
          controller: BillSplitController(
            scanner: (_) async => throw StateError('nothing is picked'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle(); // The paper comes out.
    await tester.tap(find.text('From photos'));
    await tester.pumpAndSettle();

    expect(picker.source, ImageSource.gallery);
    final options = picker.options!;
    // No re-compression, and a normal 12 MP photo (4032 px) is untouched.
    expect(options.imageQuality, isNull);
    expect(options.maxWidth, maxPhotoSide);
    expect(options.maxHeight, maxPhotoSide);
    expect(maxPhotoSide, greaterThanOrEqualTo(4032));
  });
}
