import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../controllers/bill_split_controller.dart';
import '../../l10n/l10n.dart';
import '../../models/bill_models.dart';
import '../../services/bill_processor.dart';
import '../../services/split_share_text.dart';
import '../../services/ticket_lines.dart';
import '../../theme/app_theme.dart';
import '../../ui/app_store_code.dart';
import '../../ui/end_amount.dart';
import '../../ui/paper.dart';
import '../../ui/slip_dialog.dart';
import '../../ui/splitr_logo.dart';
import '../../ui/widget_picture.dart';
import 'person_face.dart';

/// Opens one person's ticket, to look at and send.
Future<void> showTicket(
  BuildContext context,
  BillSplitController controller,
  Person person,
) {
  final l10n = context.l10n;
  final split = controller.splitCalculations.firstWhere(
    (s) => s.personId == person.id,
  );
  final currency = controller.parsedBill!.currency;
  final initials = initialsOf(controller);
  final lines = ticketLines(
    split,
    currency,
    sharersOf: controller.sharersOf,
    l10n: l10n,
  );
  return _show(
    context,
    paper: ({required scrolls}) => TicketPaper(
      scrolls: scrolls,
      face: PersonFace(
        person: person,
        initials: initials[person.id] ?? '',
        size: 64,
      ),
      title: person.name,
      amount: BillProcessor.formatCurrency(split.totalOwed, currency),
      lines: [
        if (lines.isEmpty)
          TicketRow(label: l10n.nothingAssignedYet(person.name)),
        for (final line in lines)
          TicketRow(
            label: line.label,
            detail: line.detail,
            sharers: line.sharers,
            initials: initials,
            amount: BillProcessor.formatCurrency(line.amount, currency),
          ),
      ],
    ),
    button: l10n.send,
    fileName: 'splitr-ticket.png',
    subject: l10n.shareSubject(person.name),
    wordsOnly: buildShareText(split, currency, l10n: l10n),
    onSent: () => controller.markSent(person.id),
  );
}

/// Opens everyone's shares on one ticket, for the group chat.
Future<void> showGroupTicket(
  BuildContext context,
  BillSplitController controller,
) {
  final l10n = context.l10n;
  final currency = controller.parsedBill!.currency;
  String money(double amount) => BillProcessor.formatCurrency(amount, currency);
  final initials = initialsOf(controller);
  final splits = controller.splitsLargestFirst;
  final total = controller.effectiveTotals.grandTotal;
  final remaining = controller.remainingToAssign;
  final people = {for (final p in controller.people) p.id: p};
  return _show(
    context,
    paper: ({required scrolls}) => TicketPaper(
      scrolls: scrolls,
      title: l10n.ourBill,
      amount: money(total),
      lines: [
        for (final split in splits)
          TicketRow(
            face: PersonFace(
              person: people[split.personId]!,
              initials: initials[split.personId] ?? '',
              size: 34,
            ),
            label: split.personName,
            detail: [
              for (final item in split.breakdown.items) itemHadLabel(item),
            ].join(l10n.listSeparator),
            amount: money(split.totalOwed),
          ),
        if (remaining > 0)
          TicketRow(label: l10n.notAssignedYet(money(remaining))),
      ],
    ),
    button: l10n.shareWithGroup,
    fileName: 'splitr-bill.png',
    subject: l10n.ourBill,
    wordsOnly: buildGroupShareText(
      splits: splits,
      currency: currency,
      billTotal: total,
      notAssigned: remaining,
      l10n: l10n,
    ),
    onSent: controller.markShared,
  );
}

typedef _Paper = Widget Function({required bool scrolls});

Future<void> _show(
  BuildContext context, {
  required _Paper paper,
  required String button,
  required String fileName,
  required String subject,
  required String wordsOnly,
  required VoidCallback onSent,
}) => showDialog<void>(
  context: context,
  barrierColor: slipBarrier,
  builder: (_) => _TicketPopup(
    paper: paper,
    button: button,
    fileName: fileName,
    subject: subject,
    wordsOnly: wordsOnly,
    onSent: onSent,
  ),
);

class _TicketPopup extends StatefulWidget {
  const _TicketPopup({
    required this.paper,
    required this.button,
    required this.fileName,
    required this.subject,
    required this.wordsOnly,
    required this.onSent,
  });

  final _Paper paper;
  final String button;
  final String fileName;
  final String subject;

  /// Sent in place of the picture, if it can't be drawn.
  final String wordsOnly;
  final VoidCallback onSent;

  @override
  State<_TicketPopup> createState() => _TicketPopupState();
}

class _TicketPopupState extends State<_TicketPopup> {
  bool _sending = false;

  /// Sends the whole ticket as a picture, with a link to the app.
  Future<void> _send(BuildContext buttonContext) async {
    if (_sending) return;
    final l10n = context.l10n;
    setState(() => _sending = true);
    HapticFeedback.lightImpact();
    // iPad shows the share sheet as a popover anchored to the button.
    final box = buttonContext.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    Uint8List? picture;
    try {
      picture = await ticketPicture(context, widget.paper(scrolls: false));
    } catch (error) {
      debugPrint('Ticket picture failed: $error');
    }
    try {
      final result = await SharePlus.instance.share(
        ShareParams(
          text: picture == null ? widget.wordsOnly : pictureMessage(l10n),
          subject: widget.subject,
          files: picture == null
              ? null
              : [XFile.fromData(picture, mimeType: 'image/png')],
          fileNameOverrides: picture == null ? null : [widget.fileName],
          sharePositionOrigin: origin,
        ),
      );
      if (result.status != ShareResultStatus.dismissed) widget.onSent();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    minimum: const EdgeInsets.symmetric(horizontal: 26, vertical: 20),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: const Icon(Icons.close),
                  color: Colors.white,
                ),
              ),
              Flexible(child: widget.paper(scrolls: true)),
              const SizedBox(height: 16),
              Builder(
                builder: (buttonContext) => FilledButton.icon(
                  onPressed: () => _send(buttonContext),
                  icon: const Icon(Icons.ios_share),
                  label: Text(widget.button, textAlign: TextAlign.center),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// As wide as a phone, so it fills the screen it's opened on.
const _pictureWidth = 390.0;

/// The picture of a ticket that gets sent, every line on it, on the app's
/// background.
Future<Uint8List> ticketPicture(BuildContext context, Widget paper) =>
    widgetPicture(
      pictureOf(context, paper),
      width: _pictureWidth,
      view: View.of(context),
    );

/// What the picture is drawn from. It is drawn outside the app's own tree,
/// so it brings along the app's theme and language.
@visibleForTesting
Widget pictureOf(BuildContext context, Widget paper) {
  final theme = Theme.of(context);
  return MediaQuery(
    data: const MediaQueryData(size: Size(_pictureWidth, 844)),
    child: Localizations.override(
      context: context,
      child: Directionality(
        textDirection: Directionality.of(context),
        child: Theme(
          data: theme,
          child: ColoredBox(
            color: theme.scaffoldBackgroundColor,
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: DefaultTextStyle(
                style: theme.textTheme.bodyMedium!,
                child: paper,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A ticket: the logo, whose it is and how much, then its lines. On screen
/// the lines scroll between the two ends; in the picture they are all there.
class TicketPaper extends StatefulWidget {
  const TicketPaper({
    super.key,
    required this.scrolls,
    this.face,
    required this.title,
    required this.amount,
    required this.lines,
  });

  final bool scrolls;
  final Widget? face;
  final String title;
  final String amount;
  final List<Widget> lines;

  @override
  State<TicketPaper> createState() => _TicketPaperState();
}

class _TicketPaperState extends State<TicketPaper> {
  bool _moreBelow = false;

  bool _check(ScrollMetrics metrics) {
    final more = metrics.extentAfter > 2;
    if (more != _moreBelow) {
      // Measured during layout: change on the next frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _moreBelow = more);
      });
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final face = widget.face;
    final lines = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, line) in widget.lines.indexed) ...[
            if (i > 0) const DashedRule(),
            line,
          ],
        ],
      ),
    );

    return ReceiptPaper(
      rounded: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 16),
          // Left to right in Arabic too: it's a drawing of the name.
          const Center(child: SplitrLogo()),
          const SizedBox(height: 12),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 22),
            child: DashedRule(color: leaderColor),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 14),
            child: Column(
              children: [
                if (face != null) ...[face, const SizedBox(height: 10)],
                Text(
                  widget.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.amount,
                    style: const TextStyle(
                      fontSize: 38,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 22),
            child: DashedRule(color: leaderColor),
          ),
          if (widget.scrolls)
            Flexible(
              child: NotificationListener<ScrollMetricsNotification>(
                onNotification: (n) => _check(n.metrics),
                child: NotificationListener<ScrollUpdateNotification>(
                  onNotification: (n) => _check(n.metrics),
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (rect) => LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black,
                        Colors.black,
                        _moreBelow ? Colors.transparent : Colors.black,
                      ],
                      stops: const [0, 0.85, 1],
                    ).createShader(rect),
                    child: SingleChildScrollView(
                      key: const ValueKey('ticket-lines'),
                      child: lines,
                    ),
                  ),
                ),
              ),
            )
          else ...[
            lines,
            const _GeneratedBy(),
          ],
          const SizedBox(height: 14),
        ],
      ),
    );
  }
}

/// The end of a sent picture: where it came from, with a code that opens the
/// App Store. On the picture itself because WhatsApp on iPhone drops the text
/// sent along with one.
class _GeneratedBy extends StatelessWidget {
  const _GeneratedBy();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 22),
    child: Column(
      children: [
        const DashedRule(color: leaderColor),
        const SizedBox(height: 16),
        Row(
          spacing: 16,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.l10n.generatedBySplitr,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    context.l10n.onTheAppStore,
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const AppStoreCode(),
          ],
        ),
        const SizedBox(height: 10),
      ],
    ),
  );
}

/// A line of a ticket.
class TicketRow extends StatelessWidget {
  const TicketRow({
    super.key,
    this.face,
    required this.label,
    this.detail,
    this.sharers = const [],
    this.initials = const {},
    this.amount,
  });

  final Widget? face;
  final String label;
  final String? detail;

  /// Whose faces come after the detail, with their [initials].
  final List<Person> sharers;
  final Map<String, String> initials;
  final String? amount;

  @override
  Widget build(BuildContext context) {
    final detail = this.detail;
    final amount = this.amount;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          ?face,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 15.5)),
                if (detail != null && detail.isNotEmpty)
                  Text.rich(
                    TextSpan(
                      text: detail,
                      children: [
                        if (sharers.isNotEmpty) ...[
                          const TextSpan(text: ' '),
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: _Sharers(sharers, initials),
                          ),
                        ],
                      ],
                    ),
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (amount != null)
            EndAmount(
              amount,
              share: 0.35,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }
}

/// Who shared an item: three faces at most, then "+4" for the rest.
class _Sharers extends StatelessWidget {
  const _Sharers(this.people, this.initials);

  static const _most = 3;
  static const _size = 20.0;

  final List<Person> people;
  final Map<String, String> initials;

  @override
  Widget build(BuildContext context) {
    final more = people.length - _most;
    return Semantics(
      label: [for (final p in people) p.name].join(context.l10n.listSeparator),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 3,
          children: [
            for (final person in people.take(_most))
              PersonFace(
                person: person,
                initials: initials[person.id] ?? '',
                size: _size,
              ),
            if (more > 0)
              Container(
                height: _size,
                constraints: const BoxConstraints(minWidth: _size),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(_size / 2),
                ),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    '+$more',
                    textDirection: TextDirection.ltr,
                    // It stays the faces' size whatever the text size.
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPurple,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
