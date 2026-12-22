import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../controllers/bill_split_controller.dart';
import '../../l10n/l10n.dart';
import '../../models/bill_models.dart';
import '../../services/bill_processor.dart';
import '../../services/split_share_text.dart';
import '../../ui/end_amount.dart';
import '../../ui/paper.dart';
import '../../ui/text_size.dart';
import 'item_editing.dart';
import 'person_face.dart';
import 'ticket_popup.dart';

/// Everyone's share as a strip of tickets, largest first. Tapping one, or
/// pulling it off sideways, opens it to look at and send.
class TicketsSection extends StatelessWidget {
  const TicketsSection({
    super.key,
    required this.controller,
    required this.editing,
  });

  final BillSplitController controller;
  final ItemEditing editing;

  @override
  Widget build(BuildContext context) {
    final splits = controller.splitsLargestFirst;
    if (splits.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final initials = initialsOf(controller);
    final remaining = controller.remainingToAssign;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 28),
        Text(
          l10n.everyonesShare,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 4),
        Text(
          l10n.ticketHint,
          style: TextStyle(fontSize: 13.5, color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        for (final (i, split) in splits.indexed)
          if (controller.personById(split.personId) case final person?)
            _Ticket(
              key: ValueKey('ticket_${person.id}'),
              person: person,
              initials: initials[person.id] ?? '',
              split: split,
              currency: controller.parsedBill!.currency,
              sent: controller.isSent(person.id),
              first: i == 0,
              onOpen: () {
                if (!editing.finish()) return;
                HapticFeedback.lightImpact();
                showTicket(context, controller, person);
              },
            ),
        // The shares always add up when everything is assigned, so only
        // units nobody has yet get a line.
        if (remaining > 0) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF3E0),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              l10n.notAssignedYet(
                BillProcessor.formatCurrency(
                  remaining,
                  controller.parsedBill!.currency,
                ),
              ),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.orange.shade900,
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () {
            if (!editing.finish()) return;
            HapticFeedback.lightImpact();
            showGroupTicket(context, controller);
          },
          icon: const Icon(Icons.ios_share),
          label: Text(l10n.shareWithGroup, textAlign: TextAlign.center),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(52),
            shape: const StadiumBorder(),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _Ticket extends StatefulWidget {
  const _Ticket({
    super.key,
    required this.person,
    required this.initials,
    required this.split,
    required this.currency,
    required this.sent,
    required this.first,
    required this.onOpen,
  });

  final Person person;
  final String initials;
  final SplitCalculation split;
  final String currency;
  final bool sent;
  final bool first;
  final VoidCallback onOpen;

  @override
  State<_Ticket> createState() => _TicketState();
}

class _TicketState extends State<_Ticket> {
  /// How far it has been pulled sideways.
  double _pulled = 0;
  bool _pulling = false;

  /// How far it has to be pulled to come off.
  static const _tearsAt = 90.0;

  void _letGo({bool open = false}) {
    setState(() {
      _pulling = false;
      _pulled = 0;
    });
    if (open) widget.onOpen();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final big = isBigText(context);
    final had = [
      for (final item in widget.split.breakdown.items) itemHadLabel(item),
    ].join(l10n.listSeparator);

    final who = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.person.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600),
        ),
        if (had.isNotEmpty)
          Text(
            had,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
          ),
      ],
    );
    final amount = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        EndAmount(
          BillProcessor.formatCurrency(widget.split.totalOwed, widget.currency),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        if (widget.sent)
          Text(
            '✓ ${l10n.sent}',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Colors.green.shade800,
            ),
          ),
      ],
    );

    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onOpen,
        onHorizontalDragStart: (_) => setState(() => _pulling = true),
        onHorizontalDragUpdate: (d) {
          final before = _pulled.abs() > _tearsAt;
          setState(() => _pulled += d.primaryDelta ?? 0);
          if (_pulled.abs() > _tearsAt != before) {
            HapticFeedback.selectionClick();
          }
        },
        onHorizontalDragEnd: (_) => _letGo(open: _pulled.abs() > _tearsAt),
        onHorizontalDragCancel: _letGo,
        child: AnimatedContainer(
          duration: _pulling
              ? Duration.zero
              : const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          transformAlignment: Alignment.center,
          transform: Matrix4.translationValues(_pulled, 0, 0)
            ..rotateZ(_pulled / 1600),
          child: ClipPath(
            clipper: const _TicketShape(),
            child: ColoredBox(
              color: Colors.white,
              child: Column(
                children: [
                  if (!widget.first)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 14),
                      child: DashedRule(color: leaderColor),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    child: Row(
                      spacing: 12,
                      children: [
                        PersonFace(
                          person: widget.person,
                          initials: widget.initials,
                          size: 40,
                        ),
                        if (big)
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [who, amount],
                            ),
                          )
                        else ...[
                          Expanded(child: who),
                          amount,
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A ticket with a bite out of each corner, so two in a row have a round
/// notch where they tear apart.
class _TicketShape extends CustomClipper<Path> {
  const _TicketShape();

  static const _bite = Radius.circular(8);

  @override
  Path getClip(Size size) {
    final r = _bite.x;
    final w = size.width;
    final h = size.height;
    return Path()
      ..moveTo(r, 0)
      ..lineTo(w - r, 0)
      ..arcToPoint(Offset(w, r), radius: _bite, clockwise: false)
      ..lineTo(w, h - r)
      ..arcToPoint(Offset(w - r, h), radius: _bite, clockwise: false)
      ..lineTo(r, h)
      ..arcToPoint(Offset(0, h - r), radius: _bite, clockwise: false)
      ..lineTo(0, r)
      ..arcToPoint(Offset(r, 0), radius: _bite, clockwise: false)
      ..close();
  }

  @override
  bool shouldReclip(_TicketShape old) => false;
}
