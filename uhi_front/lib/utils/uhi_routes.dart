class UhiRoutes {
  static const String home = "/home";
  static const String welcome = "/welcome";
  static const String account = "/account";
  static const String number = "/number";
  static const String hours = "/hours";
  static const String chat = "/chat";
  static const String settings = "/settings";
}

class UhiRouteArguments {
  /// [isNew] is true to create an account, false to sign in.
  static Map<String, dynamic> account({required bool isNew}) {
    return {
      "isNew": isNew,
    };
  }

  /// [isSetup] is true right after signing up, when one screen leads to the next.
  static Map<String, dynamic> setup({required bool isSetup}) {
    return {
      "isSetup": isSetup,
    };
  }

  static Map<String, dynamic> chat({required String chatId}) {
    return {
      "chatId": chatId,
    };
  }
}
