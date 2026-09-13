import 'package:flutter/material.dart';
import 'package:moldo/ui/my_page/widget/focus_garden_widget.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:moldo/core/theme/app_colors.dart';
import 'package:moldo/core/theme/app_text_styles.dart';

class GardenScreen extends StatelessWidget {
  const GardenScreen({super.key, this.isActive = true});

  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final c = SegaColorTokens.forBrightness(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: c.dark,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'garden.title'.tr().split(' 🌳').first,
              style: SegaTextStyles.pixelH4.copyWith(color: c.heading),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const Text(
              ' 🌳',
              style: TextStyle(fontSize: 22),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(vertical: 12.0),
          child: FocusGardenWidget(isActive: isActive),
        ),
      ),
    );
  }
}
