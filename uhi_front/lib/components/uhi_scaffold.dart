import 'package:material_ui/material_ui.dart';
import 'package:uhi/styles/uhi_colors.dart';

class UhiScaffold extends StatelessWidget {
  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? floatingActionButton;

  const UhiScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.floatingActionButton,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: UhiColors.uhiMint,
      appBar: appBar,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: body,
        ),
      ),
      floatingActionButton: floatingActionButton,
    );
  }
}
