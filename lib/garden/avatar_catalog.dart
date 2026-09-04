enum AvatarDecorationSlot {
  back,
  neck,
  head,
  face;

  String get storageKey => name;
}

final class AvatarDecoration {
  const AvatarDecoration({
    required this.id,
    required this.slot,
    required this.assetPath,
    required this.nameKey,
    required this.price,
  });

  final String id;
  final AvatarDecorationSlot slot;
  final String assetPath;
  final String nameKey;
  final int price;
}

abstract final class AvatarCatalog {
  static const items = <AvatarDecoration>[
    AvatarDecoration(
      id: 'back_flame',
      slot: AvatarDecorationSlot.back,
      assetPath: 'assets/avatar/deco/back_flame.png',
      nameKey: 'garden.avatar_back_flame',
      price: 500,
    ),
    AvatarDecoration(
      id: 'back_halo',
      slot: AvatarDecorationSlot.back,
      assetPath: 'assets/avatar/deco/back_halo.png',
      nameKey: 'garden.avatar_back_halo',
      price: 400,
    ),
    AvatarDecoration(
      id: 'back_wings',
      slot: AvatarDecorationSlot.back,
      assetPath: 'assets/avatar/deco/back_wings.png',
      nameKey: 'garden.avatar_back_wings',
      price: 800,
    ),
    AvatarDecoration(
      id: 'neck_bowtie',
      slot: AvatarDecorationSlot.neck,
      assetPath: 'assets/avatar/deco/neck_bowtie.png',
      nameKey: 'garden.avatar_neck_bowtie',
      price: 200,
    ),
    AvatarDecoration(
      id: 'neck_scarf',
      slot: AvatarDecorationSlot.neck,
      assetPath: 'assets/avatar/deco/neck_scarf.png',
      nameKey: 'garden.avatar_neck_scarf',
      price: 300,
    ),
    AvatarDecoration(
      id: 'head_beanie',
      slot: AvatarDecorationSlot.head,
      assetPath: 'assets/avatar/deco/head_beanie.png',
      nameKey: 'garden.avatar_head_beanie',
      price: 200,
    ),
    AvatarDecoration(
      id: 'head_crown',
      slot: AvatarDecorationSlot.head,
      assetPath: 'assets/avatar/deco/head_crown.png',
      nameKey: 'garden.avatar_head_crown',
      price: 600,
    ),
    AvatarDecoration(
      id: 'head_flower',
      slot: AvatarDecorationSlot.head,
      assetPath: 'assets/avatar/deco/head_flower.png',
      nameKey: 'garden.avatar_head_flower',
      price: 150,
    ),
    AvatarDecoration(
      id: 'head_headphone',
      slot: AvatarDecorationSlot.head,
      assetPath: 'assets/avatar/deco/head_headphone.png',
      nameKey: 'garden.avatar_head_headphone',
      price: 400,
    ),
    AvatarDecoration(
      id: 'head_sprout',
      slot: AvatarDecorationSlot.head,
      assetPath: 'assets/avatar/deco/head_sprout.png',
      nameKey: 'garden.avatar_head_sprout',
      price: 150,
    ),
    AvatarDecoration(
      id: 'head_wizard_hat',
      slot: AvatarDecorationSlot.head,
      assetPath: 'assets/avatar/deco/head_wizard_hat.png',
      nameKey: 'garden.avatar_head_wizard_hat',
      price: 700,
    ),
    AvatarDecoration(
      id: 'face_blush',
      slot: AvatarDecorationSlot.face,
      assetPath: 'assets/avatar/deco/face_blush.png',
      nameKey: 'garden.avatar_face_blush',
      price: 100,
    ),
    AvatarDecoration(
      id: 'face_glasses',
      slot: AvatarDecorationSlot.face,
      assetPath: 'assets/avatar/deco/face_glasses.png',
      nameKey: 'garden.avatar_face_glasses',
      price: 200,
    ),
    AvatarDecoration(
      id: 'face_sunglasses',
      slot: AvatarDecorationSlot.face,
      assetPath: 'assets/avatar/deco/face_sunglasses.png',
      nameKey: 'garden.avatar_face_sunglasses',
      price: 300,
    ),
  ];

  static final Map<String, AvatarDecoration> _byId = {
    for (final item in items) item.id: item,
  };

  static AvatarDecoration? find(String id) => _byId[id];

  static List<AvatarDecoration> itemsFor(AvatarDecorationSlot slot) =>
      items.where((item) => item.slot == slot).toList(growable: false);
}
