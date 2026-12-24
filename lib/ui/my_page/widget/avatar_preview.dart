import 'package:material_ui/material_ui.dart';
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

class StoneAvatar extends StatelessWidget {
  const StoneAvatar({
    super.key,
    required this.level,
    required this.equipped,
    required this.size,
    required this.backgroundColor,
    this.borderColor,
    this.semanticLabel,
  });

  final int level;
  final Map<AvatarDecorationSlot, String> equipped;
  final double size;
  final Color backgroundColor;
  final Color? borderColor;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      padding: EdgeInsets.all(size >= 48 ? 3 : 2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: backgroundColor,
        border: borderColor == null ? null : Border.all(color: borderColor!),
      ),
      child: AvatarPreview(
        level: level,
        equipped: equipped,
        semanticLabel: semanticLabel,
      ),
    );
  }
}
