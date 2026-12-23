import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../services/app_language.dart';

/// A globe that switches between English and Arabic. It sits at the same
/// spot in both languages, so a second tap switches back.
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key});

  @override
  Widget build(BuildContext context) {
    final language = AppLanguageScope.maybeOf(context);
    if (language == null) return const SizedBox.shrink();
    return IconButton(
      onPressed: language.toggle,
      tooltip: context.l10n.switchLanguageLabel,
      color: Theme.of(context).colorScheme.primary,
      icon: const Icon(Icons.language),
    );
  }
}
