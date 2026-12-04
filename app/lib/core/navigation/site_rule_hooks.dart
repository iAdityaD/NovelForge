import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The "Fix this page" picker bar for the browser without features
/// importing each other (ARCHITECTURE.md, module rules). The app layer
/// provides it.
class SiteRuleHooks {
  const SiteRuleHooks({required this.pickerBar});

  /// The bar that drives the picker in [tabId]'s page; [onClose] runs when
  /// the user saves or cancels.
  final Widget Function({
    required String tabId,
    required String pageUrl,
    required bool isPrivate,
    required VoidCallback onClose,
  })
  pickerBar;
}

/// Set by the app (`app/app.dart`); null where no picker is wired, such as
/// isolated widget tests.
final siteRuleHooksProvider = Provider<SiteRuleHooks?>(
  (ref) => null,
  dependencies: const [],
);
