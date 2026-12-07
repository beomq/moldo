#!/usr/bin/env python3
"""
Moldo Design System .pen Generator v2.0
Reverse-engineered from Flutter source code.
Includes:
- Robust font fallback chain (preventing font breaking/tofu in web & canvas)
- Color & Typography tokens
- Atomic Component Library
- 6 Main Screen Flows
- 돌멩이(Stone Avatar) 꾸미기 상점 (Customization Shop)
- 모임 상세 & 보스 마왕 레이드 실시간 전투 뷰
- 세션 시작 설정 바텀 시트 & 메이트 프로필 모달
- 4종 집중 미니게임 실제 게임플레이 화면 (잡념 브레이커, 스트루프, 집중 짝맞추기, 호흡 플로우)
"""

import json
import os

_id_counter = 0

def get_id(prefix="node"):
    global _id_counter
    _id_counter += 1
    return f"{prefix}_{_id_counter:04d}"

# Actual Fonts from Moldo Flutter Codebase:
# 1. NeoDunggeunmo Pro (Signature Retro Pixel Font for Headers, Buttons, Badges, Timer)
# 2. SUIT (Modern Korean Sans-serif for Body & Captions)
# 3. MavenPro (Brand English & Numbers)
# pen.dev Design System Variables:
# Bound directly to "$font.pixel", "$font.body", "$font.number" in document variables!
FONT_FAMILY = "$font.pixel"
FONT_FAMILY_NUM = "$font.pixel"
FONT_FAMILY_BODY = "$font.body"

def frame(name, width, height, x=0, y=0, fill=None, stroke=None, corner_radius=0,
          layout="vertical", gap=0, padding=0, justify_content="start", align_items="start",
          children=None, effect=None):
    node = {
        "id": get_id("frm"),
        "type": "frame",
        "name": name,
        "x": x,
        "y": y,
        "width": width,
        "height": height,
        "cornerRadius": corner_radius,
        "layout": layout,
        "gap": gap,
        "padding": padding,
        "justifyContent": justify_content,
        "alignItems": align_items,
        "children": children or []
    }
    if fill:
        node["fill"] = fill
    if stroke:
        node["stroke"] = stroke
    if effect:
        node["effect"] = effect
    return node

def rect(name, width, height, fill=None, stroke=None, corner_radius=0, effect=None):
    node = {
        "id": get_id("rct"),
        "type": "rectangle",
        "name": name,
        "width": width,
        "height": height,
        "cornerRadius": corner_radius,
    }
    if fill:
        node["fill"] = fill
    if stroke:
        node["stroke"] = stroke
    if effect:
        node["effect"] = effect
    return node

def text(content, font_size=14, font_weight="400", font_family=FONT_FAMILY,
         fill="#FFFFFF", text_align="left", width=None, height=None, letter_spacing=0.5, name=None):
    node = {
        "id": get_id("txt"),
        "type": "text",
        "name": name or (content[:20] if content else "Text"),
        "content": content,
        "fontFamily": font_family,
        "fontSize": font_size,
        "fontWeight": font_weight,
        "letterSpacing": letter_spacing,
        "fill": fill,
        "textAlign": text_align,
    }
    if width:
        node["width"] = width
    if height:
        node["height"] = height
    return node

def icon(name, icon_name, size=20, fill="#FFFFFF", icon_family="lucide"):
    return {
        "id": get_id("ico"),
        "type": "icon_font",
        "name": name,
        "iconFontName": icon_name,
        "iconFontFamily": icon_family,
        "width": size,
        "height": size,
        "fill": fill
    }

# Colors
DARK_BG = "#1A191E"
DARK_SURFACE_MED = "#23222A"
DARK_SURFACE_STR = "#2C2B36"
DARK_QUAT = "#3E3C48"
DARK_BORDER = "#72679A"
DARK_BORDER_LIGHT = "#2C2B36"

DARK_BRAND = "#72679A"
DARK_BRAND_SOFTER = "#2E283D"
DARK_BRAND_SOFT = "#3C3552"
DARK_BRAND_MED = "#8A80A6"
DARK_BRAND_STR = "#5F557F"

DARK_SEC_BRAND = "#8A80A6"
DARK_TER_BRAND = "#7EBFA5"  # Mint focus green
DARK_QUAT_BRAND = "#8FAFD3" # Sky blue

DARK_SUCCESS = "#7EBFA5"
DARK_DANGER = "#E08E8E"
DARK_WARNING = "#E0C06A"
DARK_CYAN = "#7EB8C9"

DARK_HEADING = "#E3E1E6"
DARK_BODY = "#D8D6DD"
DARK_SUBTLE = "#9F9BA6"

# Light Theme
LIGHT_BG = "#F4F1EA"
LIGHT_SURFACE_MED = "#FAF8F5"
LIGHT_SURFACE_STR = "#ECE9E2"
LIGHT_BRAND = "#C85F3D"     # Warm retro orange
LIGHT_BRAND_SOFTER = "#F9DDD4"
LIGHT_BRAND_SOFT = "#E8A28D"
LIGHT_BRAND_MED = "#D96B4A"
LIGHT_SEC_BRAND = "#E07A5F"
LIGHT_TER_BRAND = "#B05A3C"
LIGHT_SUCCESS = "#2E6A4F"
LIGHT_DANGER = "#C24B4B"
LIGHT_WARNING = "#C79B1E"
LIGHT_HEADING = "#1F2022"
LIGHT_BODY = "#4A4A4A"
LIGHT_SUBTLE = "#7A7A7A"

def build_button(label, variant="brand", size="base", icon_name=None, full_width=False, fixed_width=None, pressed=False):
    dim_map = {
        "xs": (12, 12, 6, 12),
        "sm": (13, 16, 8, 14),
        "base": (15, 20, 10, 16),
        "lg": (16, 24, 12, 18),
        "xl": (18, 28, 14, 20)
    }
    font_size, h_pad, v_pad, ico_size = dim_map.get(size, dim_map["base"])

    color_map = {
        "brand": (DARK_SURFACE_MED, DARK_BRAND_MED, DARK_HEADING, DARK_BRAND),
        "secondary": (DARK_SURFACE_MED, DARK_SEC_BRAND, DARK_HEADING, DARK_SEC_BRAND),
        "tertiary": (DARK_SURFACE_MED, DARK_TER_BRAND, DARK_TER_BRAND, DARK_TER_BRAND),
        "quaternary": (DARK_SURFACE_MED, DARK_QUAT_BRAND, DARK_QUAT_BRAND, DARK_QUAT_BRAND),
        "success": (DARK_SURFACE_MED, DARK_SUCCESS, DARK_SUCCESS, DARK_SUCCESS),
        "danger": (DARK_SURFACE_MED, DARK_DANGER, DARK_DANGER, DARK_DANGER),
        "warning": (DARK_SURFACE_MED, DARK_WARNING, DARK_WARNING, DARK_WARNING),
        "dark": (DARK_SURFACE_STR, DARK_BORDER, DARK_HEADING, DARK_QUAT),
        "ghost": ("#00000000", "#00000000", DARK_HEADING, "#00000000")
    }
    bg, border_color, text_color, shadow_color = color_map.get(variant, color_map["brand"])

    border_stroke = None if variant == "ghost" else {"thickness": 4, "fill": border_color}
    shadow_effect = None
    if variant != "ghost" and not pressed:
        shadow_effect = [{"type": "shadow", "offset": {"x": 0, "y": 5}, "blur": 0, "color": shadow_color}]

    children = []
    if icon_name:
        children.append(icon(f"btn_ico_{label}", icon_name, size=ico_size, fill=text_color))
    children.append(text(label, font_size=font_size, font_weight="bold", fill=text_color, letter_spacing=0.5))

    btn_width = fixed_width if fixed_width is not None else ("fill_container" if full_width else "fit_content")
    return frame(
        name=f"Button_{variant}_{size}",
        width=btn_width,
        height="fit_content",
        fill=bg,
        stroke=border_stroke,
        corner_radius=9999,
        layout="horizontal",
        gap=8,
        padding=[v_pad, h_pad],
        justify_content="center",
        align_items="center",
        children=children,
        effect=shadow_effect
    )

def build_badge(label, variant="brand", pill=True, icon_name=None):
    v_map = {
        "brand": (DARK_BRAND_SOFTER, DARK_BRAND, DARK_HEADING),
        "secondary": (DARK_SURFACE_MED, DARK_SEC_BRAND, DARK_SEC_BRAND),
        "tertiary": (DARK_SURFACE_MED, DARK_TER_BRAND, DARK_TER_BRAND),
        "success": (DARK_SURFACE_MED, DARK_SUCCESS, DARK_SUCCESS),
        "danger": (DARK_SURFACE_MED, DARK_DANGER, DARK_DANGER),
        "warning": (DARK_SURFACE_MED, DARK_WARNING, DARK_WARNING),
        "dark": (DARK_SURFACE_STR, DARK_BORDER_LIGHT, DARK_SUBTLE),
    }
    bg, border_c, txt_c = v_map.get(variant, v_map["brand"])
    children = []
    if icon_name:
        children.append(icon(f"bdg_ico_{label}", icon_name, size=12, fill=txt_c))
    children.append(text(label.upper(), font_size=12, font_weight="bold", fill=txt_c, letter_spacing=0.8))

    return frame(
        name=f"Badge_{variant}",
        width="fit_content",
        height="fit_content",
        fill=bg,
        stroke={"thickness": 2, "fill": border_c},
        corner_radius=9999 if pill else 0,
        layout="horizontal",
        gap=4,
        padding=[4, 8],
        justify_content="center",
        align_items="center",
        children=children
    )

def build_chip(label, selected=False, accent=DARK_BRAND):
    bg = DARK_BRAND_SOFTER if selected else DARK_SURFACE_MED
    border_c = accent if selected else DARK_BORDER_LIGHT
    txt_c = accent if selected else DARK_BODY
    return frame(
        name=f"Chip_{label}",
        width="fit_content",
        height="fit_content",
        fill=bg,
        stroke={"thickness": 2 if selected else 1, "fill": border_c},
        corner_radius=0,
        layout="horizontal",
        padding=[6, 12],
        children=[text(label, font_size=12, font_weight="bold" if selected else "400", fill=txt_c)]
    )

def build_card(name, children, width="fill_container", fill=DARK_SURFACE_MED, padding=16, border_color=DARK_BORDER, gap=12):
    return frame(
        name=name,
        width=width,
        height="fit_content",
        fill=fill,
        stroke={"thickness": 1, "fill": border_color},
        corner_radius=0,
        layout="vertical",
        gap=gap,
        padding=padding,
        children=children,
        effect=[{"type": "shadow", "offset": {"x": 0, "y": 2}, "blur": 0, "color": DARK_BORDER + "40"}]
    )

def build_text_field(label, value="", hint="", status="default"):
    border_color = DARK_BRAND if status == "focused" else (DARK_DANGER if status == "error" else DARK_BORDER_LIGHT)
    return frame(
        name=f"TextField_{label}",
        width="fill_container",
        height="fit_content",
        layout="vertical",
        gap=6,
        children=[
            text(label.upper(), font_size=12, font_weight="bold", fill=DARK_HEADING, letter_spacing=1.0),
            frame(
                name="InputBox",
                width="fill_container",
                height=42,
                fill=DARK_BG,
                stroke={"thickness": 2, "fill": border_color},
                corner_radius=0,
                layout="horizontal",
                padding=[0, 12],
                align_items="center",
                children=[
                    text(value if value else hint, font_size=14, fill=DARK_HEADING if value else DARK_SUBTLE)
                ]
            )
        ]
    )

def build_bottom_nav(active_index=0):
    tabs = [
        ("타이머", "timer"),
        ("광장", "users"),
        ("정원", "sprout"),
        ("마이", "user")
    ]
    items = []
    for i, (tab_label, ico_name) in enumerate(tabs):
        is_active = (i == active_index)
        ind_color = DARK_BRAND if is_active else "#00000000"
        txt_color = DARK_BRAND_MED if is_active else DARK_SUBTLE
        items.append(frame(
            name=f"NavItem_{tab_label}",
            width="fill_container",
            height="fill_container",
            layout="vertical",
            justify_content="center",
            align_items="center",
            gap=4,
            children=[
                rect("IndicatorPill", width=22 if is_active else 6, height=6, fill=ind_color, corner_radius=9999),
                icon(f"NavIco_{tab_label}", ico_name, size=20, fill=txt_color),
                text(tab_label, font_size=11, font_weight="bold" if is_active else "400", fill=txt_color, letter_spacing=1.0)
            ]
        ))
    return frame(
        name="SegaBottomNav",
        width="fill_container",
        height=72,
        fill=DARK_SURFACE_STR,
        stroke={"thickness": {"top": 2}, "fill": DARK_BORDER_LIGHT},
        layout="horizontal",
        align_items="center",
        justify_content="space_between",
        children=items
    )

def build_mobile_screen(name, title, active_tab_index, body_children, x=0, y=0, show_bottom_nav=True, back_button=False, show_app_bar=True, body_padding=[12, 16], body_gap=16):
    status_bar = frame(
        name="StatusBar",
        width="fill_container",
        height=44,
        layout="horizontal",
        justify_content="space_between",
        align_items="center",
        padding=[0, 20],
        children=[
            text("09:41", font_size=14, font_weight="bold", fill=DARK_HEADING),
            frame(
                name="StatusIcons",
                width="fit_content",
                height="fit_content",
                layout="horizontal",
                gap=6,
                children=[
                    icon("Wifi", "wifi", size=14, fill=DARK_HEADING),
                    icon("Battery", "battery", size=16, fill=DARK_HEADING)
                ]
            )
        ]
    )

    screen_children = [status_bar]

    if show_app_bar:
        left_header = []
        if back_button:
            left_header.append(icon("BackIcon", "arrow-left", size=20, fill=DARK_HEADING))
        left_header.append(text(title, font_size=20, font_weight="bold", fill=DARK_HEADING))

        app_bar = frame(
            name="AppBar",
            width="fill_container",
            height=52,
            layout="horizontal",
            justify_content="space_between",
            align_items="center",
            padding=[0, 20],
            children=[
                frame("TitleGroup", width="fit_content", height="fit_content", layout="horizontal", gap=10, align_items="center", children=left_header),
                icon("MoreAction", "bell" if show_bottom_nav else "x", size=20, fill=DARK_SUBTLE)
            ]
        )
        screen_children.append(app_bar)
        body_height = 676 if show_bottom_nav else 748
    else:
        body_height = 728 if show_bottom_nav else 800

    body_container = frame(
        name="ScrollBody",
        width="fill_container",
        height=body_height,
        layout="vertical",
        gap=body_gap,
        padding=body_padding,
        children=body_children
    )
    screen_children.append(body_container)

    if show_bottom_nav:
        screen_children.append(build_bottom_nav(active_index=active_tab_index))

    return frame(
        name=name,
        width=390,
        height=844,
        x=x,
        y=y,
        fill=DARK_BG,
        stroke={"thickness": 1, "fill": DARK_BORDER_LIGHT},
        corner_radius=40,
        layout="vertical",
        children=screen_children
    )


# -------------------------------------------------------------
# Document Assembler
# -------------------------------------------------------------
def generate_full_document():
    # 1. Colors
    def color_swatch(label, hex_code, desc=""):
        return frame(
            name=f"Swatch_{label}",
            width=260,
            height=64,
            fill=DARK_SURFACE_MED,
            stroke={"thickness": 1, "fill": DARK_BORDER_LIGHT},
            layout="horizontal",
            align_items="center",
            gap=12,
            padding=[8, 12],
            children=[
                rect(f"Box_{label}", width=40, height=40, fill=hex_code, corner_radius=4, stroke={"thickness": 1, "fill": "#FFFFFF20"}),
                frame(
                    name="SwatchInfo",
                    width="fit_content",
                    height="fit_content",
                    layout="vertical",
                    gap=2,
                    children=[
                        text(label, font_size=13, font_weight="bold", fill=DARK_HEADING),
                        text(f"{hex_code} {desc}", font_size=11, fill=DARK_SUBTLE)
                    ]
                )
            ]
        )

    dark_swatches = [
        color_swatch("Dark BG", DARK_BG, "Default background"),
        color_swatch("Surface Med", DARK_SURFACE_MED, "Cards / Dialogs"),
        color_swatch("Surface Strong", DARK_SURFACE_STR, "Navbars / Headers"),
        color_swatch("Brand", DARK_BRAND, "Muted retro purple"),
        color_swatch("Brand Medium", DARK_BRAND_MED, "Buttons / Accents"),
        color_swatch("Brand Soft", DARK_BRAND_SOFT, "Card borders"),
        color_swatch("Secondary Brand", DARK_SEC_BRAND, "Purple tint"),
        color_swatch("Tertiary Brand", DARK_TER_BRAND, "Mint focus green"),
        color_swatch("Quaternary Brand", DARK_QUAT_BRAND, "Sky blue accent"),
        color_swatch("Success", DARK_SUCCESS, "Quest completed"),
        color_swatch("Danger", DARK_DANGER, "Boss attacks / Errors"),
        color_swatch("Warning", DARK_WARNING, "Reminders / Points"),
        color_swatch("Heading Text", DARK_HEADING, "High-contrast"),
        color_swatch("Body Text", DARK_BODY, "Content text"),
        color_swatch("Subtle Text", DARK_SUBTLE, "Captions / Muted"),
        color_swatch("Border Default", DARK_BORDER, "1-2px solid lines")
    ]

    light_swatches = [
        color_swatch("Light Primary", LIGHT_BG, "Warm milk ivory"),
        color_swatch("Surface Med", LIGHT_SURFACE_MED, "Card surface"),
        color_swatch("Surface Strong", LIGHT_SURFACE_STR, "Elevated panels"),
        color_swatch("Light Brand", LIGHT_BRAND, "Retro warm orange"),
        color_swatch("Brand Soft", LIGHT_BRAND_SOFT, "Secondary apricot"),
        color_swatch("Secondary Brand", LIGHT_SEC_BRAND, "Warm amber"),
        color_swatch("Tertiary Brand", LIGHT_TER_BRAND, "Deep rust"),
        color_swatch("Success", LIGHT_SUCCESS, "Dark green"),
        color_swatch("Danger", LIGHT_DANGER, "Crimson red"),
        color_swatch("Warning", LIGHT_WARNING, "Gold amber"),
        color_swatch("Heading Text", LIGHT_HEADING, "Charcoal black"),
        color_swatch("Body Text", LIGHT_BODY, "Dark gray body")
    ]

    artboard_colors = frame(
        name="🎨 Design Tokens: Color System",
        width=920,
        height=1350,
        x=0,
        y=0,
        fill=DARK_BG,
        stroke={"thickness": 2, "fill": DARK_BORDER},
        padding=32,
        gap=24,
        children=[
            frame(
                name="ColorsHeader",
                width="fill_container",
                height="fit_content",
                layout="vertical",
                gap=6,
                children=[
                    text("MOLDO DESIGN SYSTEM — COLOR TOKENS", font_size=28, font_weight="bold", fill=DARK_HEADING),
                    text("Extracted directly from SegaColorTokens (Dark & Light Dual Themes). Retro Brutalist Palette.", font_size=14, fill=DARK_SUBTLE)
                ]
            ),
            text("DARK THEME PALETTE (DEFAULT 80-90% SCREEN COVERAGE)", font_size=16, font_weight="bold", fill=DARK_BRAND_MED),
            frame(
                name="DarkPaletteGrid",
                width="fill_container",
                height="fit_content",
                layout="horizontal",
                gap=12,
                children=[
                    frame("Col1", width=275, height="fit_content", layout="vertical", gap=10, children=dark_swatches[0:6]),
                    frame("Col2", width=275, height="fit_content", layout="vertical", gap=10, children=dark_swatches[6:11]),
                    frame("Col3", width=275, height="fit_content", layout="vertical", gap=10, children=dark_swatches[11:16])
                ]
            ),
            text("LIGHT THEME PALETTE (RETRO WARM IVORY & ORANGE)", font_size=16, font_weight="bold", fill=LIGHT_BRAND),
            frame(
                name="LightPaletteGrid",
                width="fill_container",
                height="fit_content",
                layout="horizontal",
                gap=12,
                children=[
                    frame("Col1", width=275, height="fit_content", layout="vertical", gap=10, children=light_swatches[0:4]),
                    frame("Col2", width=275, height="fit_content", layout="vertical", gap=10, children=light_swatches[4:8]),
                    frame("Col3", width=275, height="fit_content", layout="vertical", gap=10, children=light_swatches[8:12])
                ]
            )
        ]
    )

    # 2. Typography
    type_samples = [
        frame("T1", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
            text("H1 Display / 96px (NeoDunggeunmo Pro)", font_size=12, fill=DARK_SUBTLE),
            text("MOLDO 96", font_size=48, font_weight="bold", fill=DARK_HEADING)
        ]),
        frame("T2", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
            text("Pixel Number / 56px (MavenPro/Pixel)", font_size=12, fill=DARK_SUBTLE),
            text("24:59:00", font_size=40, font_weight="bold", font_family=FONT_FAMILY_NUM, fill=DARK_TER_BRAND)
        ]),
        frame("T3", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
            text("Pixel H1 / 48px (NeoDunggeunmo Pro)", font_size=12, fill=DARK_SUBTLE),
            text("오늘의 집중 타이머", font_size=32, font_weight="bold", fill=DARK_HEADING)
        ]),
        frame("T4", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
            text("Pixel H4 / 22px (NeoDunggeunmo Pro)", font_size=12, fill=DARK_SUBTLE),
            text("슬럼프 마왕 격파 레이드 ⚔️", font_size=22, font_weight="bold", fill=DARK_HEADING)
        ]),
        frame("T5", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
            text("Body / 16px (SUIT / 1.6 LineHeight)", font_size=12, fill=DARK_SUBTLE),
            text("단시간 집중력을 끌어올려 목표를 달성하세요.", font_size=16, font_family=FONT_FAMILY_BODY, fill=DARK_BODY)
        ]),
        frame("T6", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
            text("Kicker & Caption / 12px (NeoDunggeunmo Pro)", font_size=12, fill=DARK_SUBTLE),
            text("SESSION PROGRESS 42%", font_size=12, font_weight="bold", fill=DARK_BRAND_MED, letter_spacing=1.5)
        ])
    ]

    spacing_samples = [
        frame(f"Sp_{s}", width="fill_container", height=32, layout="horizontal", align_items="center", gap=16, children=[
            text(f"{label} ({s}px)", font_size=12, fill=DARK_SUBTLE, width=120),
            rect(f"Bar_{s}", width=s*3, height=14, fill=DARK_TER_BRAND, corner_radius=2)
        ])
        for label, s in [("xxs", 4), ("xs", 8), ("sm", 16), ("md", 24), ("lg", 32), ("xl", 48), ("xxl", 64)]
    ]

    artboard_typography = frame(
        name="📐 Design Tokens: Typography & Spacing",
        width=920,
        height=1350,
        x=960,
        y=0,
        fill=DARK_BG,
        stroke={"thickness": 2, "fill": DARK_BORDER},
        padding=32,
        gap=24,
        children=[
            frame(
                name="TypeHeader",
                width="fill_container",
                height="fit_content",
                layout="vertical",
                gap=6,
                children=[
                    text("TYPOGRAPHY & SPACING SCALE", font_size=28, font_weight="bold", fill=DARK_HEADING),
                    text("Moldo Actual App Fonts: NeoDunggeunmo Pro (Pixel) + SUIT (Body) + MavenPro (Num).", font_size=14, fill=DARK_SUBTLE)
                ]
            ),
            text("TYPOGRAPHY HIERARCHY", font_size=16, font_weight="bold", fill=DARK_BRAND_MED),
            frame(
                name="TypeCard",
                width="fill_container",
                height="fit_content",
                fill=DARK_SURFACE_MED,
                stroke={"thickness": 1, "fill": DARK_BORDER_LIGHT},
                padding=20,
                gap=16,
                children=type_samples
            ),
            text("8PX SPACING SCALE & ELEVATION", font_size=16, font_weight="bold", fill=DARK_TER_BRAND),
            frame(
                name="SpacingCard",
                width="fill_container",
                height="fit_content",
                fill=DARK_SURFACE_MED,
                stroke={"thickness": 1, "fill": DARK_BORDER_LIGHT},
                padding=20,
                gap=10,
                children=spacing_samples
            ),
            text("SHADOW & BORDER TOKENS", font_size=16, font_weight="bold", fill=DARK_BRAND_MED),
            frame(
                name="ShadowCard",
                width="fill_container",
                height="fit_content",
                fill=DARK_SURFACE_MED,
                stroke={"thickness": 1, "fill": DARK_BORDER_LIGHT},
                padding=20,
                gap=12,
                children=[
                    text("• Button Block Shadow: offset (0, 5), blur 0, solid color with 4px border", font_size=13, fill=DARK_BODY),
                    text("• Soft Ring Shadow: multi-ring concentric borders for dialogs and cards", font_size=13, fill=DARK_BODY),
                    text("• Hard Radius (0px) for cards, inputs, dialogs; Pill Radius (9999px) for buttons & tags", font_size=13, fill=DARK_BODY)
                ]
            )
        ]
    )

    # 3. Components
    btn_variants_row = frame(
        name="ButtonVariants",
        width="fill_container",
        height="fit_content",
        layout="horizontal",
        gap=12,
        align_items="center",
        children=[
            build_button("Brand", variant="brand", size="base"),
            build_button("Secondary", variant="secondary", size="base"),
            build_button("Tertiary", variant="tertiary", size="base"),
            build_button("Success", variant="success", size="base"),
            build_button("Danger", variant="danger", size="base")
        ]
    )

    btn_sizes_row = frame(
        name="ButtonSizes",
        width="fill_container",
        height="fit_content",
        layout="horizontal",
        gap=12,
        align_items="center",
        children=[
            build_button("XS", size="xs"),
            build_button("SM", size="sm"),
            build_button("Base", size="base"),
            build_button("LG", size="lg"),
            build_button("With Icon", size="base", icon_name="play")
        ]
    )

    badges_row = frame(
        name="BadgesRow",
        width="fill_container",
        height="fit_content",
        layout="horizontal",
        gap=10,
        align_items="center",
        children=[
            build_badge("집중 중", variant="brand", icon_name="flame"),
            build_badge("휴식 중", variant="secondary", icon_name="coffee"),
            build_badge("완료", variant="success", icon_name="check"),
            build_badge("위험", variant="danger", icon_name="alert-triangle"),
            build_badge("LV. 4", variant="tertiary"),
            build_badge("BOX BADGE", variant="brand", pill=False)
        ]
    )

    chips_row = frame(
        name="ChipsRow",
        width="fill_container",
        height="fit_content",
        layout="horizontal",
        gap=10,
        children=[
            build_chip("전체", selected=True),
            build_chip("공부", selected=False),
            build_chip("개발", selected=False),
            build_chip("독서", selected=False),
            build_chip("디자인", selected=False)
        ]
    )

    artboard_components = frame(
        name="🧩 Component Library: Atoms & Molecules",
        width=920,
        height=1350,
        x=1920,
        y=0,
        fill=DARK_BG,
        stroke={"thickness": 2, "fill": DARK_BORDER},
        padding=32,
        gap=24,
        children=[
            frame(
                name="CompHeader",
                width="fill_container",
                height="fit_content",
                layout="vertical",
                gap=6,
                children=[
                    text("MOLDO ATOMIC COMPONENTS", font_size=28, font_weight="bold", fill=DARK_HEADING),
                    text("Chunky pill buttons, sharp brutalist inputs, badges, chips and cards.", font_size=14, fill=DARK_SUBTLE)
                ]
            ),
            text("BUTTONS (SEGA BUTTON VARIANTS & SIZES)", font_size=16, font_weight="bold", fill=DARK_BRAND_MED),
            frame(
                name="ButtonsPanel",
                width="fill_container",
                height="fit_content",
                fill=DARK_SURFACE_MED,
                stroke={"thickness": 1, "fill": DARK_BORDER_LIGHT},
                padding=20,
                gap=16,
                children=[btn_variants_row, btn_sizes_row]
            ),
            text("BADGES & SELECTION CHIPS", font_size=16, font_weight="bold", fill=DARK_TER_BRAND),
            frame(
                name="BadgesPanel",
                width="fill_container",
                height="fit_content",
                fill=DARK_SURFACE_MED,
                stroke={"thickness": 1, "fill": DARK_BORDER_LIGHT},
                padding=20,
                gap=16,
                children=[badges_row, chips_row]
            ),
            text("TEXT FIELDS (SEGA TEXT FIELD)", font_size=16, font_weight="bold", fill=DARK_BRAND_MED),
            frame(
                name="InputsPanel",
                width="fill_container",
                height="fit_content",
                fill=DARK_SURFACE_MED,
                stroke={"thickness": 1, "fill": DARK_BORDER_LIGHT},
                padding=20,
                gap=16,
                children=[
                    build_text_field("목표 이름", value="자격증 취득 공부 🎯", status="focused"),
                    build_text_field("그룹 설명", hint="어떤 모임인지 소개해 주세요 (최대 50자)")
                ]
            ),
            text("BOTTOM NAVIGATION BAR", font_size=16, font_weight="bold", fill=DARK_BRAND_MED),
            build_bottom_nav(active_index=0)
        ]
    )

    # 4. Main Screens
    # Timer Idle (Faithfully matches lib/ui/timer/timer_screen.dart)
    timer_idle_body = [
        # Top Header Row (SafeArea -> Column in timer_screen.dart)
        frame("TimerHeaderRow", width="fill_container", height="fit_content", layout="vertical", gap=4, children=[
            text("오늘의 몰두", font_size=12, font_weight="bold", fill=DARK_SUBTLE, letter_spacing=1.2),
            text("일반 몰두", font_size=22, font_weight="bold", fill=DARK_HEADING, letter_spacing=0.5)
        ]),

        # Main SegaCard (_buildSummaryCard in timer_screen.dart)
        build_card("SummaryMainCard", [
            build_badge("일반 몰두 · 성장 코칭", variant="warning", pill=True),
            frame("FocusDisplayRow", width="fill_container", height="fit_content", layout="horizontal", align_items="end", gap=6, children=[
                text("25", font_size=56, font_weight="bold", font_family=FONT_FAMILY_NUM, fill=DARK_HEADING, letter_spacing=0.3),
                frame("UnitWrap", width="fit_content", height="fit_content", padding=[0, 0, 8, 0], children=[
                    text("분", font_size=20, fill=DARK_BODY, letter_spacing=0.6)
                ])
            ]),
            text("레벨이 정한 한 번의 집중 인터벌입니다.", font_size=12, fill=DARK_SUBTLE, letter_spacing=0.8),
            frame("SubCardsRow", width="fill_container", height="fit_content", layout="horizontal", gap=12, children=[
                frame("GoalCard", width="fill_container", height="fit_content", fill=DARK_SURFACE_STR, padding=12, layout="vertical", gap=4, children=[
                    text("오늘 총 목표", font_size=12, font_weight="bold", fill=DARK_SUBTLE),
                    text("2시간", font_size=18, font_weight="bold", fill=DARK_HEADING)
                ]),
                frame("BreakCard", width="fill_container", height="fit_content", fill=DARK_SURFACE_STR, padding=12, layout="vertical", gap=4, children=[
                    text("랜덤 휴식", font_size=12, font_weight="bold", fill=DARK_SUBTLE),
                    text("5-10분", font_size=18, font_weight="bold", fill=DARK_HEADING)
                ])
            ])
        ], fill=DARK_SURFACE_MED, padding=[28, 22], border_color=DARK_BORDER),

        # Action Buttons Row (_buildActionButtons in timer_screen.dart)
        frame("ActionButtonsRow", width="fill_container", height="fit_content", layout="horizontal", gap=10, children=[
            build_button("목표 선택", variant="dark", size="base", fixed_width=136),
            build_button("바로 시작", variant="brand", size="base", fixed_width=204)
        ]),

        # Therapy Banner (timer_screen.dart line 2448)
        build_card("TherapyBanner", [
            frame("TherapyRow", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                frame("TherapyTexts", width="fit_content", height="fit_content", layout="vertical", gap=4, children=[
                    text("집중력 강화 테라피", font_size=14, font_weight="bold", fill=DARK_HEADING),
                    text("호흡 가이드와 백색소음으로 깊은 몰두를 도와줍니다.", font_size=11, fill=DARK_SUBTLE)
                ]),
                text("열기", font_size=12, font_weight="bold", fill=DARK_SUBTLE)
            ])
        ], padding=16),

        # Timeline Card (timer_screen.dart line 2491)
        build_card("TimelineCard", [
            text("집중 및 휴식 타임라인", font_size=14, font_weight="bold", fill=DARK_HEADING),
            frame("EmptyTimeline", width="fill_container", height=50, layout="vertical", justify_content="center", align_items="center", children=[
                text("아직 시작된 세션이 없습니다", font_size=12, fill=DARK_SUBTLE)
            ])
        ], padding=16)
    ]
    screen_timer_idle = build_mobile_screen("📱 [Tab 1] Focus Timer - Idle", "오늘의 몰두", 0, timer_idle_body, x=0, y=1400, show_app_bar=False, body_padding=[20, 20], body_gap=20)

    # Timer Active (Focusing state with 240x240 circular timer)
    timer_active_body = [
        frame("TimerHeaderRow", width="fill_container", height="fit_content", layout="vertical", gap=4, children=[
            text("오늘의 몰두", font_size=12, font_weight="bold", fill=DARK_SUBTLE, letter_spacing=1.2),
            text("집중 세션", font_size=22, font_weight="bold", fill=DARK_HEADING, letter_spacing=0.5)
        ]),

        build_card("CircularTimerCard", [
            frame("GaugeWrapper", width="fill_container", height="fit_content", layout="vertical", align_items="center", justify_content="center", children=[
                frame("CircularGauge", width=220, height=220, fill=DARK_SURFACE_STR, stroke={"thickness": 6, "fill": DARK_BRAND}, corner_radius=9999,
                      layout="vertical", justify_content="center", align_items="center", gap=10, children=[
                          text("집중 세션", font_size=13, font_weight="bold", fill=DARK_BRAND, letter_spacing=0.5),
                          text("24:35", font_size=48, font_weight="bold", font_family=FONT_FAMILY_NUM, fill=DARK_HEADING, letter_spacing=0.3)
                      ])
            ]),
            frame("GoalAchievementRow", width="fill_container", height="fit_content", layout="horizontal", justify_content="center", align_items="center", gap=6, children=[
                icon("FlagIco", "flag", size=14, fill=DARK_BRAND),
                text("목표 달성도 35.0%", font_size=12, font_weight="bold", fill=DARK_SUBTLE)
            ])
        ], fill=DARK_SURFACE_MED, padding=[28, 22]),

        frame("ActionSection", width="fill_container", height="fit_content", layout="vertical", align_items="center", gap=10, children=[
            frame("MainActionRow", width="fill_container", height="fit_content", layout="horizontal", gap=10, children=[
                build_button("중단", variant="dark", size="base", fixed_width=136),
                build_button("일시정지", variant="warning", size="base", fixed_width=204)
            ]),
            build_button("리셋", variant="ghost", size="xs", icon_name="refresh-cw")
        ]),

        build_card("TherapyBanner", [
            frame("TherapyRow", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                frame("TherapyTexts", width="fit_content", height="fit_content", layout="vertical", gap=4, children=[
                    text("집중력 강화 테라피", font_size=14, font_weight="bold", fill=DARK_HEADING),
                    text("호흡 가이드와 백색소음으로 깊은 몰두를 도와줍니다.", font_size=11, fill=DARK_SUBTLE)
                ]),
                text("열기", font_size=12, font_weight="bold", fill=DARK_SUBTLE)
            ])
        ], padding=16),

        build_card("TimelineCard", [
            text("집중 및 휴식 타임라인", font_size=14, font_weight="bold", fill=DARK_HEADING),
            frame("PairTile1", width="fill_container", height="fit_content", fill=DARK_SURFACE_STR, stroke={"thickness": 1, "fill": DARK_BORDER},
                  layout="horizontal", align_items="center", gap=12, padding=[8, 12], children=[
                      frame("Badge1", width=28, height=28, corner_radius=9999, fill=DARK_SURFACE_MED, layout="vertical", justify_content="center", align_items="center", children=[
                          text("1", font_size=12, font_weight="bold", fill=DARK_BRAND)
                      ]),
                      frame("PairTexts", width="fit_content", height="fit_content", layout="vertical", gap=2, children=[
                          text("1회차 집중 25분", font_size=13, font_weight="bold", fill=DARK_HEADING),
                          text("휴식 5분", font_size=11, fill=DARK_SUBTLE)
                      ])
                  ])
        ], padding=16)
    ]
    screen_timer_active = build_mobile_screen("📱 [Tab 1] Focus Timer - Active", "몰두 중", 0, timer_active_body, x=430, y=1400, show_app_bar=False, body_padding=[20, 20], body_gap=20)

    # Timer Breaking (휴식 세션 & 휴식 게임 배너 노출)
    timer_breaking_body = [
        frame("TimerHeaderRow", width="fill_container", height="fit_content", layout="vertical", gap=4, children=[
            text("오늘의 몰두", font_size=12, font_weight="bold", fill=DARK_SUBTLE, letter_spacing=1.2),
            text("휴식 세션", font_size=22, font_weight="bold", fill=DARK_HEADING, letter_spacing=0.5)
        ]),

        build_card("CircularBreakCard", [
            frame("GaugeWrapper", width="fill_container", height="fit_content", layout="vertical", align_items="center", justify_content="center", children=[
                frame("CircularBreakGauge", width=220, height=220, fill=DARK_SURFACE_STR, stroke={"thickness": 6, "fill": DARK_CYAN}, corner_radius=9999,
                      layout="vertical", justify_content="center", align_items="center", gap=10, children=[
                          text("휴식 세션", font_size=13, font_weight="bold", fill=DARK_CYAN, letter_spacing=0.5),
                          text("04:42", font_size=48, font_weight="bold", font_family=FONT_FAMILY_NUM, fill=DARK_HEADING, letter_spacing=0.3)
                      ])
            ]),
            frame("GoalAchievementRow", width="fill_container", height="fit_content", layout="horizontal", justify_content="center", align_items="center", gap=6, children=[
                icon("FlagIco", "flag", size=14, fill=DARK_CYAN),
                text("목표 달성도 41.7%", font_size=12, font_weight="bold", fill=DARK_SUBTLE)
            ])
        ], fill=DARK_SURFACE_MED, padding=[28, 22]),

        frame("ActionSection", width="fill_container", height="fit_content", layout="vertical", align_items="center", gap=10, children=[
            frame("MainActionRow", width="fill_container", height="fit_content", layout="horizontal", gap=10, children=[
                build_button("중단", variant="dark", size="base", fixed_width=136),
                build_button("일시정지", variant="warning", size="base", fixed_width=204)
            ]),
            build_button("리셋", variant="ghost", size="xs", icon_name="refresh-cw")
        ]),

        # 휴식 게임 배너 (Flutter timer_screen.dart line 2399: 휴식 중에만 노출!)
        build_card("BreakGameBanner", [
            frame("BreakGameRow", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                frame("GameTexts", width="fit_content", height="fit_content", layout="vertical", gap=4, children=[
                    text("휴식 게임 🎮", font_size=14, font_weight="bold", fill=DARK_HEADING),
                    text("휴식 중에만 짧게 여는 보조 기능입니다.", font_size=11, fill=DARK_SUBTLE)
                ]),
                text("열기", font_size=12, font_weight="bold", fill=DARK_SUBTLE)
            ])
        ], padding=16, border_color=DARK_CYAN),

        build_card("TherapyBanner", [
            frame("TherapyRow", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                frame("TherapyTexts", width="fit_content", height="fit_content", layout="vertical", gap=4, children=[
                    text("집중력 강화 테라피", font_size=14, font_weight="bold", fill=DARK_HEADING),
                    text("호흡 가이드와 백색소음으로 깊은 몰두를 도와줍니다.", font_size=11, fill=DARK_SUBTLE)
                ]),
                text("열기", font_size=12, font_weight="bold", fill=DARK_SUBTLE)
            ])
        ], padding=16),

        build_card("TimelineCard", [
            text("집중 및 휴식 타임라인", font_size=14, font_weight="bold", fill=DARK_HEADING),
            frame("PairTile1", width="fill_container", height="fit_content", fill=DARK_SURFACE_STR, stroke={"thickness": 1, "fill": DARK_BORDER},
                  layout="horizontal", align_items="center", gap=12, padding=[8, 12], children=[
                      frame("Badge1", width=28, height=28, corner_radius=9999, fill=DARK_SURFACE_MED, layout="vertical", justify_content="center", align_items="center", children=[
                          text("1", font_size=12, font_weight="bold", fill=DARK_BRAND)
                      ]),
                      frame("PairTexts", width="fit_content", height="fit_content", layout="vertical", gap=2, children=[
                          text("1회차 집중 25분", font_size=13, font_weight="bold", fill=DARK_HEADING),
                          text("휴식 5분", font_size=11, fill=DARK_SUBTLE)
                      ])
                  ])
        ], padding=16)
    ]
    screen_timer_breaking = build_mobile_screen("📱 [Tab 1] Focus Timer - Breaking", "휴식 중", 0, timer_breaking_body, x=860, y=1400, show_app_bar=False, body_padding=[20, 20], body_gap=20)

    # Social Square (Matches lib/ui/social/social_feed_screen.dart)
    social_body = [
        build_card("BossRaidCard", [
            frame("BossHeader", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
                text("⚔️ 시즌 보스: 슬럼프 마왕", font_size=14, font_weight="bold", fill=DARK_DANGER),
                build_badge("LV. 4 RAID", variant="danger")
            ]),
            frame("BossHpBar", width="fill_container", height=10, fill=DARK_BG, corner_radius=9999, children=[
                rect("HpFill", width=180, height=10, fill=DARK_DANGER, corner_radius=9999)
            ]),
            frame("HpTextRow", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
                text("HP 6,850 / 10,000", font_size=11, font_weight="bold", fill=DARK_SUBTLE),
                text("보상: 💎 50 + 500 EXP", font_size=11, font_weight="bold", fill=DARK_WARNING)
            ]),
            build_button("출석하고 보스 타격하기 💥", variant="danger", size="base", full_width=True)
        ], border_color=DARK_DANGER),

        frame("CategoryRow", width="fill_container", height="fit_content", layout="horizontal", gap=8, children=[
            build_chip("전체", selected=True),
            build_chip("공부"),
            build_chip("개발"),
            build_chip("독서"),
            build_chip("디자인")
        ]),

        build_card("GroupCard1", [
            frame("G1Head", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
                text("모각코 개발자 모임 💻", font_size=15, font_weight="bold", fill=DARK_HEADING),
                build_badge("8/10명", variant="brand")
            ]),
            text("매일 퇴근 후 2시간 몰두 코딩 진행 중. 지각 시 벌금 젬 차감!", font_size=12, fill=DARK_BODY),
            frame("G1Foot", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                text("목표: 2시간 · 월/수/금", font_size=11, fill=DARK_SUBTLE),
                build_button("모임 입장", variant="brand", size="xs")
            ])
        ])
    ]
    screen_social = build_mobile_screen("📱 [Tab 2] Social Square - Explore", "몰두 모임 스퀘어", 1, social_body, x=1290, y=1400)

    # Focus Garden (Matches lib/ui/garden/garden_screen.dart & focus_garden_widget.dart)
    garden_body = [
        # Top Status Bar
        frame("GardenTopBar", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
            frame("LvlStreak", width="fit_content", height="fit_content", layout="horizontal", gap=6, align_items="center", children=[
                build_badge("LV. 4", variant="tertiary"),
                text("🔥 7일 연속", font_size=13, font_weight="bold", fill=DARK_HEADING)
            ]),
            frame("GemAndShop", width="fit_content", height="fit_content", layout="horizontal", gap=10, align_items="center", children=[
                text("💎 350", font_size=13, font_weight="bold", fill=DARK_WARNING),
                build_button("씨앗 상점", variant="tertiary", size="xs")
            ])
        ]),

        # Stone / Avatar Garden Card
        build_card("StoneGardenCard", [
            frame("StoneCardContent", width="fill_container", height="fit_content", layout="vertical", align_items="center", gap=12, children=[
                text("정원 🌳", font_size=16, font_weight="bold", fill=DARK_HEADING),
                frame("AvatarCircle", width=100, height=100, corner_radius=9999, fill=DARK_SURFACE_STR, stroke={"thickness": 2, "fill": DARK_BRAND},
                      layout="vertical", justify_content="center", align_items="center", children=[
                          text("🧙‍♂️", font_size=20),
                          text("(・ω・)", font_size=16, font_weight="bold", fill=DARK_HEADING),
                          text("🧣", font_size=14)
                      ]),
                build_button("돌멩이 꾸미기 🪨", variant="secondary", size="xs", icon_name="shirt"),
                text("Lv.4  |  작은 싹 돌멩이", font_size=14, font_weight="bold", fill=DARK_HEADING),
                frame("ExpBar", width="fill_container", height=8, fill=DARK_BG, corner_radius=9999, children=[
                    rect("ExpFill", width=140, height=8, fill=DARK_SEC_BRAND, corner_radius=9999)
                ]),
                text("EXP 120 / 300", font_size=11, font_weight="bold", fill=DARK_SUBTLE)
            ])
        ], border_color=DARK_BRAND),

        # Garden Plot Card
        build_card("GardenPlotCard", [
            text("몰두 정원 화단", font_size=14, font_weight="bold", fill=DARK_HEADING),
            frame("PlotGrid", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
                frame("Plot1", width=70, height=80, fill=DARK_BG, stroke={"thickness": 1, "fill": DARK_BORDER}, layout="vertical", justify_content="center", align_items="center", gap=4, children=[
                    text("🌱", font_size=24),
                    text("새싹", font_size=10, fill=DARK_SUBTLE)
                ]),
                frame("Plot2", width=70, height=80, fill=DARK_BG, stroke={"thickness": 1, "fill": DARK_BORDER}, layout="vertical", justify_content="center", align_items="center", gap=4, children=[
                    text("🌻", font_size=24),
                    text("해바라기", font_size=10, fill=DARK_SUBTLE)
                ]),
                frame("Plot3", width=70, height=80, fill=DARK_BG, stroke={"thickness": 1, "fill": DARK_BORDER}, layout="vertical", justify_content="center", align_items="center", gap=4, children=[
                    text("🍎", font_size=24),
                    text("사과나무", font_size=10, fill=DARK_SUBTLE)
                ]),
                frame("Plot4", width=70, height=80, fill=DARK_BG, stroke={"thickness": 1, "fill": DARK_BORDER}, layout="vertical", justify_content="center", align_items="center", gap=4, children=[
                    text("🪴", font_size=24),
                    text("빈 화분", font_size=10, fill=DARK_SUBTLE)
                ])
            ])
        ])
    ]
    screen_garden = build_mobile_screen("📱 [Tab 3] Focus Garden - Main", "정원 🌳", 2, garden_body, x=1720, y=1400)

    # My Page (Matches lib/ui/my_page/my_page_screen.dart)
    mypage_body = [
        # Top Profile Header (SafeArea in Flutter)
        frame("ProfileHeaderRow", width="fill_container", height="fit_content", layout="horizontal", align_items="center", justify_content="space_between", children=[
            frame("UserGroup", width="fit_content", height="fit_content", layout="horizontal", align_items="center", gap=14, children=[
                frame("AvatarCircle", width=56, height=56, corner_radius=9999, fill=DARK_SURFACE_STR, stroke={"thickness": 2, "fill": DARK_BRAND},
                      layout="vertical", justify_content="center", align_items="center", children=[
                          text("몰", font_size=20, font_weight="bold", fill=DARK_HEADING)
                      ]),
                frame("UserTexts", width="fit_content", height="fit_content", layout="vertical", gap=4, children=[
                    text("몰두하는 맹수 님", font_size=18, font_weight="bold", fill=DARK_HEADING),
                    text("오늘도 몰두 완료!", font_size=12, fill=DARK_SUBTLE)
                ])
            ]),
            icon("SettingsGear", "settings", size=22, fill=DARK_BODY)
        ]),

        # Core Metrics Summary Card
        build_card("CoreStatsCard", [
            frame("StatsRow", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_around", children=[
                frame("Col1", width="fit_content", height="fit_content", layout="vertical", align_items="center", gap=4, children=[
                    icon("TimeIco", "clock", size=18, fill=DARK_BODY),
                    text("14시간 20분", font_size=14, font_weight="bold", fill=DARK_HEADING),
                    text("총 집중", font_size=11, fill=DARK_SUBTLE)
                ]),
                frame("Col2", width="fit_content", height="fit_content", layout="vertical", align_items="center", gap=4, children=[
                    icon("ZapIco", "zap", size=18, fill=DARK_WARNING),
                    text("85.4%", font_size=14, font_weight="bold", fill=DARK_HEADING),
                    text("평균 달성률", font_size=11, fill=DARK_SUBTLE)
                ]),
                frame("Col3", width="fit_content", height="fit_content", layout="vertical", align_items="center", gap=4, children=[
                    icon("CalIco", "calendar", size=18, fill=DARK_TER_BRAND),
                    text("12일", font_size=14, font_weight="bold", fill=DARK_HEADING),
                    text("누적 일수", font_size=11, fill=DARK_SUBTLE)
                ])
            ])
        ], padding=16),

        # Streak Card
        build_card("StreakCard", [
            frame("StreakHead", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                frame("FlameInfo", width="fit_content", height="fit_content", layout="horizontal", gap=6, align_items="center", children=[
                    icon("FlameIco", "flame", size=22, fill="#E07A5F"),
                    text("7일 연속 몰두 달성!", font_size=15, font_weight="bold", fill=DARK_HEADING)
                ]),
                build_badge("스트릭", variant="brand")
            ]),
            text("누적 집중 시간: 42시간 30분 · 성공 세션: 68회", font_size=12, fill=DARK_SUBTLE)
        ], border_color=DARK_BRAND),

        # Routine Card
        build_card("RoutineCard", [
            text("주간 루틴 달성표", font_size=14, font_weight="bold", fill=DARK_HEADING),
            frame("DaysRow", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
                frame(f"Day_{d}", width=40, height=52, fill=DARK_BG, stroke={"thickness": 1, "fill": DARK_TER_BRAND if d != "일" else DARK_BORDER_LIGHT},
                      layout="vertical", justify_content="center", align_items="center", gap=2, children=[
                          text(d, font_size=11, fill=DARK_SUBTLE),
                          icon(f"Chk_{d}", "check" if d != "일" else "clock", size=14, fill=DARK_TER_BRAND if d != "일" else DARK_SUBTLE),
                          text("60m", font_size=9, fill=DARK_TER_BRAND if d != "일" else DARK_SUBTLE)
                      ])
                for d in ["월", "화", "수", "목", "금", "토", "일"]
            ])
        ]),

        # Focus Trend Chart Card
        build_card("ChartCard", [
            text("최근 7일 집중 추이 (fl_chart)", font_size=14, font_weight="bold", fill=DARK_HEADING),
            frame("ChartBars", width="fill_container", height=75, fill=DARK_BG, layout="horizontal", justify_content="space_around", align_items="end", padding=[10, 10], children=[
                rect("B1", width=18, height=35, fill=DARK_BRAND, corner_radius=2),
                rect("B2", width=18, height=50, fill=DARK_BRAND, corner_radius=2),
                rect("B3", width=18, height=45, fill=DARK_BRAND, corner_radius=2),
                rect("B4", width=18, height=60, fill=DARK_BRAND, corner_radius=2),
                rect("B5", width=18, height=55, fill=DARK_BRAND, corner_radius=2),
                rect("B6", width=18, height=70, fill=DARK_BRAND_MED, corner_radius=2),
                rect("B7", width=18, height=40, fill=DARK_BRAND, corner_radius=2)
            ])
        ])
    ]
    screen_mypage = build_mobile_screen("📱 [Tab 4] My Page - Streak & Routine", "마이페이지", 3, mypage_body, x=2150, y=1400, show_app_bar=False, body_padding=[16, 16], body_gap=16)

    # Settings & Games Menu
    settings_body = [
        build_card("GeneralSettings", [
            text("일반 환경설정", font_size=14, font_weight="bold", fill=DARK_HEADING),
            frame("LangRow", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                text("언어 (Language)", font_size=13, fill=DARK_BODY),
                frame("LangChips", width="fit_content", height="fit_content", layout="horizontal", gap=6, children=[
                    build_chip("한국어", selected=True),
                    build_chip("English", selected=False)
                ])
            ]),
            frame("ThemeRow", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                text("테마 모드", font_size=13, fill=DARK_BODY),
                frame("ThemeChips", width="fit_content", height="fit_content", layout="horizontal", gap=6, children=[
                    build_chip("시스템"),
                    build_chip("라이트"),
                    build_chip("다크", selected=True)
                ])
            ])
        ]),

        build_card("GameZoneBanner", [
            frame("GZHead", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                text("집중력 미니게임 존 🎮", font_size=15, font_weight="bold", fill=DARK_HEADING),
                build_badge("HOT", variant="danger")
            ]),
            text("집중 전 3분 뇌 워밍업! 잡념을 차단하고 인지 제어력을 강화하세요.", font_size=12, fill=DARK_SUBTLE),
            frame("GItem1", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                frame("G1Text", width="fit_content", height="fit_content", layout="vertical", gap=2, children=[
                    text("잡념 브레이커 ⚔️", font_size=13, font_weight="bold", fill=DARK_HEADING),
                    text("순발력 · 최고 1,240점", font_size=11, fill=DARK_SUBTLE)
                ]),
                build_button("도전", variant="brand", size="xs")
            ]),
            frame("GItem2", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                frame("G2Text", width="fit_content", height="fit_content", layout="vertical", gap=2, children=[
                    text("스트루프 컬러 매처 🧠", font_size=13, font_weight="bold", fill=DARK_HEADING),
                    text("인지 제어 · 최고 850점", font_size=11, fill=DARK_SUBTLE)
                ]),
                build_button("도전", variant="secondary", size="xs")
            ]),
            frame("GItem3", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                frame("G3Text", width="fit_content", height="fit_content", layout="vertical", gap=2, children=[
                    text("집중 짝맞추기 🧩", font_size=13, font_weight="bold", fill=DARK_HEADING),
                    text("기억력 · 최고 620점", font_size=11, fill=DARK_SUBTLE)
                ]),
                build_button("도전", variant="tertiary", size="xs")
            ]),
            frame("GItem4", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                frame("G4Text", width="fit_content", height="fit_content", layout="vertical", gap=2, children=[
                    text("평온 호흡 플로우 🧘", font_size=13, font_weight="bold", fill=DARK_HEADING),
                    text("마음 안정 · 동기화 95%", font_size=11, fill=DARK_SUBTLE)
                ]),
                build_button("시작", variant="success", size="xs")
            ])
        ], border_color=DARK_BRAND_MED)
    ]
    screen_settings = build_mobile_screen("📱 [Settings] Settings & Game Zone Menu", "설정", 3, settings_body, x=2580, y=1400)


    # -------------------------------------------------------------
    # Row 3: Detail Screens & Stone Customization
    # -------------------------------------------------------------

    # Screen 7: 돌멩이 꾸미기 상점 (Stone Avatar Customization Shop)
    stone_shop_body = [
        # Stone Live Preview Card
        build_card("StonePreviewCard", [
            frame("StonePreviewStage", width="fill_container", height=150, fill=DARK_BG, stroke={"thickness": 2, "fill": DARK_BRAND},
                  layout="vertical", justify_content="center", align_items="center", gap=6, children=[
                      # Layered Stone representation
                      frame("StoneAvatarSprite", width=80, height=80, fill=DARK_SURFACE_STR, stroke={"thickness": 3, "fill": DARK_BRAND_MED}, corner_radius=9999,
                            layout="vertical", justify_content="center", align_items="center", children=[
                                text("🧙‍♂️", font_size=20),
                                text("(・ω・)", font_size=15, font_weight="bold", fill=DARK_HEADING),
                                text("🧣", font_size=16)
                            ]),
                      text("내 돌멩이: Lv.3 청년 돌멩이", font_size=14, font_weight="bold", fill=DARK_HEADING),
                      text("보유 재화: 💎 150 GEMS", font_size=12, font_weight="bold", fill=DARK_WARNING)
                  ]),
            text("집중으로 획득한 젬을 사용하여 돌멩이를 장식하세요!", font_size=12, fill=DARK_SUBTLE)
        ]),

        # Category Slots
        frame("SlotChips", width="fill_container", height="fit_content", layout="horizontal", gap=8, children=[
            build_chip("머리", selected=True),
            build_chip("얼굴"),
            build_chip("목"),
            build_chip("등/오라")
        ]),

        # Decoration Items List
        build_card("DecoItemsList", [
            # Item 1 (Equipped)
            frame("Item1", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                frame("I1Info", width="fit_content", height="fit_content", layout="horizontal", gap=10, align_items="center", children=[
                    frame("I1Icon", width=44, height=44, fill=DARK_BG, stroke={"thickness": 1, "fill": DARK_BORDER_LIGHT},
                          layout="vertical", justify_content="center", align_items="center", children=[text("🧙‍♂️", font_size=20)]),
                    frame("I1Text", width="fit_content", height="fit_content", layout="vertical", gap=2, children=[
                        text("마법사 모자 (머리)", font_size=13, font_weight="bold", fill=DARK_HEADING),
                        text("💎 700 GEMS", font_size=11, fill=DARK_SUBTLE)
                    ])
                ]),
                build_button("장착 중 ✓", variant="secondary", size="xs")
            ]),
            # Item 2 (Owned)
            frame("Item2", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                frame("I2Info", width="fit_content", height="fit_content", layout="horizontal", gap=10, align_items="center", children=[
                    frame("I2Icon", width=44, height=44, fill=DARK_BG, stroke={"thickness": 1, "fill": DARK_BORDER_LIGHT},
                          layout="vertical", justify_content="center", align_items="center", children=[text("👓", font_size=20)]),
                    frame("I2Text", width="fit_content", height="fit_content", layout="vertical", gap=2, children=[
                        text("동글 안경 (얼굴)", font_size=13, font_weight="bold", fill=DARK_HEADING),
                        text("보유 중", font_size=11, fill=DARK_TER_BRAND)
                    ])
                ]),
                build_button("장착하기", variant="brand", size="xs")
            ]),
            # Item 3 (Shop purchase)
            frame("Item3", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                frame("I3Info", width="fit_content", height="fit_content", layout="horizontal", gap=10, align_items="center", children=[
                    frame("I3Icon", width=44, height=44, fill=DARK_BG, stroke={"thickness": 1, "fill": DARK_BORDER_LIGHT},
                          layout="vertical", justify_content="center", align_items="center", children=[text("🔥", font_size=20)]),
                    frame("I3Text", width="fit_content", height="fit_content", layout="vertical", gap=2, children=[
                        text("불꽃 오라 (등)", font_size=13, font_weight="bold", fill=DARK_HEADING),
                        text("💎 500 GEMS", font_size=11, fill=DARK_WARNING)
                    ])
                ]),
                build_button("구매하기", variant="brand", size="xs")
            ]),
            # Item 4
            frame("Item4", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                frame("I4Info", width="fit_content", height="fit_content", layout="horizontal", gap=10, align_items="center", children=[
                    frame("I4Icon", width=44, height=44, fill=DARK_BG, stroke={"thickness": 1, "fill": DARK_BORDER_LIGHT},
                          layout="vertical", justify_content="center", align_items="center", children=[text("👑", font_size=20)]),
                    frame("I4Text", width="fit_content", height="fit_content", layout="vertical", gap=2, children=[
                        text("황금 왕관 (머리)", font_size=13, font_weight="bold", fill=DARK_HEADING),
                        text("💎 600 GEMS", font_size=11, fill=DARK_WARNING)
                    ])
                ]),
                build_button("구매하기", variant="brand", size="xs")
            ])
        ])
    ]
    screen_stone_shop = build_mobile_screen("📱 [Detail] 돌멩이 꾸미기 상점", "돌멩이 꾸미기 🪨", 2, stone_shop_body, x=0, y=2350, show_bottom_nav=False, back_button=True)

    # Screen 8: 모임 상세 & 보스 마왕 레이드 실시간 전투 뷰
    group_detail_body = [
        build_card("GroupHeaderCard", [
            frame("GH1", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
                text("모각코 개발자 모임 💻", font_size=16, font_weight="bold", fill=DARK_HEADING),
                build_badge("방장", variant="tertiary")
            ]),
            text("퇴근 후 저녁 8시~10시 집중 코딩 · 지각 시 벌금 젬 50개 차감!", font_size=12, fill=DARK_BODY),
            frame("GH2", width="fill_container", height="fit_content", layout="horizontal", gap=12, children=[
                text("멤버: 8 / 10명", font_size=11, fill=DARK_SUBTLE),
                text("약속 시간: 20:00", font_size=11, fill=DARK_TER_BRAND)
            ])
        ]),

        # Boss Raid Section
        build_card("BossBattleCard", [
            frame("BossTitle", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
                text("⚔️ 슬럼프 마왕 레이드 (시즌 4)", font_size=14, font_weight="bold", fill=DARK_DANGER),
                build_badge("LV. 4", variant="danger")
            ]),
            frame("BossHpContainer", width="fill_container", height=14, fill=DARK_BG, corner_radius=9999, children=[
                rect("BossHpFill", width=220, height=14, fill=DARK_DANGER, corner_radius=9999)
            ]),
            frame("HpRow", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
                text("HP 6,850 / 10,000 (68%)", font_size=11, font_weight="bold", fill=DARK_SUBTLE),
                text("남은 시간: 2일 14시간", font_size=11, fill=DARK_WARNING)
            ]),
            build_button("출석하고 보스 타격하기 (대미지 500) 💥", variant="danger", size="base", full_width=True)
        ], border_color=DARK_DANGER),

        # Leaderboard
        build_card("LeaderboardCard", [
            text("메이트별 누적 대미지 랭킹", font_size=14, font_weight="bold", fill=DARK_HEADING),
            frame("R1", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
                text("1위 🥇 코딩마스터 (돌멩이 Lv.4)", font_size=13, font_weight="bold", fill=DARK_HEADING),
                text("2,450 DMG", font_size=13, font_weight="bold", fill=DARK_TER_BRAND)
            ]),
            frame("R2", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
                text("2위 🥈 몰두러 #2841 (나)", font_size=13, fill=DARK_BODY),
                text("1,820 DMG", font_size=13, fill=DARK_BRAND_MED)
            ]),
            frame("R3", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
                text("3위 🥉 미라클러", font_size=13, fill=DARK_SUBTLE),
                text("1,200 DMG", font_size=13, fill=DARK_SUBTLE)
            ])
        ])
    ]
    screen_group_detail = build_mobile_screen("📱 [Detail] 모임 상세 & 보스 마왕 레이드", "모임 상세", 1, group_detail_body, x=430, y=2350, show_bottom_nav=False, back_button=True)

    # Screen 9: 세션 시작 설정 바텀 시트 (Session Start Setup - Matches lib/ui/timer/widget/session_start_sheet.dart)
    session_start_body = [
        build_card("SessionStartConfigCard", [
            text("SESSION READY", font_size=11, font_weight="bold", fill=DARK_SUBTLE, letter_spacing=1.2),
            text("몰두 세션 준비", font_size=18, font_weight="bold", fill=DARK_HEADING),
            text("어떤 목표를 향해 몰두할까요?", font_size=13, font_weight="bold", fill=DARK_HEADING),
            frame("GoalTile1", width="fill_container", height="fit_content", fill=DARK_SURFACE_STR, stroke={"thickness": 2, "fill": DARK_BRAND},
                  padding=12, layout="horizontal", justify_content="space_between", align_items="center", children=[
                      frame("T1Texts", width="fit_content", height="fit_content", layout="vertical", gap=2, children=[
                          text("일반 몰두 🎯", font_size=14, font_weight="bold", fill=DARK_HEADING),
                          text("1시간 30분 목표", font_size=11, fill=DARK_SUBTLE)
                      ]),
                      build_badge("선택됨", variant="brand")
                  ]),
            frame("GoalTile2", width="fill_container", height="fit_content", fill=DARK_BG, stroke={"thickness": 1, "fill": DARK_BORDER},
                  padding=12, layout="horizontal", justify_content="space_between", align_items="center", children=[
                      frame("T2Texts", width="fit_content", height="fit_content", layout="vertical", gap=2, children=[
                          text("모각코 개발자 모임 💻", font_size=14, font_weight="bold", fill=DARK_HEADING),
                          text("2시간 목표", font_size=11, fill=DARK_SUBTLE)
                      ]),
                      build_badge("모임", variant="dark")
                  ]),
            text("몰두 인터벌 리듬", font_size=13, font_weight="bold", fill=DARK_HEADING),
            frame("TimeChipsRow", width="fill_container", height="fit_content", layout="horizontal", gap=8, children=[
                build_chip("25분", selected=True),
                build_chip("30분"),
                build_chip("45분"),
                build_chip("50분")
            ]),
            text("랜덤 휴식 범위: 5분 ~ 10분", font_size=13, font_weight="bold", fill=DARK_HEADING),
            frame("BreakSliderBox", width="fill_container", height=40, fill=DARK_BG, stroke={"thickness": 1, "fill": DARK_BORDER_LIGHT},
                  layout="horizontal", justify_content="space_between", align_items="center", padding=[0, 12], children=[
                      text("최소: 05:00", font_size=12, fill=DARK_TER_BRAND),
                      text("🎲 룰렛 추첨", font_size=11, fill=DARK_SUBTLE),
                      text("최대: 10:00", font_size=12, fill=DARK_TER_BRAND)
                  ]),
            frame("SheetActions", width="fill_container", height="fit_content", layout="horizontal", gap=10, children=[
                build_button("취소", variant="ghost", size="base", fixed_width=100),
                build_button("몰두 시작하기 ▶", variant="brand", size="base", full_width=True)
            ])
        ], gap=12)
    ]
    screen_session_setup = build_mobile_screen("📱 [Detail] 세션 시작 설정 시트", "세션 준비", 0, session_start_body, x=860, y=2350, show_bottom_nav=False, back_button=True)

    # Screen 10: 집중 테라피 패널 (Meditation & ASMR Therapy Sheet - Matches lib/ui/timer/widget/meditation_therapy_widget.dart)
    therapy_body = [
        frame("TherapyTabs", width="fill_container", height="fit_content", layout="horizontal", gap=8, children=[
            build_chip("호흡 명상 🧘", selected=True),
            build_chip("백색소음 🎧", selected=False)
        ]),
        build_card("BoxBreathingCard", [
            text("4-4-4 박스 호흡 가이드", font_size=14, font_weight="bold", fill=DARK_HEADING),
            frame("PulsingCircleWrapper", width="fill_container", height=180, fill=DARK_BG, stroke={"thickness": 1, "fill": DARK_BORDER},
                  layout="vertical", justify_content="center", align_items="center", gap=8, children=[
                      frame("BubbleCircle", width=110, height=110, corner_radius=9999, fill=DARK_SURFACE_MED, stroke={"thickness": 4, "fill": DARK_BRAND},
                            layout="vertical", justify_content="center", align_items="center", gap=4,
                            children=[
                                text("들이마시기", font_size=13, font_weight="bold", fill=DARK_HEADING),
                                text("4초", font_size=20, font_weight="bold", font_family=FONT_FAMILY_NUM, fill=DARK_BRAND)
                            ]),
                      text("깊게 숨을 들이마시며 잡념을 비워내세요", font_size=11, fill=DARK_SUBTLE)
                  ]),
            build_button("호흡 일시 정지 ⏸", variant="secondary", size="base", full_width=True)
        ], border_color=DARK_BRAND),
        build_card("WhiteNoiseCard", [
            text("주변 백색소음 (ASMR)", font_size=14, font_weight="bold", fill=DARK_HEADING),
            frame("SoundRow", width="fill_container", height="fit_content", layout="horizontal", gap=8, children=[
                build_chip("빗소리 🌧", selected=True),
                build_chip("카페 ☕️"),
                build_chip("모닥불 🔥"),
                build_chip("파도 🌊")
            ]),
            frame("VolumeBar", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
                text("볼륨 조절", font_size=12, fill=DARK_SUBTLE),
                text("50%", font_size=12, font_weight="bold", fill=DARK_HEADING)
            ]),
            frame("SliderTrack", width="fill_container", height=8, fill=DARK_BG, corner_radius=9999, children=[
                rect("VolFill", width=160, height=8, fill=DARK_BRAND, corner_radius=9999)
            ])
        ])
    ]
    screen_therapy = build_mobile_screen("📱 [Detail] 집중 테라피 패널", "집중 테라피 🎧", 0, therapy_body, x=1290, y=2350, show_bottom_nav=False, back_button=True)

    # Screen 11: 룰렛 결과 모달
    roulette_modal = frame(
        name="📱 [Modal] 랜덤 휴식 룰렛 결과 팝업",
        width=390,
        height=844,
        x=1720,
        y=2350,
        fill="#000000B0",
        layout="vertical",
        justify_content="center",
        align_items="center",
        padding=20,
        children=[
            frame(
                name="RouletteModalCard",
                width="fill_container",
                height="fit_content",
                fill=DARK_SURFACE_MED,
                stroke={"thickness": 2, "fill": DARK_BORDER},
                padding=20,
                gap=16,
                effect=[{"type": "shadow", "offset": {"x": 0, "y": 6}, "blur": 0, "color": DARK_BRAND}],
                children=[
                    frame("RHead", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
                        text("ROULETTE RESULT", font_size=11, font_weight="bold", fill=DARK_SUBTLE, letter_spacing=1.2),
                        icon("CloseIco2", "x", size=18, fill=DARK_SUBTLE)
                    ]),
                    frame("ResultBigBox", width="fill_container", height=80, fill=DARK_BG, stroke={"thickness": 2, "fill": DARK_TER_BRAND},
                          layout="vertical", justify_content="center", align_items="center", gap=4, children=[
                              text("🎉 확정 휴식: 07:00", font_size=24, font_weight="bold", font_family=FONT_FAMILY_NUM, fill=DARK_TER_BRAND),
                              text("룰렛이 선정한 최적의 회복 시간", font_size=11, fill=DARK_SUBTLE)
                          ]),
                    text("수고하셨습니다! 눈을 감고 가벼운 스트레칭과 함께 뇌에 휴식을 선물하세요.", font_size=13, fill=DARK_BODY),
                    frame("RButtons", width="fill_container", height="fit_content", layout="horizontal", gap=10, children=[
                        build_button("건너뛰기", variant="ghost", size="base"),
                        build_button("휴식 시작 ▶", variant="brand", size="base", full_width=True)
                    ])
                ]
            )
        ]
    )

    # Screen 12: 메이트 프로필 다이얼로그
    mate_dialog = frame(
        name="📱 [Modal] 메이트 프로필 & 돌멩이 룩북",
        width=390,
        height=844,
        x=2150,
        y=2350,
        fill="#000000B0",
        layout="vertical",
        justify_content="center",
        align_items="center",
        padding=20,
        children=[
            frame(
                name="MateModalCard",
                width="fill_container",
                height="fit_content",
                fill=DARK_SURFACE_MED,
                stroke={"thickness": 2, "fill": DARK_BORDER},
                padding=20,
                gap=16,
                effect=[{"type": "shadow", "offset": {"x": 0, "y": 6}, "blur": 0, "color": DARK_BRAND}],
                children=[
                    frame("MateHead", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
                        text("MATE PROFILE", font_size=11, font_weight="bold", fill=DARK_SUBTLE, letter_spacing=1.2),
                        icon("CloseIco", "x", size=18, fill=DARK_SUBTLE)
                    ]),
                    frame("ProfileRow", width="fill_container", height="fit_content", layout="horizontal", gap=14, align_items="center", children=[
                        frame("StoneLookbook", width=64, height=64, fill=DARK_BG, stroke={"thickness": 2, "fill": DARK_TER_BRAND}, corner_radius=9999,
                              layout="vertical", justify_content="center", align_items="center", children=[
                                  text("👑", font_size=16),
                                  text("(・ω・)", font_size=13, font_weight="bold", fill=DARK_HEADING)
                              ]),
                        frame("MateTexts", width="fit_content", height="fit_content", layout="vertical", gap=2, children=[
                            text("코딩마스터 #7712", font_size=16, font_weight="bold", fill=DARK_HEADING),
                            text("집중 과목: 알고리즘 문제풀이", font_size=12, fill=DARK_BODY),
                            text("오늘 몰두 점수: 950 P 🔥", font_size=11, font_weight="bold", fill=DARK_TER_BRAND)
                        ])
                    ]),
                    frame("StatusQuote", width="fill_container", height="fit_content", fill=DARK_BG, padding=10, children=[
                        text('💬 "매일 2시간 꾸준함이 비범함을 만듭니다."', font_size=12, fill=DARK_BODY)
                    ]),
                    text("주간 몰두 잔디밭 (Weekly Garden)", font_size=12, font_weight="bold", fill=DARK_SUBTLE),
                    frame("MiniGardenGrid", width="fill_container", height=24, layout="horizontal", gap=6, children=[
                        rect("G1", width=38, height=20, fill=DARK_TER_BRAND, corner_radius=2),
                        rect("G2", width=38, height=20, fill=DARK_TER_BRAND, corner_radius=2),
                        rect("G3", width=38, height=20, fill=DARK_TER_BRAND, corner_radius=2),
                        rect("G4", width=38, height=20, fill=DARK_TER_BRAND, corner_radius=2),
                        rect("G5", width=38, height=20, fill=DARK_TER_BRAND, corner_radius=2),
                        rect("G6", width=38, height=20, fill=DARK_TER_BRAND, corner_radius=2),
                        rect("G7", width=38, height=20, fill=DARK_BORDER_LIGHT, corner_radius=2)
                    ]),
                    build_button("응원 젬 선물하기 💎5", variant="brand", size="base", full_width=True)
                ]
            )
        ]
    )


    # -------------------------------------------------------------
    # Row 4: 4 Focus Mini-Games Gameplay Screens
    # -------------------------------------------------------------

    # Game 1: 잡념 브레이커 (Distraction Slasher)
    slasher_body = [
        # Guide banner
        frame("SlasherGuide", width="fill_container", height="fit_content", fill=DARK_SURFACE_STR, stroke={"thickness": 1, "fill": DARK_BORDER_LIGHT},
              padding=[8, 12], layout="horizontal", justify_content="space_between", children=[
                  text("🔴 잡념: 탭하여 격파!", font_size=11, font_weight="bold", fill=DARK_DANGER),
                  text("🟢 몰입: 통과시키기!", font_size=11, font_weight="bold", fill=DARK_SUCCESS)
              ]),
        # HUD
        frame("SlasherHud", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
            text("점수: 840 P", font_size=16, font_weight="bold", fill=DARK_QUAT_BRAND),
            text("12 COMBO 🔥", font_size=16, font_weight="bold", fill=LIGHT_BRAND),
            text("남은 시간: 0:38", font_size=14, font_weight="bold", fill=DARK_HEADING)
        ]),
        # Falling Word Objects Stage
        frame("SlasherStage", width="fill_container", height=460, fill=DARK_BG, stroke={"thickness": 1, "fill": DARK_BORDER_LIGHT},
              layout="vertical", justify_content="space_around", align_items="center", padding=16, children=[
                  # Falling distraction block 1 (Slashed)
                  frame("Block1", width=220, height=44, fill="#3A1E1E", stroke={"thickness": 2, "fill": DARK_DANGER}, corner_radius=9999,
                        layout="horizontal", justify_content="center", align_items="center", gap=6, children=[
                            icon("SlashIco", "sword", size=16, fill=DARK_DANGER),
                            text("유튜브 쇼츠 ⚔️ (격파!)", font_size=14, font_weight="bold", fill=DARK_DANGER)
                        ]),
                  # Helpful focus word 2 (Pass)
                  frame("Block2", width=200, height=44, fill="#1A2A24", stroke={"thickness": 2, "fill": DARK_TER_BRAND}, corner_radius=9999,
                        layout="horizontal", justify_content="center", align_items="center", gap=6, children=[
                            icon("PassIco", "check", size=16, fill=DARK_TER_BRAND),
                            text("알고리즘 코딩 🌿", font_size=14, font_weight="bold", fill=DARK_TER_BRAND)
                        ]),
                  # Falling distraction block 3
                  frame("Block3", width=210, height=44, fill="#3A1E1E", stroke={"thickness": 2, "fill": DARK_DANGER}, corner_radius=9999,
                        layout="horizontal", justify_content="center", align_items="center", gap=6, children=[
                            icon("BedIco", "bed", size=16, fill=DARK_DANGER),
                            text("침대 눕기 ⚔️ (탭하세요!)", font_size=14, font_weight="bold", fill=DARK_DANGER)
                        ]),
                  # Laser slash line
                  rect("LaserSlashLine", width="fill_container", height=2, fill=DARK_QUAT_BRAND)
              ]),
        # Bottom controls
        frame("SlasherControls", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", align_items="center", children=[
            text("체력: ❤️❤️❤️ (3 라이프)", font_size=13, font_weight="bold", fill=DARK_DANGER),
            build_button("일시 정지 ⏸", variant="dark", size="sm")
        ])
    ]
    screen_slasher = build_mobile_screen("🎮 [Game 1] 잡념 브레이커 플레이", "잡념 브레이커 ⚔️", 3, slasher_body, x=0, y=3300, show_bottom_nav=False, back_button=True)

    # Game 2: 스트루프 컬러 매처 (Stroop Matcher)
    stroop_body = [
        # HUD
        frame("StroopHud", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
            text("점수: 920 P", font_size=16, font_weight="bold", fill=DARK_TER_BRAND),
            text("체력: ❤️❤️❤️", font_size=14, font_weight="bold", fill=DARK_DANGER),
            text("15 초", font_size=16, font_weight="bold", fill=DARK_WARNING)
        ]),
        # Timer Bar
        frame("StroopTimerContainer", width="fill_container", height=8, fill=DARK_SURFACE_STR, corner_radius=9999, children=[
            rect("StroopTimerFill", width=240, height=8, fill=DARK_TER_BRAND, corner_radius=9999)
        ]),
        # Central Challenge Card
        build_card("StroopCard", [
            text("COLOR MATCH QUESTION", font_size=11, font_weight="bold", fill=DARK_SUBTLE, letter_spacing=1.2),
            text("글자의 의미와 실제 폰트 색상이 일치합니까?", font_size=14, fill=DARK_BODY),
            # Big Colored Word
            frame("WordBox", width="fill_container", height=180, fill=DARK_BG, stroke={"thickness": 2, "fill": DARK_BORDER_LIGHT},
                  layout="vertical", justify_content="center", align_items="center", gap=8, children=[
                      # Word is "파 랑" but colored in Yellow
                      text("파 랑", font_size=54, font_weight="bold", fill=DARK_WARNING),
                      text("(글자 색상: 노란색)", font_size=12, fill=DARK_SUBTLE)
                  ])
        ]),
        # Big O / X Decision Buttons
        frame("StroopButtonsRow", width="fill_container", height="fit_content", layout="horizontal", gap=16, children=[
            build_button("O  일 치", variant="tertiary", size="lg", full_width=True),
            build_button("X  불일치", variant="danger", size="lg", full_width=True)
        ])
    ]
    screen_stroop = build_mobile_screen("🎮 [Game 2] 스트루프 컬러 매처 플레이", "스트루프 컬러 🧠", 3, stroop_body, x=430, y=3300, show_bottom_nav=False, back_button=True)

    # Game 3: 집중 짝맞추기 (Card Match 4x4 Grid)
    def card_tile(symbol, is_flipped=False, is_matched=False):
        bg = DARK_TER_BRAND + "30" if is_matched else (DARK_SURFACE_STR if is_flipped else DARK_BG)
        border_c = DARK_TER_BRAND if is_matched else (DARK_BRAND if is_flipped else DARK_BORDER_LIGHT)
        return frame(
            f"Card_{symbol}",
            width=76,
            height=76,
            fill=bg,
            stroke={"thickness": 2, "fill": border_c},
            corner_radius=8,
            layout="vertical",
            justify_content="center",
            align_items="center",
            children=[text(symbol if (is_flipped or is_matched) else "?", font_size=24, font_weight="bold", fill=DARK_HEADING if is_matched else DARK_SUBTLE)]
        )

    card_match_body = [
        frame("CardHud", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
            text("점수: 320 P", font_size=16, font_weight="bold", fill=DARK_QUAT_BRAND),
            text("시도: 8 회", font_size=14, font_weight="bold", fill=DARK_HEADING),
            text("시간: 0:42", font_size=14, font_weight="bold", fill=DARK_WARNING)
        ]),
        build_card("CardProgressCard", [
            frame("ProgRow", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
                text("매칭 진행도: 5 / 8 쌍 완료", font_size=13, font_weight="bold", fill=DARK_HEADING),
                text("62%", font_size=13, font_weight="bold", fill=DARK_TER_BRAND)
            ]),
            frame("ProgBar", width="fill_container", height=8, fill=DARK_BG, corner_radius=9999, children=[
                rect("ProgBarFill", width=220, height=8, fill=DARK_TER_BRAND, corner_radius=9999)
            ])
        ]),
        # 4x4 Card Grid
        frame("Grid4x4", width="fill_container", height=340, layout="vertical", gap=10, children=[
            frame("Row1", width="fill_container", height=76, layout="horizontal", gap=10, children=[
                card_tile("🔥", is_matched=True), card_tile("🔥", is_matched=True), card_tile("⚡️", is_flipped=True), card_tile("⚡️")
            ]),
            frame("Row2", width="fill_container", height=76, layout="horizontal", gap=10, children=[
                card_tile("💎", is_matched=True), card_tile("💎", is_matched=True), card_tile("☕️"), card_tile("☕️")
            ]),
            frame("Row3", width="fill_container", height=76, layout="horizontal", gap=10, children=[
                card_tile("🧠", is_matched=True), card_tile("🧠", is_matched=True), card_tile("🌿", is_matched=True), card_tile("🌿", is_matched=True)
            ]),
            frame("Row4", width="fill_container", height=76, layout="horizontal", gap=10, children=[
                card_tile("🎯"), card_tile("🎯"), card_tile("📚"), card_tile("📚")
            ])
        ]),
        build_button("다시 시작", variant="dark", size="sm", full_width=True)
    ]
    screen_card_match = build_mobile_screen("🎮 [Game 3] 집중 짝맞추기 플레이", "집중 짝맞추기 🧩", 3, card_match_body, x=860, y=3300, show_bottom_nav=False, back_button=True)

    # Game 4: 호흡 플로우 (Breathe Sync Meditation)
    breathe_body = [
        frame("BreatheHud", width="fill_container", height="fit_content", layout="horizontal", justify_content="space_between", children=[
            text("호흡 점수: 95 P", font_size=16, font_weight="bold", fill=DARK_TER_BRAND),
            text("사이클: 6 / 10 회", font_size=14, font_weight="bold", fill=DARK_HEADING)
        ]),
        # Big Breathing Circle Stage
        build_card("BreatheStageCard", [
            text("BREATHING PACER", font_size=11, font_weight="bold", fill=DARK_SUBTLE, letter_spacing=1.2),
            frame("BreatheCircle", width=240, height=240, fill=DARK_TER_BRAND + "20", stroke={"thickness": 6, "fill": DARK_TER_BRAND}, corner_radius=9999,
                  layout="vertical", justify_content="center", align_items="center", gap=8, children=[
                      text("숨을 들이쉬세요", font_size=20, font_weight="bold", fill=DARK_HEADING),
                      text("(Inhale)", font_size=14, fill=DARK_TER_BRAND),
                      text("4", font_size=36, font_weight="bold", font_family=FONT_FAMILY_NUM, fill=DARK_HEADING)
                  ]),
            text("원형의 확장에 맞춰 폐 가득 깊게 숨을 들이마십니다.", font_size=13, fill=DARK_BODY, text_align="center")
        ]),
        frame("BreatheControls", width="fill_container", height="fit_content", layout="horizontal", gap=12, justify_content="center", children=[
            build_button("소리 켜기 🔊", variant="dark", size="base"),
            build_button("일시 정지 ⏸", variant="secondary", size="base")
        ])
    ]
    screen_breathe = build_mobile_screen("🎮 [Game 4] 호흡 플로우 플레이", "평온 호흡 플로우 🧘", 3, breathe_body, x=1290, y=3300, show_bottom_nav=False, back_button=True)


    # Final Assembly (18 Artboards & Screens)
    doc = {
        "version": "2.10",
        "styles": [
            {"id": "style_dark_bg", "type": "color", "name": "Dark / Background", "value": DARK_BG},
            {"id": "style_surface_med", "type": "color", "name": "Dark / Surface Medium", "value": DARK_SURFACE_MED},
            {"id": "style_brand", "type": "color", "name": "Brand / Purple", "value": DARK_BRAND},
            {"id": "style_tertiary", "type": "color", "name": "Brand / Mint", "value": DARK_TER_BRAND},
            {"id": "style_light_brand", "type": "color", "name": "Light / Warm Orange", "value": LIGHT_BRAND}
        ],
        "variables": {
            "font.pixel": {
                "type": "string",
                "value": "NeoDunggeunmo Pro"
            },
            "font.body": {
                "type": "string",
                "value": "NeoDunggeunmo Pro"
            },
            "font.number": {
                "type": "string",
                "value": "NeoDunggeunmo Pro"
            }
        },
        "children": [
            # Row 1: Foundations
            artboard_colors,
            artboard_typography,
            artboard_components,

            # Row 2: Main Screens (Timer Idle, Active, Breaking, Social, Garden, MyPage, Settings)
            screen_timer_idle,
            screen_timer_active,
            screen_timer_breaking,
            screen_social,
            screen_garden,
            screen_mypage,
            screen_settings,

            # Row 3: Detail Screens & Modals (Customization, Boss Battle, Therapy, Roulette)
            screen_stone_shop,
            screen_group_detail,
            screen_session_setup,
            screen_therapy,
            roulette_modal,
            mate_dialog,

            # Row 4: Mini-Games Gameplay
            screen_slasher,
            screen_stroop,
            screen_card_match,
            screen_breathe
        ]
    }
    return doc

if __name__ == "__main__":
    output_path = os.path.join(os.path.dirname(__file__), "..", "design", "moldo_design_system.pen")
    output_path = os.path.abspath(output_path)
    os.makedirs(os.path.dirname(output_path), exist_ok=True)
    document = generate_full_document()
    with open(output_path, "w", encoding="utf-8") as f:
        json.dump(document, f, indent=2, ensure_ascii=False)
    
    # Also write to root moldo_design_system.pen
    root_path = os.path.join(os.path.dirname(__file__), "..", "moldo_design_system.pen")
    root_path = os.path.abspath(root_path)
    with open(root_path, "w", encoding="utf-8") as f:
        json.dump(document, f, indent=2, ensure_ascii=False)

    print(f"Successfully generated Moldo Design System .pen file at: {output_path}")
    print(f"Total top-level artboards & screens: {len(document['children'])}")
