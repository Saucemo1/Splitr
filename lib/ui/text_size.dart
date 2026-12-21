import 'package:material_ui/material_ui.dart';

/// The app follows the phone's text size up to twice the normal size.
/// iOS goes to about three times, where nothing on the bill page fits.
const maxTextScale = 2.0;

/// The app bar's title and language button grow only this far, as in
/// iOS's own apps.
const barTextScale = 1.4;

/// Names and shares under the faces grow only this far, then shorten.
const faceTextScale = 1.3;

/// From this size up, rows that hold a name and an amount side by side
/// wrap onto two lines.
const bigTextFrom = 1.5;

/// Whether the text is big enough that side-by-side rows should wrap.
bool isBigText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(100) >= bigTextFrom * 100;
