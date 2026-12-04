import 'filter_set.dart';
import 'site_domain.dart';

/// Why a navigation to another site was stopped.
enum NavigationBlockReason {
  /// The user blocked this site → site pair before.
  userRule('You blocked this'),

  /// The destination is on a filter list (ad or popup network).
  filterList('On the ad list'),

  /// A new window to another site.
  popup('New window to another site'),

  /// The page moved to another site without a tap.
  noTap('Redirect without a tap');

  const NavigationBlockReason(this.label);
  final String label;
}

/// A main-frame navigation or a new window the page asked for.
typedef NavigationAttempt = ({
  Uri from,
  Uri to,
  bool isPopup,
  bool hasGesture,
  bool isServerRedirect,
});

/// Decides whether a page may take the user to another site. Null means
/// allow. Navigations the user starts in the app (address bar, history,
/// reader) never come here.
NavigationBlockReason? decideNavigation(
  NavigationAttempt attempt, {
  required FilterSet filters,
  required bool adBlockOn,
  required bool blockRedirects,
  required Map<(String, String), bool> userRules,
}) {
  final fromHost = attempt.from.host;
  final toHost = attempt.to.host;
  if (!const {'http', 'https'}.contains(attempt.to.scheme)) return null;
  if (fromHost.isEmpty || toHost.isEmpty) return null;
  final fromSite = siteOf(fromHost);
  final toSite = siteOf(toHost);
  if (fromSite == toSite) return null;

  final rule = userRules[(fromSite, toSite)];
  if (rule != null) return rule ? null : NavigationBlockReason.userRule;

  if (adBlockOn &&
      filters.matchNavigation(url: attempt.to, pageHost: fromHost) != null) {
    return NavigationBlockReason.filterList;
  }
  if (!blockRedirects) return null;
  if (attempt.isPopup) return NavigationBlockReason.popup;
  if (!attempt.hasGesture && !attempt.isServerRedirect) {
    return NavigationBlockReason.noTap;
  }
  return null;
}
