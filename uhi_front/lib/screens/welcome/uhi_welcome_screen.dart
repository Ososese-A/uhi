import 'package:material_ui/material_ui.dart';
import 'package:uhi/components/uhi_buttons.dart';
import 'package:uhi/components/uhi_scaffold.dart';
import 'package:uhi/styles/uhi_colors.dart';
import 'package:uhi/styles/uhi_text.dart';
import 'package:uhi/utils/uhi_api.dart';
import 'package:uhi/utils/uhi_routes.dart';

class UhiWelcomeScreen extends StatelessWidget {
  const UhiWelcomeScreen({super.key});

  void openAccount (BuildContext context, {required bool isNew}) {
    Navigator.pushNamed(
      context,
      UhiRoutes.account,
      arguments: UhiRouteArguments.account(isNew: isNew)
    );
  }

  Future<void> startDemo (BuildContext context) async {
    final navigator = Navigator.of(context);
    await UhiApi.startDemo();
    navigator.pushNamedAndRemoveUntil(UhiRoutes.home, (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    return UhiScaffold(
      body: Center(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text("Uhi", style: UhiText.logoText.copyWith(fontSize: 96)),
              SizedBox(height: 8),
              Text(
                "Your clients write on WhatsApp. Uhi keeps your office hours, sorts who is a client, and helps you reply.",
                style: UhiText.smallText.copyWith(height: 1.6),
              ),
              SizedBox(height: 36),
              btn(title: "Create an account", onTap: () => openAccount(context, isNew: true)),
              SizedBox(height: 12),
              btn(title: "Sign in", isLight: true, onTap: () => openAccount(context, isNew: false)),
              SizedBox(height: 12),
              cancelBtn(title: "Try it with sample messages", onTap: () => startDemo(context)),
              SizedBox(height: 4),
              Text(
                "The samples need no account and nothing is sent.",
                textAlign: TextAlign.center,
                style: UhiText.extraSmallText.copyWith(color: UhiColors.uhiVioletD),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
