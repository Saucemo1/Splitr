import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../l10n/l10n.dart';
import '../../services/bill_processor.dart';
import '../../ui/text_size.dart';
import 'person_face.dart';

/// Always at the bottom of the bill: everyone's share as a coloured strip,
/// each part as long as what they pay, with the amounts under it, and the
/// button for people and names.
class LiveBar extends StatelessWidget {
  const LiveBar({super.key, required this.controller, required this.onPeople});

  final BillSplitController controller;
  final VoidCallback onPeople;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: faceTextScale,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [
            BoxShadow(
              color: Color(0x1F2A1F6A),
              blurRadius: 24,
              offset: Offset(0, -6),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 12),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 12, 14, 0),
            child: Row(
              spacing: 12,
              children: [
                Expanded(
                  child: controller.people.isEmpty
                      ? Text(
                          l10n.noPeopleYet,
                          style: TextStyle(
                            fontSize: 14,
                            color: colors.onSurfaceVariant,
                          ),
                        )
                      : _Shares(controller: controller),
                ),
                FloatingActionButton(
                  onPressed: onPeople,
                  heroTag: null,
                  tooltip: l10n.peopleAndNames,
                  elevation: 0,
                  highlightElevation: 0,
                  backgroundColor: colors.primary,
                  foregroundColor: colors.onPrimary,
                  shape: const CircleBorder(),
                  child: const Icon(Icons.person_add_alt_1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The strip and the amounts. When the amounts need more room than there
/// is, both get longer together and slide sideways: the parts keep their
/// proportions and nothing is squeezed.
class _Shares extends StatefulWidget {
  const _Shares({required this.controller});

  final BillSplitController controller;

  @override
  State<_Shares> createState() => _SharesState();
}

class _SharesState extends State<_Shares> {
  final _scroll = ScrollController();

  /// Whether there's more before and after what shows.
  bool _before = false;
  bool _after = false;

  void _check(ScrollMetrics m) {
    final before = m.extentBefore > 2;
    final after = m.extentAfter > 2;
    if (before == _before && after == _after) return;
    // Measured during layout: change on the next frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {
          _before = before;
          _after = after;
        });
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final initials = initialsOf(c);
    final currency = c.parsedBill!.currency;
    final owed = {for (final s in c.splitCalculations) s.personId: s.totalOwed};

    final strip = LayoutBuilder(
      builder: (context, size) =>
          NotificationListener<ScrollMetricsNotification>(
            onNotification: (n) {
              _check(n.metrics);
              return true;
            },
            child: NotificationListener<ScrollUpdateNotification>(
              onNotification: (n) {
                _check(n.metrics);
                return true;
              },
              child: SingleChildScrollView(
                key: const ValueKey('shares'),
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: size.maxWidth),
                  child: IntrinsicWidth(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ExcludeSemantics(
                          child: SizedBox(
                            height: 12,
                            child: CustomPaint(
                              painter: ShareStripPainter(
                                shares: [
                                  for (final p in c.people)
                                    (personColor(p), owed[p.id] ?? 0),
                                ],
                                unassigned: c.remainingToAssign,
                                direction: Directionality.of(context),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 7),
                        Row(
                          spacing: 14,
                          children: [
                            for (final p in c.people)
                              Semantics(
                                label: p.name,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  spacing: 5,
                                  children: [
                                    ExcludeSemantics(
                                      child: PersonFace(
                                        person: p,
                                        initials: initials[p.id] ?? '',
                                        size: 24,
                                      ),
                                    ),
                                    Text(
                                      BillProcessor.formatCurrency(
                                        owed[p.id] ?? 0,
                                        currency,
                                      ),
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
    );

    if (!_before && !_after) return strip;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final (left, right) = rtl ? (_after, _before) : (_before, _after);
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => LinearGradient(
        colors: [
          left ? Colors.transparent : Colors.black,
          Colors.black,
          Colors.black,
          right ? Colors.transparent : Colors.black,
        ],
        stops: const [0, 0.1, 0.88, 1],
      ).createShader(rect),
      child: strip,
    );
  }
}

/// Everyone's part of the bill, each as long as what they pay.
class ShareStripPainter extends CustomPainter {
  ShareStripPainter({
    required this.shares,
    required this.unassigned,
    required this.direction,
  });

  final List<(Color, double)> shares;
  final double unassigned;
  final TextDirection direction;

  static const _empty = Color(0xFFECE9F8);

  /// The length of each part of a strip [width] long.
  static List<double> lengths(List<double> amounts, double width) {
    final total = amounts.fold(0.0, (a, b) => a + math.max(0, b));
    return [
      for (final a in amounts) total > 0 ? width * math.max(0, a) / total : 0,
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height / 2);
    canvas
      ..clipRRect(RRect.fromRectAndRadius(Offset.zero & size, radius))
      ..drawRect(Offset.zero & size, Paint()..color = _empty);
    if (direction == TextDirection.rtl) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    final parts = lengths([
      for (final (_, amount) in shares) amount,
      unassigned,
    ], size.width);
    var x = 0.0;
    for (final (i, (color, _)) in shares.indexed) {
      final width = parts[i];
      // A gap between parts, unless the part is thinner than that.
      final gap = width > 4 && x + width < size.width - 1 ? 2.0 : 0.0;
      canvas.drawRect(
        Rect.fromLTWH(x, 0, width - gap, size.height),
        Paint()..color = color,
      );
      if (gap > 0) {
        canvas.drawRect(
          Rect.fromLTWH(x + width - gap, 0, gap, size.height),
          Paint()..color = Colors.white,
        );
      }
      x += width;
    }
  }

  @override
  bool shouldRepaint(ShareStripPainter old) => true;
}
