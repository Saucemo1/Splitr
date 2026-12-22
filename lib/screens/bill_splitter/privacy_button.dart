import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';
import '../../services/privacy_policy.dart';

/// A quiet link to the privacy policy, which Apple asks for in the app.
class PrivacyButton extends StatelessWidget {
  const PrivacyButton({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    link: true,
    child: TextButton(
      onPressed: openPrivacyPolicy,
      style: TextButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ),
      child: Text(context.l10n.privacyPolicy),
    ),
  );
}
