import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:uhi/components/uhi_buttons.dart';
import 'package:uhi/components/uhi_dialogs.dart';
import 'package:uhi/components/uhi_scaffold.dart';
import 'package:uhi/components/uhi_text_fields.dart';
import 'package:uhi/components/uhi_tiles.dart';
import 'package:uhi/styles/uhi_colors.dart';
import 'package:uhi/styles/uhi_icons.dart';
import 'package:uhi/styles/uhi_text.dart';
import 'package:uhi/utils/uhi_api.dart';
import 'package:uhi/utils/uhi_chats.dart';
import 'package:uhi/utils/uhi_routes.dart';
import 'package:uhi/utils/uhi_time.dart';

/// The home screen: everyone who has written, sorted into new, clients and ignored.
class Uhi extends StatefulWidget {
  const Uhi({super.key});

  @override
  State<Uhi> createState() => _UhiState();
}

class _UhiState extends State<Uhi> with WidgetsBindingObserver {
  static const Duration _refreshEvery = Duration(seconds: 20);

  Timer? _timer;
  bool _isRefreshing = false;
  bool isLoading = true;
  String tab = "new";
  String error = "";
  Map<String, dynamic>? me;
  List<Map<String, dynamic>> chats = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    UhiChats.changes.addListener(showSaved);
    startUp();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    UhiChats.changes.removeListener(showSaved);
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState (AppLifecycleState state) {
    _timer?.cancel();
    if (state != AppLifecycleState.resumed) return;
    refresh();
    startTimer();
  }

  void startTimer () {
    _timer?.cancel();
    _timer = Timer.periodic(_refreshEvery, (_) => refresh());
  }

  Future<void> startUp () async {
    await showSaved();
    startTimer();
    await refresh();
  }

  Future<void> showSaved () async {
    final savedMe = await UhiChats.savedMe();
    final savedChats = await UhiChats.savedChats();
    if (!mounted) return;
    setState(() {
      me = savedMe ?? me;
      chats = savedChats;
      if (chats.isNotEmpty) isLoading = false;
    });
  }

  Future<void> refresh () async {
    if (_isRefreshing) return;
    _isRefreshing = true;
    try {
      final account = await UhiChats.me();
      final loaded = await UhiChats.loadChats();
      if (!mounted) return;
      setState(() {
        me = account;
        chats = loaded;
        error = "";
        isLoading = false;
      });
    } on UhiException catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.isOffline && chats.isNotEmpty ? "No connection. These are the chats Uhi last saw." : e.message;
        isLoading = false;
      });
    } finally {
      _isRefreshing = false;
    }
  }

  void openChat (String chatId) {
    Navigator.pushNamed(
      context,
      UhiRoutes.chat,
      arguments: UhiRouteArguments.chat(chatId: chatId)
    );
  }

  void showAddDialog () {
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) => _AddPersonDialog(
        kind: tab,
        onAdded: (chat) {
          setState(() {
            tab = chat["kind"];
          });
          if (chat["kind"] != "ignored") openChat(chat["id"]);
        }
      )
    );
  }

  String get emptyText {
    if (tab == "new") return "Nobody new.\n\nPeople who write for the first time appear here, until you mark them as a client or ignore them.";
    if (tab == "client") return "No clients yet.\n\nOpen a new chat and mark the person as a client, or tap + to add one.";
    return "Nobody is ignored.\n\nMessages from people you ignore are never saved in Uhi.";
  }

  @override
  Widget build(BuildContext context) {
    final shown = chats.where((chat) => chat["kind"] == tab).toList();
    final counts = {
      for (final kind in ["new", "client"])
        kind: chats.where((chat) => chat["kind"] == kind && chat["waiting_on"] == "lawyer").length,
    };

    return UhiScaffold(
      body: RefreshIndicator(
        color: UhiColors.uhiViolet,
        backgroundColor: UhiColors.uhiMintA,
        onRefresh: refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 110),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: Text("Uhi", style: UhiText.logoText)),
                iconTapBtn(
                  icon: UhiIcons.settings,
                  label: "Settings",
                  onTap: () => Navigator.pushNamed(context, UhiRoutes.settings)
                ),
              ],
            ),
            Text(
              me == null ? "" : UhiTime.officeLine(me!["office"], DateTime.now()),
              style: UhiText.extraSmallText.copyWith(color: UhiColors.uhiVioletD),
            ),
            SizedBox(height: 16),
            kindTabs(
              active: tab,
              counts: counts,
              onTap: (value) => setState(() {
                tab = value;
              })
            ),
            SizedBox(height: 16),
            if (UhiApi.isDemo)
              noticeBox(message: "These are sample messages. Nothing is sent to anyone.", icon: UhiIcons.phone),
            if (error.isNotEmpty) noticeBox(message: error),
            if (isLoading)
              Padding(
                padding: const EdgeInsets.only(top: 60),
                child: Center(child: CircularProgressIndicator(color: UhiColors.uhiViolet)),
              )
            else if (shown.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Text(
                  emptyText,
                  textAlign: TextAlign.center,
                  style: UhiText.smallText.copyWith(color: UhiColors.uhiVioletD, height: 1.5),
                ),
              ),
            for (final chat in shown) chatTile(chat: chat, onTap: () => openChat(chat["id"])),
          ],
        ),
      ),
      floatingActionButton: floatingBtn(icon: UhiIcons.add, label: "Add a person", onTap: showAddDialog),
    );
  }
}

/// Adds someone before they write, as a client or to ignore them from the start.
class _AddPersonDialog extends StatefulWidget {
  final String kind;
  final ValueChanged<Map<String, dynamic>> onAdded;

  const _AddPersonDialog({required this.kind, required this.onAdded});

  @override
  State<_AddPersonDialog> createState() => _AddPersonDialogState();
}

class _AddPersonDialogState extends State<_AddPersonDialog> {
  final name = TextEditingController();
  final phone = TextEditingController();
  late String kind = widget.kind == "ignored" ? "ignored" : "client";
  bool isSaving = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  Future<void> save () async {
    setState(() {
      isSaving = true;
      error = null;
    });
    try {
      final chat = await UhiChats.addPerson(phone: phone.text, name: name.text, kind: kind);
      if (!mounted) return;
      Navigator.pop(context);
      widget.onAdded(chat);
    } on UhiException catch (e) {
      if (!mounted) return;
      setState(() {
        isSaving = false;
        error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return uhiDialog(
      context: context,
      title: "Add a person",
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          labelledField(label: "Name", controller: name, capitalization: TextCapitalization.words, maxLength: 120),
          labelledField(label: "Phone number", controller: phone, hint: "+234 801 234 5678", error: error, keyboardType: TextInputType.phone),
          optionTile(
            title: "Client",
            subtitle: "Their messages are kept in Uhi.",
            isActive: kind == "client",
            onTap: () => setState(() {
              kind = "client";
            })
          ),
          optionTile(
            title: "Ignore",
            subtitle: "Family, friends and others. Uhi never saves their messages.",
            isActive: kind == "ignored",
            onTap: () => setState(() {
              kind = "ignored";
            })
          ),
        ],
      ),
      actions: [
        cancelBtn(title: "Cancel", onTap: () => Navigator.pop(context)),
        btn(title: "Add", isLoading: isSaving, onTap: save),
      ],
    );
  }
}
