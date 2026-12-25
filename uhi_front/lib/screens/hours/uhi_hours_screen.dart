import 'package:material_ui/material_ui.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:uhi/components/uhi_appbars.dart';
import 'package:uhi/components/uhi_buttons.dart';
import 'package:uhi/components/uhi_scaffold.dart';
import 'package:uhi/components/uhi_text_fields.dart';
import 'package:uhi/components/uhi_tiles.dart';
import 'package:uhi/styles/uhi_colors.dart';
import 'package:uhi/styles/uhi_icons.dart';
import 'package:uhi/styles/uhi_text.dart';
import 'package:uhi/utils/uhi_api.dart';
import 'package:uhi/utils/uhi_chats.dart';
import 'package:uhi/utils/uhi_time.dart';

/// Opening and closing times, and the notice clients get while the office is closed.
class UhiHoursScreen extends StatefulWidget {
  final bool isSetup;

  const UhiHoursScreen({super.key, required this.isSetup});

  @override
  State<UhiHoursScreen> createState() => _UhiHoursScreenState();
}

class _UhiHoursScreenState extends State<UhiHoursScreen> {
  final notice = TextEditingController();
  Map<String, dynamic> days = {};
  String zone = "";
  String phoneZone = "";
  bool isNoticeOn = true;
  bool isLoading = true;
  bool isSaving = false;
  String error = "";
  Map<String, String> fields = {};

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    notice.dispose();
    super.dispose();
  }

  Future<void> load () async {
    setState(() {
      error = "";
    });
    try {
      phoneZone = (await FlutterTimezone.getLocalTimezone()).identifier;
    } catch (_) {}
    try {
      final me = await UhiChats.me();
      if (!mounted) return;
      final office = me["office"] as Map;
      setState(() {
        days = {for (final day in UhiTime.days) day: office["days"][day]};
        zone = widget.isSetup && phoneZone.isNotEmpty ? phoneZone : office["timezone"];
        notice.text = office["notice"];
        isNoticeOn = office["notice_enabled"];
        isLoading = false;
      });
    } on UhiException catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.message;
      });
    }
  }

  Future<void> pickTime (String day, String edge) async {
    final parts = days[day][edge].split(":");
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
      helpText: "${UhiTime.dayNames[day]}: ${edge == "open" ? "opens" : "closes"} at"
    );
    if (picked == null || !mounted) return;
    setState(() {
      days[day] = {...days[day], edge: UhiTime.clock(DateTime(2000, 1, 1, picked.hour, picked.minute))};
    });
  }

  Future<void> save () async {
    setState(() {
      isSaving = true;
      error = "";
      fields = {};
    });
    try {
      await UhiChats.saveOffice({
        "timezone": zone,
        "days": days,
        "notice_enabled": isNoticeOn,
        "notice": notice.text.trim(),
      });
      if (mounted) Navigator.pop(context);
    } on UhiException catch (e) {
      if (!mounted) return;
      setState(() {
        isSaving = false;
        error = e.message;
        fields = e.fields;
      });
    }
  }

  Widget timeBtn (String day, String edge) {
    return Semantics(
      button: true,
      label: "${UhiTime.dayNames[day]} ${edge == "open" ? "opening" : "closing"} time",
      child: GestureDetector(
        onTap: () => pickTime(day, edge),
        child: Container(
          height: 44,
          width: 68,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: UhiColors.uhiMintA,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: UhiColors.uhiViolet)
          ),
          child: Text(days[day][edge], style: UhiText.smallText),
        ),
      ),
    );
  }

  Widget dayRow (String day) {
    final isOpen = days[day] != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Semantics(
            label: "Open on ${UhiTime.dayNames[day]}",
            child: Switch(
              value: isOpen,
              activeTrackColor: UhiColors.uhiViolet,
              activeThumbColor: UhiColors.uhiMint,
              inactiveTrackColor: UhiColors.uhiMintA,
              inactiveThumbColor: UhiColors.uhiVioletD,
              onChanged: (value) => setState(() {
                days[day] = value ? {"open": "09:00", "close": "17:00"} : null;
              }),
            ),
          ),
          SizedBox(width: 8),
          Expanded(child: Text(UhiTime.dayNames[day]!.substring(0, 3), style: UhiText.smallBoldText)),
          if (isOpen) ...[
            timeBtn(day, "open"),
            Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Text("to", style: UhiText.extraSmallText)),
            timeBtn(day, "close"),
          ]
          else
            SizedBox(height: 44, child: Center(child: Text("Closed", style: UhiText.smallText.copyWith(color: UhiColors.uhiVioletD)))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return UhiScaffold(
      appBar: defaultAppbar(context: context, title: "Office hours", canGoBack: !widget.isSetup),
      body: ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 40),
        children: [
          if (isLoading && error.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 60),
              child: Center(child: CircularProgressIndicator(color: UhiColors.uhiViolet)),
            ),
          if (!isLoading) ...[
            for (final day in UhiTime.days) dayRow(day),
            if (fields["days"] != null) fieldError(fields["days"]!),
            SizedBox(height: 8),
            Text("Times are in $zone.", style: UhiText.extraSmallText.copyWith(color: UhiColors.uhiVioletD)),
            if (phoneZone.isNotEmpty && phoneZone != zone)
              cancelBtn(
                title: "Use this phone's time zone, $phoneZone",
                onTap: () => setState(() {
                  zone = phoneZone;
                })
              ),
            if (fields["timezone"] != null) fieldError(fields["timezone"]!),
            SizedBox(height: 18),
            optionTile(
              title: "Send a closed notice",
              subtitle: "When a client or new person writes while you are closed, they get your own words below, once per closed period. Uhi sends nothing else by itself.",
              isActive: isNoticeOn,
              onTap: () => setState(() {
                isNoticeOn = !isNoticeOn;
              })
            ),
            SizedBox(height: 4),
            labelledField(
              label: "Closed notice",
              controller: notice,
              error: fields["notice"],
              capitalization: TextCapitalization.sentences,
              maxLines: 4,
              maxLength: 1000
            ),
          ],
          if (error.isNotEmpty) noticeBox(message: error),
          if (!isLoading)
            btn(title: widget.isSetup ? "Save and open Uhi" : "Save", isLoading: isSaving, onTap: save)
          else if (error.isNotEmpty)
            btn(title: "Try again", icon: UhiIcons.refresh, onTap: load),
          if (widget.isSetup) cancelBtn(title: "Do this later", onTap: () => Navigator.pop(context)),
        ],
      ),
    );
  }
}
