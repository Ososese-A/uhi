import 'dart:async';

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
import 'package:uhi/utils/uhi_time.dart';
import 'package:url_launcher/url_launcher.dart';

/// One person's messages. Replies are written by the lawyer, or drafted by the
/// offline AI for the lawyer to check. Only the Send button sends.
class UhiChatScreen extends StatefulWidget {
  final String chatId;

  const UhiChatScreen({super.key, required this.chatId});

  @override
  State<UhiChatScreen> createState() => _UhiChatScreenState();
}

class _UhiChatScreenState extends State<UhiChatScreen> {
  static const Duration _refreshEvery = Duration(seconds: 10);

  final reply = TextEditingController();
  Timer? _timer;
  bool _isRefreshing = false;

  Map<String, dynamic>? chat;
  Map? number;
  List<Map<String, dynamic>> messages = [];
  bool canReply = false;
  bool hasMore = false;
  bool isLoading = true;
  bool isLoadingMore = false;
  bool isSending = false;
  bool isAiDraft = false;
  String notes = "";
  String writing = "";
  String? summary;
  String error = "";

  /// What went wrong with a reply. Shown above the box, where it can't cover the Send button.
  String replyError = "";

  /// The last reply that was tried, so trying the same text again can't send it twice.
  String _triedText = "";
  String _triedRef = "";

  @override
  void initState() {
    super.initState();
    load();
    _timer = Timer.periodic(_refreshEvery, (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) refresh();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (writing.isNotEmpty) UhiAi.stop();
    reply.dispose();
    super.dispose();
  }

  bool get isConnected => number?["connected"] == true || UhiApi.isDemo;

  // -------------------------------------------------------------- loading --

  Future<void> load () async {
    final saved = await UhiChats.savedMessages(widget.chatId);
    final chats = await UhiChats.savedChats();
    final me = await UhiChats.savedMe();
    if (!mounted) return;
    setState(() {
      chat = chats.where((item) => item["id"] == widget.chatId).firstOrNull;
      number = me?["number"];
      if (saved != null) {
        messages = saved["messages"];
        hasMore = saved["has_more"] == true;
        canReply = saved["can_reply"] == true;
        isLoading = false;
      }
    });
    await refresh();
  }

  Future<void> refresh () async {
    if (_isRefreshing) return;
    _isRefreshing = true;
    try {
      final page = await UhiChats.loadMessages(widget.chatId);
      if (!mounted) return;
      final List<Map<String, dynamic>> joined = UhiChats.join(messages, page["messages"]);
      setState(() {
        // Older pages already on screen know better whether there is more above them.
        if (joined.length == page["messages"].length) hasMore = page["has_more"];
        messages = joined;
        canReply = page["can_reply"];
        error = "";
        isLoading = false;
      });
    } on UhiException catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.isOffline && messages.isNotEmpty ? "No connection. New messages may be missing." : e.message;
        isLoading = false;
      });
    } finally {
      _isRefreshing = false;
    }
  }

  Future<void> loadMore () async {
    setState(() {
      isLoadingMore = true;
    });
    try {
      final page = await UhiChats.loadMessages(widget.chatId, before: messages.first["id"]);
      if (!mounted) return;
      setState(() {
        messages = [...page["messages"], ...messages];
        hasMore = page["has_more"];
      });
    } on UhiException catch (e) {
      if (mounted) showUhiSnack(context: context, message: e.message);
    } finally {
      if (mounted) {
        setState(() {
          isLoadingMore = false;
        });
      }
    }
  }

  // --------------------------------------------------------------- person --

  Future<void> update (Map<String, dynamic> fields) async {
    try {
      final updated = await UhiChats.updateChat(widget.chatId, fields);
      if (!mounted) return;
      setState(() {
        chat = updated;
      });
    } on UhiException catch (e) {
      if (mounted) showUhiSnack(context: context, message: e.message);
    }
  }

  Future<void> ignore () async {
    final isSure = await confirm(
      context: context,
      title: "Ignore ${UhiChats.nameOf(chat!)}?",
      message: number?["mode"] == "new"
          ? "Uhi will not save anything they write from now on, and this number is only in Uhi, so you will not see it anywhere."
          : "Uhi will not save anything they write from now on. You will still see it in WhatsApp on your phone.",
      confirmTitle: "Ignore"
    );
    if (isSure) await update({"kind": "ignored"});
  }

  void rename () {
    final controller = TextEditingController(text: chat?["name"] ?? "");
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return uhiDialog(
          context: dialogContext,
          title: "Name",
          content: labelledField(label: "Name", controller: controller, capitalization: TextCapitalization.words, maxLength: 120),
          actions: [
            cancelBtn(title: "Cancel", onTap: () => Navigator.pop(dialogContext)),
            btn(
              title: "Save",
              onTap: () {
                Navigator.pop(dialogContext);
                if (controller.text.trim().isNotEmpty) update({"name": controller.text.trim()});
              }
            ),
          ],
        );
      }
    );
  }

  void onMenu (String value) {
    if (value == "rename") {
      rename();
    } else if (value == "ignored") {
      ignore();
    } else {
      update({"kind": value});
    }
  }

  // -------------------------------------------------------------- sending --

  Future<void> send () async {
    final text = reply.text.trim();
    if (text.isEmpty) return;
    if (text != _triedText) {
      _triedText = text;
      _triedRef = UhiChats.newClientRef();
    }
    setState(() {
      isSending = true;
      replyError = "";
    });
    try {
      final message = await UhiChats.send(widget.chatId, text, _triedRef);
      if (!mounted) return;
      final isRefused = message["status"] == "failed";
      setState(() {
        if (!messages.any((item) => item["id"] == message["id"])) messages = [...messages, message];
        // A refused reply stays in the box, and trying again counts as a new one.
        if (!isRefused) {
          reply.clear();
          isAiDraft = false;
        }
        _triedText = "";
        if (isRefused) replyError = "WhatsApp refused this message. It was not sent.";
      });
    } on UhiException catch (e) {
      if (!mounted) return;
      if (e.openWhatsapp != null) {
        await openWhatsapp(e.openWhatsapp!);
      } else {
        setState(() {
          replyError = e.isOffline
              ? "No answer from the server. Tap Send again when you are online. It will not be sent twice."
              : e.message;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          isSending = false;
        });
      }
    }
  }

  String? get whatsappLink {
    final digits = (chat?["phone"] ?? "").toString().replaceAll(RegExp(r"\D"), "");
    return digits.isEmpty ? null : "https://wa.me/$digits?text=${Uri.encodeComponent(reply.text.trim())}";
  }

  /// Opens WhatsApp with the reply written. The lawyer sends it there.
  Future<void> openWhatsapp (String link) async {
    var isOpen = false;
    try {
      isOpen = Uri.parse(link).host == "wa.me" && await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (isOpen || !mounted) return;
    setState(() {
      replyError = "WhatsApp could not be opened. Check that it is installed.";
    });
  }

  // ------------------------------------------------------------------- AI --

  Future<bool> isAiReady () async {
    try {
      if (await UhiAi.isInstalled(await UhiAi.selectedKey())) return true;
    } catch (_) {}
    if (!mounted) return false;
    final open = await confirm(
      context: context,
      title: "Offline AI",
      message: "Download a model once in Settings. After that the AI works on this phone without a connection, and your clients' messages are never sent to an AI company.",
      confirmTitle: "Open Settings"
    );
    if (open && mounted) Navigator.pushNamed(context, UhiRoutes.settings);
    return false;
  }

  Future<void> summarise () async {
    if (writing.isNotEmpty || UhiAi.isWriting.value || !await isAiReady() || !mounted) return;
    setState(() {
      writing = "summary";
      summary = "";
      replyError = "";
    });
    try {
      final text = await UhiAi.summarise(messages, onText: (text) {
        if (mounted) {
          setState(() {
            summary = text;
          });
        }
      });
      if (!mounted) return;
      setState(() {
        summary = text == null || text.isEmpty ? null : text;
      });
    } catch (e) {
      failed(e);
      summary = null;
    } finally {
      doneWriting();
    }
  }

  Future<void> draft () async {
    if (writing.isNotEmpty || UhiAi.isWriting.value || !await isAiReady() || !mounted) return;
    FocusScope.of(context).unfocus();
    notes = reply.text;
    setState(() {
      writing = "draft";
      replyError = "";
    });
    try {
      final text = await UhiAi.draftReply(messages, notes: notes, onText: (text) {
        if (mounted) reply.text = text;
      });
      if (!mounted) return;
      final isDone = text != null && text.isNotEmpty;
      reply.text = isDone ? text : notes;
      isAiDraft = isDone;
      final missing = isDone ? UhiAi.missingNumbers(notes, text) : [];
      if (missing.isNotEmpty) replyError = "The draft left out ${missing.join(" and ")} from your notes.";
    } catch (e) {
      if (mounted) reply.text = notes;
      failed(e);
    } finally {
      doneWriting();
    }
  }

  void failed (Object e) {
    debugPrint("Uhi AI: $e");
    if (!mounted) return;
    setState(() {
      replyError = "The AI could not finish. Close other apps to free memory, or use the small model.";
    });
  }

  void doneWriting () {
    if (!mounted) return;
    setState(() {
      writing = "";
    });
  }

  // -------------------------------------------------------------- widgets --

  Widget summaryBox () {
    final isBusy = writing == "summary";
    return noticeBox(
      icon: UhiIcons.summary,
      message: summary!.isEmpty ? "Reading the messages on this phone..." : "$summary\n\nWritten by AI. Check it against the messages.",
      actions: [
        isBusy
            ? cancelBtn(title: "Stop", onTap: UhiAi.stop)
            : cancelBtn(title: "Close", onTap: () => setState(() {
                summary = null;
              })),
      ]
    );
  }

  Widget messageList () {
    if (isLoading) return Center(child: CircularProgressIndicator(color: UhiColors.uhiViolet));
    if (messages.isEmpty) {
      return Center(
        child: Text("No messages yet.", style: UhiText.smallText.copyWith(color: UhiColors.uhiVioletD)),
      );
    }
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(vertical: 10),
      itemCount: messages.length + 1,
      itemBuilder: (context, index) {
        if (index == messages.length) {
          return hasMore
              ? Center(child: btn(title: "Older messages", isLight: true, isLoading: isLoadingMore, onTap: loadMore))
              : SizedBox.shrink();
        }
        final position = messages.length - 1 - index;
        final message = messages[position];
        final day = UhiTime.day(message["sent_at"]);
        final isFirstOfDay = position == 0 || UhiTime.day(messages[position - 1]["sent_at"]) != day;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isFirstOfDay) dayLabel(title: day),
            messageBubble(message: message),
          ],
        );
      }
    );
  }

  Widget composer () {
    final isDrafting = writing == "draft";
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (replyError.isNotEmpty) noticeBox(message: replyError),
        if (isDrafting || isAiDraft)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    isDrafting ? "Writing on this phone..." : "Drafted by AI. Read it and change it before you send.",
                    style: UhiText.extraSmallText.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                if (!isDrafting)
                  cancelBtn(title: "Undo", onTap: () => setState(() {
                    reply.text = notes;
                    isAiDraft = false;
                    replyError = "";
                  })),
              ],
            ),
          ),
        Container(
          padding: EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: UhiColors.uhiMintA,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(width: 1.5, color: UhiColors.uhiViolet)
          ),
          child: TextField(
            controller: reply,
            readOnly: isDrafting || isSending,
            minLines: 1,
            maxLines: 6,
            maxLength: 4096,
            textCapitalization: TextCapitalization.sentences,
            style: UhiText.smallText.copyWith(height: 1.45),
            decoration: InputDecoration(
              hintText: "Write a reply, or a few notes for the AI",
              hintStyle: UhiText.smallText.copyWith(color: UhiColors.uhiVioletC),
              hintMaxLines: 2,
              counterText: "",
              border: InputBorder.none
            ),
          ),
        ),
        SizedBox(height: 8),
        Row(
          children: [
            if (isDrafting)
              btn(title: "Stop", isLight: true, onTap: UhiAi.stop)
            else
              btn(
                title: "Draft",
                icon: UhiIcons.draft,
                isLight: true,
                onTap: writing.isEmpty && !isSending && UhiAi.canRead(messages) ? draft : null
              ),
            Spacer(),
            ValueListenableBuilder(
              valueListenable: reply,
              builder: (context, value, _) => btn(
                title: isConnected ? "Send" : "Open WhatsApp",
                icon: UhiIcons.send,
                isLoading: isSending,
                onTap: isDrafting || value.text.trim().isEmpty ? null : send
              ),
            ),
          ],
        ),
        SizedBox(height: 12),
      ],
    );
  }

  /// WhatsApp only lets Uhi reply for 24 hours after the client's last message.
  Widget closedWindow () {
    return noticeBox(
      message: "WhatsApp lets Uhi reply for 24 hours after a person's last message. "
          "${number?["mode"] == "existing" ? "You can still write to them in WhatsApp itself." : "You can reply here again when they write."}",
      icon: UhiIcons.clock,
      actions: [
        if (number?["mode"] == "existing" && whatsappLink != null)
          btn(title: "Open WhatsApp", isLight: true, onTap: () => openWhatsapp(whatsappLink!)),
      ]
    );
  }

  @override
  Widget build(BuildContext context) {
    final kind = chat?["kind"];
    return UhiScaffold(
      appBar: defaultAppbar(
        context: context,
        title: chat == null ? "" : UhiChats.nameOf(chat!),
        actions: [
          if (UhiAi.canRead(messages)) cancelBtn(title: "Summary", onTap: writing.isEmpty ? summarise : null),
          if (chat != null)
            moreMenuBtn(
              onSelected: onMenu,
              items: [
                {"value": "rename", "title": "Change name", "icon": UhiIcons.draft},
                if (kind != "client") {"value": "client", "title": "Mark as client", "icon": UhiIcons.person},
                if (kind != "new") {"value": "new", "title": "Move to New", "icon": UhiIcons.refresh},
                if (kind != "ignored") {"value": "ignored", "title": "Ignore", "icon": UhiIcons.block},
              ]
            ),
        ]
      ),
      body: Column(
        children: [
          if (kind == "new" && summary == null)
            noticeBox(
              message: "Is this person a client?",
              icon: UhiIcons.person,
              actions: [
                btn(title: "Client", icon: UhiIcons.check, onTap: () => update({"kind": "client"})),
                btn(title: "Ignore", icon: UhiIcons.block, isLight: true, onTap: ignore),
              ]
            ),
          if (summary != null)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.38),
              child: SingleChildScrollView(child: summaryBox()),
            ),
          if (error.isNotEmpty) noticeBox(message: error),
          Expanded(child: messageList()),
          if (kind == "ignored")
            noticeBox(message: "You ignore this person. Uhi doesn't save what they write.", icon: UhiIcons.block)
          else if (!isLoading && isConnected && !canReply)
            closedWindow()
          else if (!isLoading)
            composer(),
        ],
      ),
    );
  }
}
