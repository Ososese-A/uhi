import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:uhi/components/uhi_buttons.dart';
import 'package:uhi/styles/uhi_colors.dart';
import 'package:uhi/styles/uhi_icons.dart';
import 'package:uhi/styles/uhi_text.dart';

PreferredSize defaultAppbar ({
      required BuildContext context,
      required String title,
      bool canGoBack = true,
      List<Widget> actions = const []
  }) {
  return PreferredSize(
    preferredSize: Size.fromHeight(kToolbarHeight),
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            canGoBack
                ? iconTapBtn(icon: UhiIcons.chevronBack, label: "Back", onTap: () => Navigator.maybePop(context))
                : SizedBox(width: 10),

            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: UhiText.titleText.copyWith(fontSize: 26),
              ),
            ),

            ...actions
          ],
        ),
      ),
    )
  );
}

/// The three-dot menu.
Widget moreMenuBtn ({required List<Map<String, String>> items, required ValueChanged<String> onSelected}) {
  return PopupMenuButton<String>(
    tooltip: "More",
    color: UhiColors.uhiMintA,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: UhiColors.uhiViolet, width: 2)
    ),
    onSelected: onSelected,
    itemBuilder: (context) => [
      for (final item in items)
        PopupMenuItem<String>(
          value: item["value"],
          child: Row(
            children: [
              SvgPicture.asset(item["icon"]!, height: 20),
              SizedBox(width: 12),
              Flexible(child: Text(item["title"]!, style: UhiText.smallText.copyWith(color: UhiColors.uhiViolet))),
            ],
          ),
        ),
    ],
    child: SizedBox(
      height: 48,
      width: 48,
      child: Padding(padding: EdgeInsets.all(12), child: SvgPicture.asset(UhiIcons.moreDots)),
    ),
  );
}
