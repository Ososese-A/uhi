import 'package:material_ui/material_ui.dart';
import 'package:uhi/components/uhi_appbars.dart';
import 'package:uhi/components/uhi_buttons.dart';
import 'package:uhi/components/uhi_dialogs.dart';
import 'package:uhi/components/uhi_scaffold.dart';
import 'package:uhi/components/uhi_text_fields.dart';
import 'package:uhi/components/uhi_tiles.dart';
import 'package:uhi/styles/uhi_icons.dart';
import 'package:uhi/utils/uhi_api.dart';
import 'package:uhi/utils/uhi_chats.dart';
import 'package:uhi/utils/uhi_routes.dart';

/// The WhatsApp number Uhi works with: the one the lawyer has, or a new one.
class UhiNumberScreen extends StatefulWidget {
  final bool isSetup;

  const UhiNumberScreen({super.key, required this.isSetup});

  @override
  State<UhiNumberScreen> createState() => _UhiNumberScreenState();
}

class _UhiNumberScreenState extends State<UhiNumberScreen> {
  final phone = TextEditingController();
  Map? saved;
  String mode = "existing";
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
    phone.dispose();
    super.dispose();
  }

  Future<void> load () async {
    final number = (await UhiChats.savedMe())?["number"];
    if (!mounted || number is! Map) return;
    setState(() {
      saved = number;
      mode = number["mode"];
      phone.text = number["phone"];
    });
  }

  void next () {
    if (widget.isSetup) {
      Navigator.pushReplacementNamed(context, UhiRoutes.hours, arguments: UhiRouteArguments.setup(isSetup: true));
    } else {
      Navigator.pop(context);
    }
  }

  Future<void> save () async {
    final digits = phone.text.replaceAll(RegExp(r"[\s()-]"), "");
    if (saved?["connected"] == true && (saved!["mode"] != mode || saved!["phone"] != digits)) {
      final isSure = await confirm(
        context: context,
        title: "Change number?",
        message: "Uhi stops receiving messages for ${saved!["phone"]}. The new number has to be connected before messages arrive again.",
        confirmTitle: "Change"
      );
      if (!isSure || !mounted) return;
    }
    setState(() {
      isSaving = true;
      error = "";
      fields = {};
    });
    try {
      await UhiChats.saveNumber(mode, digits);
      if (mounted) next();
    } on UhiException catch (e) {
      if (!mounted) return;
      setState(() {
        isSaving = false;
        error = e.message;
        fields = e.fields;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return UhiScaffold(
      appBar: defaultAppbar(context: context, title: "WhatsApp number", canGoBack: !widget.isSetup),
      body: ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 40),
        children: [
          optionTile(
            title: "The number I already use",
            subtitle: "Clients keep the number they know, and you keep using WhatsApp Business on your phone. Not available in every country yet.",
            isActive: mode == "existing",
            onTap: () => setState(() {
              mode = "existing";
            })
          ),
          optionTile(
            title: "A new number for clients",
            subtitle: "Keeps work apart from your own chats. The number must not be in use on WhatsApp. Its messages are only in Uhi.",
            isActive: mode == "new",
            onTap: () => setState(() {
              mode = "new";
            })
          ),
          SizedBox(height: 8),
          labelledField(
            label: "Phone number",
            controller: phone,
            hint: "+234 801 234 5678",
            error: fields["phone"],
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber]
          ),
          noticeBox(
            message: saved?["connected"] == true
                ? "This number is connected. Messages arrive in Uhi."
                : "Saving the number doesn't connect it yet. Until it is connected, Uhi opens WhatsApp with your reply already written.",
            icon: saved?["connected"] == true ? UhiIcons.check : UhiIcons.phone
          ),
          if (error.isNotEmpty) noticeBox(message: error),
          SizedBox(height: 6),
          btn(title: widget.isSetup ? "Save and continue" : "Save", isLoading: isSaving, onTap: save),
          if (widget.isSetup) cancelBtn(title: "Do this later", onTap: next),
        ],
      ),
    );
  }
}
