import 'package:material_ui/material_ui.dart';

import '../../core/navigation/site_rule_hooks.dart';
import 'widgets/picker_bar.dart';

/// The picker bar, handed to the browser by the app layer.
final SiteRuleHooks siteRuleHooks = SiteRuleHooks(
  pickerBar:
      ({
        required String tabId,
        required String pageUrl,
        required bool isPrivate,
        required void Function() onClose,
      }) => PickerBar(
        key: ValueKey('picker-$tabId-$pageUrl'),
        tabId: tabId,
        pageUrl: pageUrl,
        isPrivate: isPrivate,
        onClose: onClose,
      ),
);
