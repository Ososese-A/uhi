import 'package:material_ui/material_ui.dart';
import 'package:uhi/components/uhi_buttons.dart';
import 'package:uhi/styles/uhi_colors.dart';
import 'package:uhi/styles/uhi_text.dart';

Widget uhiDialog ({required BuildContext context, required String title, required Widget content, required List<Widget> actions}) {
  return AlertDialog(
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: UhiColors.uhiViolet, width: 2)
    ),
    backgroundColor: UhiColors.uhiMintA,
    scrollable: true,
    title: Text(title, style: UhiText.titleText.copyWith(color: UhiColors.uhiViolet)),
    content: content,
    actionsAlignment: MainAxisAlignment.spaceBetween,
    actions: actions,
  );
}

/// Asks before doing something. Returns true if the lawyer confirmed.
Future<bool> confirm ({
      required BuildContext context,
      required String title,
      required String message,
      required String confirmTitle
  }) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (BuildContext dialogContext) {
      return uhiDialog(
        context: dialogContext,
        title: title,
        content: Text(message, style: UhiText.smallText.copyWith(color: UhiColors.uhiViolet, height: 1.5)),
        actions: [
          cancelBtn(title: "Cancel", onTap: () => Navigator.pop(dialogContext, false)),
          btn(title: confirmTitle, onTap: () => Navigator.pop(dialogContext, true)),
        ],
      );
    }
  );
  return answer == true;
}

void showUhiSnack ({required BuildContext context, required String message}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        backgroundColor: UhiColors.uhiViolet,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        content: Text(message, style: UhiText.smallText.copyWith(color: UhiColors.uhiMint)),
      )
    );
}
