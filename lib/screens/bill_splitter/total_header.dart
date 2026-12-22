import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../l10n/l10n.dart';
import '../../services/bill_processor.dart';
import '../../ui/paper.dart';
import '../../ui/press_fade.dart';
import '../../ui/text_size.dart';
import 'person_face.dart';

/// The top of the bill: the total, which stays in view and shrinks as the
/// page scrolls, who's here, and the slot the receipt comes out of.
class TotalHeader extends StatelessWidget {
  const TotalHeader({
    super.key,
    required this.controller,
    required this.printing,
    required this.onPeople,
  });

  final BillSplitController controller;

  /// The total counts up from nothing while the receipt prints.
  final bool printing;
  final VoidCallback onPeople;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: barTextScale,
    child: Builder(
      builder: (context) => SliverPersistentHeader(
        pinned: true,
        delegate: _Delegate(
          controller: controller,
          total: controller.effectiveTotals.grandTotal,
          printing: printing,
          onPeople: onPeople,
          top: MediaQuery.paddingOf(context).top,
          scale: MediaQuery.textScalerOf(context).scale(10) / 10,
        ),
      ),
    ),
  );
}

class _Delegate extends SliverPersistentHeaderDelegate {
  _Delegate({
    required this.controller,
    required this.total,
    required this.printing,
    required this.onPeople,
    required this.top,
    required this.scale,
  });

  final BillSplitController controller;
  final double total;
  final bool printing;
  final VoidCallback onPeople;
  final double top;
  final double scale;

  @override
  double get maxExtent => top + 34 + 62 * scale;

  @override
  double get minExtent => top + 28 + 26 * scale;

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) {
    final t = (shrink / (maxExtent - minExtent)).clamp(0.0, 1.0);
    final colors = Theme.of(context).colorScheme;
    final background = Theme.of(context).scaffoldBackgroundColor;
    final l10n = context.l10n;
    final currency = controller.parsedBill!.currency;
    final people = controller.people;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(child: ColoredBox(color: background)),
        const Positioned(
          left: 8,
          right: 8,
          bottom: -PrinterSlot.height / 2,
          child: PrinterSlot(),
        ),
        PositionedDirectional(
          start: 20,
          end: 16,
          top: top + 6,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: lerpDouble(40, 30, t)! * scale,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Semantics(
                          header: true,
                          label:
                              '${l10n.total} '
                              '${BillProcessor.formatCurrency(total, currency)}',
                          excludeSemantics: true,
                          child: _CountingTotal(
                            total: total,
                            currency: currency,
                            fromZero: printing,
                            style: TextStyle(
                              fontSize: lerpDouble(34, 23, t),
                              height: 1.1,
                              fontWeight: FontWeight.w800,
                              color: colors.onSurface,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Gone, and out of the way, once the page has scrolled.
                    if (t < 0.7)
                      Opacity(
                        opacity: 1 - t / 0.7,
                        child: Text(
                          l10n.receiptItemCount(
                            controller.effectiveItems.length,
                          ),
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 14,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (people.isNotEmpty)
                Semantics(
                  button: true,
                  label: l10n.peopleAndNames,
                  excludeSemantics: true,
                  onTap: onPeople,
                  child: PressFade(
                    onTap: onPeople,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(start: 12),
                      child: FaceStack(
                        people: people,
                        initials: initialsOf(controller),
                        ring: background,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  bool shouldRebuild(_Delegate old) => true;
}

/// The total, counting to its new amount when it changes.
class _CountingTotal extends StatelessWidget {
  const _CountingTotal({
    required this.total,
    required this.currency,
    required this.fromZero,
    required this.style,
  });

  final double total;
  final String currency;
  final bool fromZero;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: fromZero && !still ? 0 : null, end: total),
      duration: still
          ? Duration.zero
          : Duration(milliseconds: fromZero ? 1400 : 350),
      curve: Curves.easeOutCubic,
      builder: (_, value, _) =>
          Text(BillProcessor.formatCurrency(value, currency), style: style),
    );
  }
}
