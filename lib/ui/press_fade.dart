import 'package:material_ui/material_ui.dart';

/// How far words, icons and faces fade while held, as on iOS.
const pressedOpacity = 0.4;

/// How long they take to come back once let go; the fade itself is at once.
const pressReleaseDuration = Duration(milliseconds: 220);

/// For a button theme's `foregroundBuilder`: the label and icon fade while
/// the button is held, instead of a ripple.
Widget pressFadeBuilder(
  BuildContext context,
  Set<WidgetState> states,
  Widget? child,
) => _Faded(pressed: states.contains(WidgetState.pressed), child: child);

/// A tap target whose [child] fades while held. A drag that turns into a
/// scroll never fades it, since the tap is cancelled first.
class PressFade extends StatefulWidget {
  const PressFade({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.behavior = HitTestBehavior.opaque,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final HitTestBehavior behavior;

  @override
  State<PressFade> createState() => _PressFadeState();
}

class _PressFadeState extends State<PressFade> {
  bool _pressed = false;

  void _set(bool pressed) {
    if (pressed != _pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: widget.behavior,
    onTapDown: widget.onTap == null ? null : (_) => _set(true),
    onTapUp: (_) => _set(false),
    onTapCancel: () => _set(false),
    onTap: widget.onTap,
    onLongPress: widget.onLongPress,
    child: _Faded(pressed: _pressed, child: widget.child),
  );
}

class _Faded extends StatelessWidget {
  const _Faded({required this.pressed, required this.child});

  final bool pressed;
  final Widget? child;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: pressed ? pressedOpacity : 1,
    duration: pressed ? Duration.zero : pressReleaseDuration,
    curve: Curves.easeOut,
    child: child,
  );
}
