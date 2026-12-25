import 'package:material_ui/material_ui.dart';
import 'package:uhi/screens/account/uhi_account_screen.dart';
import 'package:uhi/screens/chat/uhi_chat_screen.dart';
import 'package:uhi/screens/hours/uhi_hours_screen.dart';
import 'package:uhi/screens/number/uhi_number_screen.dart';
import 'package:uhi/screens/settings/uhi_settings_screen.dart';
import 'package:uhi/screens/welcome/uhi_welcome_screen.dart';
import 'package:uhi/styles/uhi_colors.dart';
import 'package:uhi/uhi.dart';
import 'package:uhi/utils/uhi_api.dart';
import 'package:uhi/utils/uhi_routes.dart';
import 'package:uhi/utils/uhi_storage.dart';

void main () async {
  WidgetsFlutterBinding.ensureInitialized();
  await UhiStorage.root();
  await UhiApi.start();
  runApp(App());
}

class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    UhiApi.signedIn.addListener(onSignedIn);
  }

  @override
  void dispose() {
    UhiApi.signedIn.removeListener(onSignedIn);
    super.dispose();
  }

  /// Signing out, or the server ending the session, leads back to the start from any screen.
  void onSignedIn () {
    if (UhiApi.signedIn.value) return;
    navigatorKey.currentState?.pushNamedAndRemoveUntil(UhiRoutes.welcome, (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "Uhi",
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      color: UhiColors.uhiViolet,
      theme: ThemeData(
        fontFamily: "Jet Brains Mono",
        scaffoldBackgroundColor: UhiColors.uhiMint,
        colorScheme: ColorScheme.fromSeed(
          seedColor: UhiColors.uhiViolet,
          primary: UhiColors.uhiViolet,
          onPrimary: UhiColors.uhiMint,
          surface: UhiColors.uhiMint,
          onSurface: UhiColors.uhiViolet,
        ),
        textSelectionTheme: TextSelectionThemeData(
          cursorColor: UhiColors.uhiViolet,
          selectionColor: UhiColors.uhiMintE,
          selectionHandleColor: UhiColors.uhiViolet,
        ),
      ),
      // One route only: a path such as "/home" would otherwise also build "/".
      onGenerateInitialRoutes: (name) => [
        MaterialPageRoute(
          settings: RouteSettings(name: name),
          builder: (context) => UhiApi.signedIn.value ? Uhi() : UhiWelcomeScreen()
        )
      ],
      routes: {
        UhiRoutes.home : (context) => Uhi(),
        UhiRoutes.welcome : (context) => UhiWelcomeScreen(),
        UhiRoutes.account : (context) {
          final args = ModalRoute.of(context)!.settings.arguments as Map;
          return UhiAccountScreen(
            isNew: args["isNew"],
          );
        },
        UhiRoutes.number : (context) {
          final args = ModalRoute.of(context)!.settings.arguments as Map;
          return UhiNumberScreen(
            isSetup: args["isSetup"],
          );
        },
        UhiRoutes.hours : (context) {
          final args = ModalRoute.of(context)!.settings.arguments as Map;
          return UhiHoursScreen(
            isSetup: args["isSetup"],
          );
        },
        UhiRoutes.chat : (context) {
          final args = ModalRoute.of(context)!.settings.arguments as Map;
          return UhiChatScreen(
            chatId: args["chatId"],
          );
        },
        UhiRoutes.settings : (context) => UhiSettingsScreen(),
      },
    );
  }
}
