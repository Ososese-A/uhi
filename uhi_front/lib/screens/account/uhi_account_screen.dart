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
import 'package:uhi/utils/uhi_api.dart';
import 'package:uhi/utils/uhi_routes.dart';
import 'package:uhi/utils/uhi_storage.dart';

/// Creates an account, or signs in.
class UhiAccountScreen extends StatefulWidget {
  final bool isNew;

  const UhiAccountScreen({super.key, required this.isNew});

  @override
  State<UhiAccountScreen> createState() => _UhiAccountScreenState();
}

class _UhiAccountScreenState extends State<UhiAccountScreen> {
  final name = TextEditingController();
  final email = TextEditingController();
  final password = TextEditingController();
  final country = TextEditingController();
  final practiceArea = TextEditingController();
  final enrolmentNumber = TextEditingController();

  bool isHidden = true;
  bool isSaving = false;
  String server = "";
  String error = "";
  Map<String, String> fields = {};

  @override
  void initState() {
    super.initState();
    country.text = WidgetsBinding.instance.platformDispatcher.locale.countryCode ?? "NG";
    loadServer();
  }

  @override
  void dispose() {
    for (final controller in [name, email, password, country, practiceArea, enrolmentNumber]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> loadServer () async {
    final address = await UhiApi.server();
    if (!mounted) return;
    setState(() {
      server = address;
    });
  }

  void editServer () {
    final controller = TextEditingController(text: server);
    String? problem;
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) => uhiDialog(
            context: dialogContext,
            title: "Server address",
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Where your Uhi server runs, such as https://uhi.up.railway.app. A server on your own Wi-Fi works too, such as http://192.168.1.20:5000.",
                  style: UhiText.extraSmallText.copyWith(height: 1.5),
                ),
                SizedBox(height: 14),
                labelledField(label: "Address", controller: controller, error: problem, keyboardType: TextInputType.url),
              ],
            ),
            actions: [
              cancelBtn(title: "Cancel", onTap: () => Navigator.pop(dialogContext)),
              btn(
                title: "Save",
                onTap: () async {
                  final address = UhiApi.cleanServer(controller.text);
                  if (address == null) {
                    setDialogState(() {
                      problem = "Use an https address, or http for a server on your own Wi-Fi.";
                    });
                    return;
                  }
                  await UhiStorage.saveSetting("server", address);
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                  await loadServer();
                }
              ),
            ],
          ),
        );
      }
    );
  }

  Future<void> submit () async {
    FocusScope.of(context).unfocus();
    setState(() {
      isSaving = true;
      error = "";
      fields = {};
    });
    try {
      if (widget.isNew) {
        await UhiApi.register({
          "name": name.text.trim(),
          "email": email.text.trim(),
          "password": password.text,
          "country": country.text.trim(),
          "practice_area": practiceArea.text.trim(),
          "enrolment_number": enrolmentNumber.text.trim(),
        });
      } else {
        await UhiApi.login(email.text.trim(), password.text);
      }
      if (!mounted) return;
      final navigator = Navigator.of(context);
      navigator.pushNamedAndRemoveUntil(UhiRoutes.home, (route) => false);
      if (widget.isNew) {
        navigator.pushNamed(UhiRoutes.number, arguments: UhiRouteArguments.setup(isSetup: true));
      }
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
      appBar: defaultAppbar(context: context, title: widget.isNew ? "Create an account" : "Sign in"),
      body: AutofillGroup(
        child: ListView(
          padding: const EdgeInsets.only(top: 12, bottom: 40),
          children: [
            if (widget.isNew)
              labelledField(
                label: "Your name",
                controller: name,
                error: fields["name"],
                capitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name]
              ),
            labelledField(
              label: "Email",
              controller: email,
              error: fields["email"],
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email]
            ),
            labelledField(
              label: "Password",
              controller: password,
              hint: widget.isNew ? "At least 10 characters" : null,
              error: fields["password"],
              obscure: isHidden,
              autofillHints: [widget.isNew ? AutofillHints.newPassword : AutofillHints.password],
              trailing: iconTapBtn(
                icon: isHidden ? UhiIcons.show : UhiIcons.hide,
                label: isHidden ? "Show password" : "Hide password",
                onTap: () => setState(() {
                  isHidden = !isHidden;
                })
              )
            ),
            if (widget.isNew) ...[
              labelledField(
                label: "Country code",
                controller: country,
                hint: "NG",
                error: fields["country"],
                capitalization: TextCapitalization.characters,
                maxLength: 2
              ),
              labelledField(
                label: "Area of practice",
                controller: practiceArea,
                hint: "Property, family, business...",
                error: fields["practice_area"],
                capitalization: TextCapitalization.sentences
              ),
              labelledField(
                label: "Enrolment number",
                controller: enrolmentNumber,
                hint: "Your bar or court enrolment number",
                error: fields["enrolment_number"]
              ),
            ],
            if (error.isNotEmpty) noticeBox(message: error),
            btn(title: widget.isNew ? "Create account" : "Sign in", isLoading: isSaving, onTap: submit),
            SizedBox(height: 16),
            linkTile(
              title: "Server",
              subtitle: server.isEmpty ? "Not set. Tap to add the address." : server,
              icon: UhiIcons.server,
              onTap: editServer
            ),
            if (widget.isNew)
              Text(
                "You will not be listed anywhere unless you choose to be.",
                style: UhiText.extraSmallText.copyWith(color: UhiColors.uhiVioletD, height: 1.5),
              ),
          ],
        ),
      ),
    );
  }
}
