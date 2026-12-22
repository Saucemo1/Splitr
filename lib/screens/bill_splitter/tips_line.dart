import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../ui/text_size.dart';

/// One short tip at a time. They slide past once by themselves, then rest
/// on the first; a swipe shows the others.
class TipsLine extends StatefulWidget {
  const TipsLine(this.tips, {super.key});

  final List<String> tips;

  @override
  State<TipsLine> createState() => _TipsLineState();
}

class _TipsLineState extends State<TipsLine> {
  final _pages = PageController();
  Timer? _timer;
  int _page = 0;
  bool _touched = false;

  static const _each = Duration(seconds: 4);
  static const _slide = Duration(milliseconds: 350);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    _timer?.cancel();
    if (!still && !_touched) _timer = Timer.periodic(_each, (_) => _next());
  }

  void _next() {
    if (!_pages.hasClients) return;
    final last = _page >= widget.tips.length - 1;
    if (last) _timer?.cancel();
    _pages.animateToPage(
      last ? 0 : _page + 1,
      duration: _slide,
      curve: Curves.easeInOut,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final big = isBigText(context);
    const size = 13.5;
    final style = TextStyle(
      fontSize: size,
      height: 1.35,
      color: colors.onSurfaceVariant,
    );
    final lineHeight = MediaQuery.textScalerOf(context).scale(size) * 1.4;
    return Listener(
      onPointerDown: (_) {
        _touched = true;
        _timer?.cancel();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                height: lineHeight * (big ? 3 : 1) + 20,
                child: PageView(
                  controller: _pages,
                  onPageChanged: (page) => setState(() => _page = page),
                  children: [
                    for (final tip in widget.tips)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: big
                            ? Text(tip, maxLines: 3, style: style)
                            : FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(tip, style: style),
                              ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            for (var i = 0; i < widget.tips.length; i++)
              AnimatedContainer(
                duration: _slide,
                width: i == _page ? 14 : 5,
                height: 5,
                margin: const EdgeInsetsDirectional.only(start: 4),
                decoration: BoxDecoration(
                  color: i == _page ? colors.primary : _otherDot,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

const _otherDot = Color(0xFFD9D3FA);
