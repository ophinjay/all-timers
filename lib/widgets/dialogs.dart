import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'blocks_widgets.dart';

class BlocksDialog extends StatelessWidget {
  const BlocksDialog({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: BlocksColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: child,
        ),
      ),
    );
  }
}

/// Asks before doing something that can't be undone.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => BlocksDialog(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: BlocksType.display(26, 32),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: BlocksType.body(16, 24, color: BlocksColors.inkMuted),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: OutlinedPillButton(
                  label: 'Cancel',
                  onPressed: () => Navigator.of(context).pop(false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: PillButton(
                  label: action,
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  return confirmed ?? false;
}

/// Shows a form in a dialog on desktop, or a sheet on a phone.
void showForm(BuildContext context, Widget form) {
  if (MediaQuery.sizeOf(context).width >= wideLayoutWidth) {
    showDialog<void>(
      context: context,
      builder: (_) => BlocksDialog(child: form),
    );
    return;
  }
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: BlocksColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) => SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        24,
        20,
        32 + MediaQuery.viewInsetsOf(sheetContext).bottom,
      ),
      child: form,
    ),
  );
}

/// Makes a request, telling the user what couldn't be done if it fails.
/// Returns whether it worked.
Future<bool> tryOrTell(
  BuildContext context,
  Future<void> Function() request, {
  required String failure,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await request();
    return true;
  } catch (_) {
    messenger.showSnackBar(
      SnackBar(content: Text('$failure Check your connection and try again.')),
    );
    return false;
  }
}

/// Closes the page that [context] is in, and any menu or dialog it has open.
void closePage(BuildContext context) {
  if (!context.mounted) return;
  final route = ModalRoute.of(context);
  if (route == null || !route.isActive || route.isFirst) return;
  Navigator.of(context)
    ..popUntil((other) => other == route)
    ..pop();
}
