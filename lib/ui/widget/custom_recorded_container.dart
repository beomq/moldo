import 'package:material_ui/material_ui.dart';

@Deprecated('Use SegaCard or SegaBadge from design_system.dart instead')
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
