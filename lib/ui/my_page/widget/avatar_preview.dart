import 'package:flutter/material.dart';
import 'package:moldo/garden/avatar_catalog.dart';
import 'package:moldo/garden/garden_engine.dart';

class AvatarPreview extends StatelessWidget {
  const AvatarPreview({
    super.key,
    required this.level,
    required this.equipped,
    this.semanticLabel,
  });

  final int level;
  final Map<AvatarDecorationSlot, String> equipped;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final layers = <String?>[
      _assetFor(AvatarDecorationSlot.back),
      GardenEngine.avatarAsset(level),
      _assetFor(AvatarDecorationSlot.neck),
      _assetFor(AvatarDecorationSlot.head),
      _assetFor(AvatarDecorationSlot.face),
    ].whereType<String>();

    return Semantics(
      image: true,
      label: semanticLabel,
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (final asset in layers)
            ExcludeSemantics(
              child: Image.asset(
                asset,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.none,
              ),
            ),
        ],
      ),
    );
  }

  String? _assetFor(AvatarDecorationSlot slot) {
    final itemId = equipped[slot];
    if (itemId == null) return null;
    return AvatarCatalog.find(itemId)?.assetPath;
  }
}
