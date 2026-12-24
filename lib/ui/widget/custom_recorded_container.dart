import 'package:material_ui/material_ui.dart';

class CustomRecordedContainer extends StatelessWidget {
  final IconData iconData;
  final String resultText;
  final String detailText;

  const CustomRecordedContainer(
      {super.key,
      required this.iconData,
      required this.resultText,
      required this.detailText});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(
          (iconData),
        ),
        Text(resultText),
        Text(detailText),
      ],
    );
  }
}
