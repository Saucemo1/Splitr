import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// The tallest picture made, in pixels; phones refuse to draw much taller.
const maxPictureSide = 14000.0;

/// Draws [child] as a PNG [width] wide and as tall as it needs to be,
/// without showing it, so nothing on it is cut off by the screen.
Future<Uint8List> widgetPicture(
  Widget child, {
  required double width,
  required ui.FlutterView view,
}) async {
  final boundary = RenderRepaintBoundary();
  final root = RenderView(
    view: view,
    configuration: ViewConfiguration(
      logicalConstraints: BoxConstraints.tightFor(width: width),
      physicalConstraints: BoxConstraints.tightFor(width: width),
    ),
    child: boundary,
  );
  final pipeline = PipelineOwner()..rootNode = root;
  root.prepareInitialFrame();
  final focus = FocusManager();
  final owner = BuildOwner(focusManager: focus);
  final element = RenderObjectToWidgetAdapter<RenderBox>(
    container: boundary,
    child: child,
  ).attachToRenderTree(owner);
  try {
    owner
      ..buildScope(element)
      ..finalizeTree();
    pipeline
      ..flushLayout()
      ..flushCompositingBits()
      ..flushPaint();
    final image = await boundary.toImage(
      pixelRatio: math.min(3, maxPictureSide / boundary.size.height),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return bytes!.buffer.asUint8List();
  } finally {
    // An empty tree lets go of the widgets.
    RenderObjectToWidgetAdapter<RenderBox>(container: boundary)
        .attachToRenderTree(owner, element);
    owner.finalizeTree();
    pipeline.rootNode = null;
    focus.dispose();
  }
}
