import 'package:material_ui/material_ui.dart';
import 'package:uhi/styles/uhi_colors.dart';
import 'package:uhi/styles/uhi_text.dart';

Widget labelledField ({
      required String label,
      required TextEditingController controller,
      String? hint,
      String? error,
      bool obscure = false,
      Widget? trailing,
      TextInputType keyboardType = TextInputType.text,
      TextCapitalization capitalization = TextCapitalization.none,
      Iterable<String>? autofillHints,
      int maxLines = 1,
      int? maxLength
  }) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: UhiText.smallBoldText),

        SizedBox(height: 8),

        Container(
          padding: const EdgeInsets.only(left: 16, right: 4),
          decoration: BoxDecoration(
            color: UhiColors.uhiMintA,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: UhiColors.uhiViolet,
              width: error == null ? 1.5 : 2.5
            )
          ),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  label: label,
                  child: TextField(
                    controller: controller,
                    obscureText: obscure,
                    autocorrect: false,
                    enableSuggestions: !obscure,
                    keyboardType: maxLines > 1 ? TextInputType.multiline : keyboardType,
                    textCapitalization: capitalization,
                    autofillHints: autofillHints,
                    maxLines: maxLines,
                    maxLength: maxLength,
                    style: UhiText.smallText,
                    cursorColor: UhiColors.uhiViolet,
                    decoration: InputDecoration(
                      hintText: hint,
                      hintStyle: UhiText.smallText.copyWith(color: UhiColors.uhiVioletC),
                      border: InputBorder.none,
                      counterText: "",
                      contentPadding: EdgeInsets.symmetric(vertical: 14),
                      isDense: true
                    ),
                  ),
                ),
              ),
              trailing ?? SizedBox(height: 48),
            ],
          ),
        ),

        if (error != null) fieldError(error),
      ],
    ),
  );
}

Widget fieldError (String message) {
  return Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text("! $message", style: UhiText.extraSmallText.copyWith(fontWeight: FontWeight.w700)),
  );
}
