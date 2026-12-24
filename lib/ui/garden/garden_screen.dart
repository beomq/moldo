import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:moldo/ui/my_page/widget/focus_garden_widget.dart';
import 'package:moldo/ui/widget/app_scaffold.dart';

class GardenScreen extends StatelessWidget {
  const GardenScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: context.tr('garden.title'),
      body: const FocusGardenWidget(),
    );
  }
}
