import 'package:design_system/design_system.dart';
import 'package:flutter/widgets.dart';

typedef VenueHubHeritageItem = SjbHeritageHeaderItem;

const List<VenueHubHeritageItem> kVenueHubHeaderHeritageItems =
    kSjbHeritageHeaderItems;

typedef VenueHubHeritageLogos = SjbHeritageLogosRow;
typedef VenueHubHeaderTitleLockup = SjbHeritageTitleLockup;

Future<void> showVenueHubHeritageViewerDialog({
  required BuildContext context,
  required VenueHubHeritageItem item,
  FocusNode? restoreFocusNode,
}) {
  return showSjbHeritageViewerDialog(
    context: context,
    item: item,
    restoreFocusNode: restoreFocusNode,
  );
}
