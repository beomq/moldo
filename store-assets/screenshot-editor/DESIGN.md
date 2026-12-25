# Moldo Store Screenshot Design System

## 0. Source assessment

- Renderer/editor: upstream `ParthJadhav/app-store-screenshots` template, preserved rather than replaced.
- Product reference: Moldo's shipped Flutter UI and its Sega design-system tokens.
- Source captures: five approved real Korean iPhone captures supplied from the parent checkout; five direct 13-inch iPad captures from Moldo on an isolated iPad Pro 13-inch (M5), iOS 26.4 simulator (2064x2752) using the debug `ENV=mock` build; and five direct Android runtime captures from Moldo on a Pixel 5 API 35 emulator (Android 15 standard Google Play ARM64 image, 1080x2340 at 440 dpi) using the same disclosed mock environment and local sample data. The tablet captures show the production responsive widgets and full iPad status bar, not stretched phone images.
- English capture status: `public/screenshots/**/en` intentionally mirrors the authentic Korean captures. The production widgets hardcode Korean even under English locale, so the English deck localizes marketing copy while its framed in-app UI remains Korean.

## 1. Direction

Moldo's store deck is a sequence of pixel posters: warm cream pages establish calm, coral carries action, and ink-dark pages create rhythm. The phone remains the proof; marketing copy stays short and outcome-led.

## 2. Tokens

### Color

| Token | Value | Role |
| --- | --- | --- |
| `cream` | `#F4F1EA` | Primary poster surface |
| `cream-raised` | `#FAF8F5` | Light contrast surface |
| `coral` | `#C85F3D` | Brand accent and labels |
| `coral-soft` | `#F9DDD4` | Supporting tint |
| `ink` | `#1F2022` | Primary text and inverted surface |
| `body` | `#4A4A4A` | Secondary text |
| `paper` | `#FFFFFF` | Text on dark surfaces |

### Typography

- Display and deck copy: `NeoDunggeunmoPro`, regular. Its pixel construction is Moldo's recognizable voice.
- Editor body and controls: `SUIT`, regular/bold. It keeps dense controls readable in Korean and English.
- Display scale is inherited from the upstream responsive canvas formula; headlines use at most three intentional lines with tight leading.

### Space and geometry

- Base grid: 8px, with 4px half-step only for compact editor controls.
- Store canvases and safe areas remain those defined by the upstream template.
- Moldo product geometry is square-edged; the upstream device frames remain unchanged because they are export-critical primitives.

### Depth and motion

- Deck depth comes from the real device frame, warm coral atmosphere, and restrained background gradient already supplied by the template.
- Editor motion is functional only: drag, resize, reorder, zoom, and save/export feedback.

## 3. Narrative system

Each five-slide platform deck uses the same verified sequence:

1. Start focus immediately.
2. Set a random break range.
3. Focus socially in Moldo Square.
4. Turn completed focus into garden growth.
5. Review personal focus records.

Korean and English marketing copy are both seeded. Screenshot paths contain `{locale}` so real localized captures can replace placeholders without changing deck data.

## 4. Composition rules

- One product outcome per slide; no invented metrics, awards, health claims, or AI claims.
- Phone fills the lower 68-82% of every slide and uses the template's native iPhone/Android frame.
- Layouts alternate `hero`, `device-bottom`, and `device-top`; contrast slides use the inverted ink surface.
- Every slide must remain understandable alone. Connected canvas stays available for editing, but the seeded deck avoids cross-seam critical UI because both locales need independent store-safe crops.

## 5. Reusable primitives and states

- `Toolbar`: platform, device, locale, connected mode, persistence, and export controls.
- `Sidebar` / `SlideThumb`: selected, idle, draggable, duplicate, and delete states.
- `PreviewStage` / `DeckCanvas`: fit, zoomed, connected, isolated, and selected-element states.
- `Caption`: localized label and display headline using Moldo's pixel face.
- `Phone` / `AndroidPhone`: real capture inside the upstream device frame.
- `Inspector` / `ScreenshotPicker`: field editing, upload, layout, layer, and transform states.

## 6. Responsive behavior

- Desktop widths from 1024px use the primary three-pane editing surface.
- Phone and tablet widths below 1024px use a scrollable stacked editor shell; the canvas keeps a 70dvh stage with a 560px minimum so previews do not collapse below the two control panes.
- Export dimensions are not responsive guesses; they remain exact store sizes from the upstream constants.

## 7. Accessibility constraints

- Keep upstream semantic buttons, labels, keyboard reordering, focus rings, and reduced-motion-safe functional transitions.
- Headline colors use ink on cream and paper on ink, both high contrast.
- Korean line breaks are authored by phrase, never by single-character wrapping.

## 8. Accepted debt

- English PNG exports contain English marketing headlines and labels around authentic Korean in-app UI. This is explicit accepted debt because truthful all-English production captures require out-of-scope app localization.
- No Android tablet or feature-graphic decks are claimed. The requested iPhone, 13-inch iPad, and Android phone decks are populated.
