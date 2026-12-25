import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:uhi/components/uhi_buttons.dart';
import 'package:uhi/styles/uhi_colors.dart';
import 'package:uhi/styles/uhi_icons.dart';
import 'package:uhi/styles/uhi_text.dart';
import 'package:uhi/utils/uhi_chats.dart';
import 'package:uhi/utils/uhi_time.dart';

BoxDecoration _box ({bool isActive = false}) {
  return BoxDecoration(
    color: isActive ? UhiColors.uhiMintD : UhiColors.uhiMintA,
    borderRadius: BorderRadius.circular(8),
    border: Border.all(width: isActive ? 2 : 1, color: UhiColors.uhiViolet)
  );
}

/// New, Clients and Ignored on the home screen. [counts] are chats waiting for the lawyer.
Widget kindTabs ({required String active, required Map<String, int> counts, required ValueChanged<String> onTap}) {
  const titles = {"new": "New", "client": "Clients", "ignored": "Ignored"};
  return Container(
    padding: EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: UhiColors.uhiMintA,
      borderRadius: BorderRadius.circular(360),
      border: Border.all(width: 1.5, color: UhiColors.uhiViolet),
    ),
    child: Row(
      children: [
        for (final tab in titles.entries)
          Expanded(
            child: Semantics(
              button: true,
              selected: active == tab.key,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap(tab.key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: active == tab.key ? UhiColors.uhiViolet : Colors.transparent,
                    borderRadius: BorderRadius.circular(360),
                  ),
                  child: Text(
                    (counts[tab.key] ?? 0) > 0 ? "${tab.value} ${counts[tab.key]}" : tab.value,
                    style: UhiText.extraSmallText.copyWith(
                      fontWeight: FontWeight.w700,
                      color: active == tab.key ? UhiColors.uhiMint : UhiColors.uhiViolet
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

Widget chatTile ({required Map<String, dynamic> chat, required VoidCallback onTap}) {
  final isWaiting = chat["waiting_on"] == "lawyer" && chat["kind"] != "ignored";
  return Semantics(
    button: true,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        margin: EdgeInsets.only(bottom: 10),
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: _box(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    UhiChats.nameOf(chat),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: UhiText.titleText.copyWith(fontSize: 22),
                  ),
                ),
                SizedBox(width: 8),
                Text(
                  UhiTime.short(chat["last_message_at"]),
                  style: UhiText.extraSmallText.copyWith(color: UhiColors.uhiVioletD),
                ),
              ],
            ),
            SizedBox(height: 4),
            Text(
              (chat["last_message"] ?? "No messages yet").toString(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: UhiText.extraSmallText.copyWith(color: UhiColors.uhiVioletD, height: 1.4),
            ),
            if (isWaiting) ...[
              SizedBox(height: 8),
              statusLabel(title: "Waiting for you"),
            ],
          ],
        ),
      ),
    ),
  );
}

Widget statusLabel ({required String title}) {
  return Container(
    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: UhiColors.uhiViolet,
      borderRadius: BorderRadius.circular(360)
    ),
    child: Text(title, style: UhiText.extraSmallText.copyWith(color: UhiColors.uhiMint, fontSize: 11)),
  );
}

/// A choice, or a setting that is on or off.
Widget optionTile ({required String title, required String subtitle, required bool isActive, required VoidCallback onTap}) {
  return Semantics(
    button: true,
    selected: isActive,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        margin: EdgeInsets.only(bottom: 10),
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: _box(isActive: isActive),
        child: Row(
          children: [
            Container(
              height: 20,
              width: 20,
              padding: EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(width: 2, color: UhiColors.uhiViolet)
              ),
              child: isActive
                  ? Container(decoration: BoxDecoration(shape: BoxShape.circle, color: UhiColors.uhiViolet))
                  : null,
            ),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: UhiText.smallBoldText),
                  SizedBox(height: 2),
                  Text(subtitle, style: UhiText.extraSmallText.copyWith(color: UhiColors.uhiVioletD, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A row in Settings that opens another screen.
Widget linkTile ({required String title, required String subtitle, required String icon, required VoidCallback onTap}) {
  return Semantics(
    button: true,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        margin: EdgeInsets.only(bottom: 10),
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: _box(),
        child: Row(
          children: [
            SvgPicture.asset(icon, height: 22),
            SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: UhiText.smallBoldText),
                  SizedBox(height: 2),
                  Text(subtitle, style: UhiText.extraSmallText.copyWith(color: UhiColors.uhiVioletD, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A note at the top of a screen, with an optional action.
Widget noticeBox ({required String message, String icon = UhiIcons.warning, List<Widget> actions = const []}) {
  return Container(
    width: double.infinity,
    margin: EdgeInsets.only(bottom: 10),
    padding: EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: BoxDecoration(
      color: UhiColors.uhiMintD,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(width: 1.5, color: UhiColors.uhiViolet)
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SvgPicture.asset(icon, height: 18),
            SizedBox(width: 10),
            Expanded(child: Text(message, style: UhiText.extraSmallText.copyWith(height: 1.5))),
          ],
        ),
        if (actions.isNotEmpty) ...[
          SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 8, children: actions),
        ],
      ],
    ),
  );
}

const Map<String, String> _statuses = {
  "sending": "Sending",
  "sent": "Sent",
  "delivered": "Delivered",
  "read": "Read",
  "failed": "Not sent",
  "uncertain": "May not have been sent. Check WhatsApp before sending it again.",
};

Widget messageBubble ({required Map<String, dynamic> message}) {
  final isMine = message["direction"] == "out";
  final attachment = message["attachment"];
  final text = (message["text"] ?? "").toString();
  final foreground = isMine ? UhiColors.uhiMint : UhiColors.uhiViolet;
  final details = [
    UhiTime.clock((DateTime.tryParse(message["sent_at"] ?? "") ?? DateTime.now()).toLocal()),
    if (message["source"] == "notice") "Closed notice",
    if (message["source"] == "phone") "From your phone",
    if (isMine && _statuses.containsKey(message["status"])) _statuses[message["status"]]!,
  ].join("  ·  ");

  return Align(
    alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
    child: FractionallySizedBox(
      widthFactor: 0.84,
      child: Align(
        alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: EdgeInsets.only(bottom: 8),
          padding: EdgeInsets.fromLTRB(14, 10, 14, 8),
          decoration: BoxDecoration(
            color: isMine ? UhiColors.uhiViolet : UhiColors.uhiMintA,
            border: Border.all(color: UhiColors.uhiViolet),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(14),
              topRight: Radius.circular(14),
              bottomLeft: Radius.circular(isMine ? 14 : 2),
              bottomRight: Radius.circular(isMine ? 2 : 14),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (attachment is Map || (text.isEmpty && message["type"] != "text"))
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    "[${(attachment is Map ? attachment["filename"] : null) ?? message["type"]}]  Open it in WhatsApp",
                    style: UhiText.extraSmallText.copyWith(color: foreground, fontWeight: FontWeight.w700, height: 1.4),
                  ),
                ),
              if (text.isNotEmpty)
                SelectableText(text, style: UhiText.smallText.copyWith(color: foreground, height: 1.45)),
              SizedBox(height: 4),
              Text(
                details,
                style: UhiText.extraSmallText.copyWith(
                  fontSize: 11,
                  color: isMine ? UhiColors.uhiVioletA : UhiColors.uhiVioletD
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget dayLabel ({required String title}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Text(
      title,
      textAlign: TextAlign.center,
      style: UhiText.extraSmallText.copyWith(color: UhiColors.uhiVioletD, fontWeight: FontWeight.w700),
    ),
  );
}

/// One downloadable AI model in Settings.
Widget modelTile ({
      required Map<String, dynamic> model,
      required bool isInstalled,
      required bool isSelected,
      required bool isBusy,
      int? progress,
      required VoidCallback onDownload,
      required VoidCallback onCancel,
      required VoidCallback onUse,
      required VoidCallback onDelete
  }) {
  return Container(
    margin: EdgeInsets.only(bottom: 10),
    padding: EdgeInsets.all(14),
    decoration: _box(isActive: isInstalled && isSelected),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text("${model["name"]}  ·  ${model["size"]}", style: UhiText.smallBoldText)),
            if (isInstalled) statusLabel(title: isSelected ? "In use" : "Downloaded"),
          ],
        ),
        SizedBox(height: 4),
        Text(model["about"], style: UhiText.extraSmallText.copyWith(color: UhiColors.uhiVioletD, height: 1.4)),
        SizedBox(height: 12),
        if (progress != null) ...[
          LinearProgressIndicator(
            value: progress / 100,
            minHeight: 8,
            color: UhiColors.uhiViolet,
            backgroundColor: UhiColors.uhiVioletA,
            borderRadius: BorderRadius.circular(8),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text("Downloading $progress%", style: UhiText.extraSmallText),
              cancelBtn(title: "Cancel", onTap: onCancel),
            ],
          ),
        ]
        else if (isInstalled)
          Row(
            children: [
              if (!isSelected) btn(title: "Use this model", onTap: onUse),
              Spacer(),
              iconTapBtn(icon: UhiIcons.delete, label: "Delete ${model["name"]}", onTap: onDelete),
            ],
          )
        else
          btn(title: "Download ${model["size"]}", icon: UhiIcons.chip, onTap: isBusy ? null : onDownload),
      ],
    ),
  );
}
