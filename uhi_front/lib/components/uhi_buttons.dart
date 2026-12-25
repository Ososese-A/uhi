import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:uhi/styles/uhi_colors.dart';
import 'package:uhi/styles/uhi_text.dart';

Widget floatingBtn ({required VoidCallback onTap, required String icon, required String label}) {
  return Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        height: 68,
        width: 68,
        padding: EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: UhiColors.uhiViolet,
          shape: BoxShape.circle,
          border: Border.all(width: 2, color: UhiColors.uhiMint),
        ),
        child: SvgPicture.asset(icon, colorFilter: ColorFilter.mode(UhiColors.uhiMint, BlendMode.srcIn)),
      ),
    ),
  );
}

Widget iconTapBtn ({required String icon, required String label, required VoidCallback? onTap, Color color = UhiColors.uhiViolet}) {
  return Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: EdgeInsets.all(12),
        height: 48,
        width: 48,
        child: SvgPicture.asset(
          icon,
          colorFilter: ColorFilter.mode(onTap == null ? UhiColors.uhiVioletC : color, BlendMode.srcIn),
        ),
      ),
    ),
  );
}

/// A quiet text button.
Widget cancelBtn ({required String title, required VoidCallback? onTap}) {
  return TextButton(
    style: TextButton.styleFrom(minimumSize: Size(48, 48), foregroundColor: UhiColors.uhiViolet),
    onPressed: onTap,
    child: Text(
      title,
      style: UhiText.smallText.copyWith(
        decoration: TextDecoration.underline,
        decorationThickness: 2,
        color: UhiColors.uhiViolet
      ),
    ),
  );
}

/// The main button is violet, [isLight] ones are mint. [icon] is optional.
Widget btn ({required String title, required VoidCallback? onTap, String? icon, bool isLight = false, bool isLoading = false}) {
  final foreground = isLight ? UhiColors.uhiViolet : UhiColors.uhiMint;
  return ElevatedButton(
    style: ElevatedButton.styleFrom(
      elevation: 0,
      backgroundColor: isLight ? UhiColors.uhiMintD : UhiColors.uhiViolet,
      disabledBackgroundColor: isLight ? UhiColors.uhiVioletA : UhiColors.uhiVioletD,
      minimumSize: Size(48, 48),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: UhiColors.uhiViolet, width: 1.5)
      ),
      padding: EdgeInsets.symmetric(horizontal: 18, vertical: 12)
    ),
    onPressed: isLoading ? null : onTap,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (isLoading || icon != null) ...[
          SizedBox(
            height: 18,
            width: 18,
            child: isLoading
                ? CircularProgressIndicator(strokeWidth: 2, color: foreground)
                : SvgPicture.asset(icon!, colorFilter: ColorFilter.mode(foreground, BlendMode.srcIn))
          ),
          SizedBox(width: 10),
        ],
        Flexible(
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: UhiText.smallBoldText.copyWith(color: foreground),
          ),
        ),
      ],
    )
  );
}
