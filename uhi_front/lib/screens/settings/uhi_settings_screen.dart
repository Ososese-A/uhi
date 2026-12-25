import 'package:material_ui/material_ui.dart';
import 'package:uhi/components/uhi_appbars.dart';
import 'package:uhi/components/uhi_buttons.dart';
import 'package:uhi/components/uhi_dialogs.dart';
import 'package:uhi/components/uhi_scaffold.dart';
import 'package:uhi/components/uhi_text_fields.dart';
import 'package:uhi/components/uhi_tiles.dart';
import 'package:uhi/styles/uhi_colors.dart';
import 'package:uhi/styles/uhi_icons.dart';
import 'package:uhi/styles/uhi_text.dart';
import 'package:uhi/utils/uhi_ai.dart';
import 'package:uhi/utils/uhi_api.dart';
import 'package:uhi/utils/uhi_chats.dart';
import 'package:uhi/utils/uhi_routes.dart';
import 'package:uhi/utils/uhi_storage.dart';
import 'package:uhi/utils/uhi_time.dart';

class UhiSettingsScreen extends StatefulWidget {
  const UhiSettingsScreen({super.key});

  @override
  State<UhiSettingsScreen> createState() => _UhiSettingsScreenState();
}

class _UhiSettingsScreenState extends State<UhiSettingsScreen> {
  Map<String, dynamic>? me;
  Map<String, dynamic>? usage;
  Map<String, bool> installed = {};
  String aiModel = "small";
  String aiMessage = "";
  String error = "";

  @override
  void initState() {
    super.initState();
    UhiAi.downloadProgress.addListener(onProgress);
    UhiChats.changes.addListener(showSaved);
    load();
  }

  @override
  void dispose() {
    UhiAi.downloadProgress.removeListener(onProgress);
    UhiChats.changes.removeListener(showSaved);
    super.dispose();
  }

  void onProgress () {
    if (mounted) setState(() {});
  }

  Future<void> showSaved () async {
    final saved = await UhiChats.savedMe();
    if (!mounted || saved == null) return;
    setState(() {
      me = saved;
    });
  }

  Future<void> load () async {
    await showSaved();
    checkInstalled();
    try {
      final account = await UhiChats.me();
      final used = await UhiChats.usage();
      if (!mounted) return;
      setState(() {
        me = account;
        usage = used;
      });
    } on UhiException catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.message;
      });
    }
  }

  // ------------------------------------------------------------------- AI --

  Future<void> checkInstalled () async {
    final key = await UhiAi.selectedKey();
    final found = <String, bool>{};
    for (final model in UhiAi.models.keys) {
      try {
        found[model] = await UhiAi.isInstalled(model);
      } catch (_) {
        found[model] = false;
      }
    }
    if (!mounted) return;
    setState(() {
      aiModel = key;
      installed = found;
    });
  }

  Future<void> useModel (String key) async {
    await UhiStorage.saveSetting("aiModel", key);
    if (!mounted) return;
    setState(() {
      aiModel = key;
    });
  }

  Future<void> download (String key) async {
    setState(() {
      aiMessage = "Downloading in the background. You can leave Uhi, and a notification tells you when it is done.";
    });
    String message;
    try {
      await UhiAi.download(key);
      await UhiStorage.saveSetting("aiModel", key);
      message = "${UhiAi.nameFor(key)} is ready. Open a chat to use it.";
    } catch (e) {
      debugPrint("Uhi model download: $e");
      message = e.toString().contains("ancel")
          ? "Download cancelled."
          : "The download stopped. Check your connection and free space, then tap Download again.";
    }
    if (!mounted) return;
    setState(() {
      aiMessage = message;
    });
    await checkInstalled();
  }

  Future<void> deleteModel (String key) async {
    final isSure = await confirm(
      context: context,
      title: "Delete model?",
      message: "${UhiAi.nameFor(key)} (${UhiAi.models[key]!["size"]}) is removed from this phone. You can download it again later.",
      confirmTitle: "Delete"
    );
    if (!isSure) return;
    try {
      await UhiAi.delete(key);
    } catch (e) {
      debugPrint("Uhi model delete: $e");
      if (mounted) showUhiSnack(context: context, message: "The model could not be deleted. Close Uhi and try again.");
    }
    await checkInstalled();
  }

  // -------------------------------------------------------------- account --

  Future<void> change (Map<String, dynamic> fields) async {
    try {
      await UhiChats.updateMe(fields);
    } on UhiException catch (e) {
      if (mounted) showUhiSnack(context: context, message: e.message);
    }
  }

  Future<void> togglePaid () async {
    final isOn = me!["allow_paid_messages"] == true;
    if (!isOn) {
      final isSure = await confirm(
        context: context,
        title: "Allow paid replies?",
        message: "WhatsApp charges for each reply after the free ones. The price depends on the country, and is about one US cent or less in Nigeria.",
        confirmTitle: "Allow"
      );
      if (!isSure) return;
    }
    await change({"allow_paid_messages": !isOn});
  }

  Future<void> signOut () async {
    final isSure = await confirm(
      context: context,
      title: UhiApi.isDemo ? "Leave the samples?" : "Sign out?",
      message: "The chats saved on this phone are removed. Downloaded AI models stay.",
      confirmTitle: UhiApi.isDemo ? "Leave" : "Sign out"
    );
    if (isSure) await UhiApi.logout();
  }

  void showDeleteDialog () {
    final password = TextEditingController();
    String? problem;
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) => uhiDialog(
            context: dialogContext,
            title: "Delete account?",
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Your account, contacts and messages in Uhi are deleted for good. Your chats in WhatsApp are not touched.",
                  style: UhiText.smallText.copyWith(height: 1.5),
                ),
                SizedBox(height: 16),
                labelledField(label: "Your password", controller: password, obscure: true, error: problem),
              ],
            ),
            actions: [
              cancelBtn(title: "Keep it", onTap: () => Navigator.pop(dialogContext)),
              btn(
                title: "Delete",
                onTap: () async {
                  try {
                    await UhiApi.deleteAccount(password.text);
                  } on UhiException catch (e) {
                    if (!dialogContext.mounted) return;
                    setDialogState(() {
                      problem = e.message;
                    });
                  }
                }
              ),
            ],
          ),
        );
      }
    );
  }

  // -------------------------------------------------------------- widgets --

  Widget sectionTitle (String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 10),
      child: Text(title, style: UhiText.titleText.copyWith(fontSize: 24)),
    );
  }

  Widget explain (String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(text, style: UhiText.extraSmallText.copyWith(color: UhiColors.uhiVioletD, height: 1.6)),
    );
  }

  String get numberLine {
    final number = me!["number"];
    if (number == null) return "Not chosen yet";
    return "${number["phone"]}, ${number["connected"] == true ? "connected" : "not connected yet"}";
  }

  @override
  Widget build(BuildContext context) {
    return UhiScaffold(
      appBar: defaultAppbar(context: context, title: "Settings"),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          if (error.isNotEmpty) noticeBox(message: error),

          if (me != null) ...[
            sectionTitle("Office"),
            linkTile(
              title: "Office hours",
              subtitle: UhiTime.officeLine(me!["office"], DateTime.now()),
              icon: UhiIcons.clock,
              onTap: () => Navigator.pushNamed(context, UhiRoutes.hours, arguments: UhiRouteArguments.setup(isSetup: false))
            ),
            linkTile(
              title: "WhatsApp number",
              subtitle: numberLine,
              icon: UhiIcons.phone,
              onTap: () => Navigator.pushNamed(context, UhiRoutes.number, arguments: UhiRouteArguments.setup(isSetup: false))
            ),
          ],

          sectionTitle("Offline AI"),
          explain(
            "Summarises chats and drafts replies on this phone. Your clients' messages are never sent to an AI company, "
            "and nothing goes to a client until you send it. Download a model once, on Wi-Fi if you can. "
            "It works best on a recent phone with 8 GB of memory or more."
          ),
          for (final model in UhiAi.models.entries)
            modelTile(
              model: model.value,
              isInstalled: installed[model.key] == true,
              isSelected: aiModel == model.key,
              isBusy: UhiAi.downloadProgress.value != null,
              progress: UhiAi.downloadingKey == model.key ? UhiAi.downloadProgress.value : null,
              onDownload: () => download(model.key),
              onCancel: UhiAi.cancelDownload,
              onUse: () => useModel(model.key),
              onDelete: () => deleteModel(model.key)
            ),
          if (aiMessage.isNotEmpty) explain(aiMessage),

          if (usage != null && me != null) ...[
            sectionTitle("This month"),
            explain(
              "${usage!["chats"]} chats.\n"
              "${usage!["messages_sent"]} of ${usage!["free_messages"]} free replies used. Messages from clients are always free."
            ),
            optionTile(
              title: "Allow paid replies",
              subtitle: "Off: Uhi stops sending when the free replies run out.",
              isActive: me!["allow_paid_messages"] == true,
              onTap: togglePaid
            ),
          ],

          if (me != null) ...[
            sectionTitle("Account"),
            if (!UhiApi.isDemo) ...[
              explain("${me!["name"]}\n${me!["email"]}"),
              optionTile(
                title: "List me in the lawyer directory",
                subtitle: "The directory is not open yet. When it is, only lawyers who switch this on are shown.",
                isActive: me!["directory_consent"] == true,
                onTap: () => change({"directory_consent": me!["directory_consent"] != true})
              ),
            ],
            btn(title: UhiApi.isDemo ? "Leave the samples" : "Sign out", isLight: true, onTap: signOut),
            if (!UhiApi.isDemo) cancelBtn(title: "Delete my account", onTap: showDeleteDialog),
          ],
        ],
      ),
    );
  }
}
