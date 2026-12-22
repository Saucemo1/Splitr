import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../services/app_language.dart';

/// Switches between English and Arabic. Shows the language it switches to,
/// written in that language, as iOS does.
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key});

  @override
  Widget build(BuildContext context) {
    final language = AppLanguageScope.maybeOf(context);
    if (language == null) return const SizedBox.shrink();
    return Semantics(
      label: context.l10n.switchLanguageLabel,
      button: true,
      excludeSemantics: true,
      onTap: language.toggle,
      child: TextButton(
        onPressed: language.toggle,
        child: Text(context.l10n.switchLanguage),
      ),
    );
  }
}
