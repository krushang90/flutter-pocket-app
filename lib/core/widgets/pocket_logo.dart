import 'package:material_ui/material_ui.dart';

class PocketLogo extends StatelessWidget {
  const PocketLogo({super.key, this.height = 72});

  final double height;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/images/pocket-logo.png',
      height: height,
      fit: BoxFit.contain,
    );
  }
}
