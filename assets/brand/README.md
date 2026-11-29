# The Trucebearer brand files

The master drawings of the Trucebearer mark, wordmark and logo lockups, the Rails icon set and the social preview images made from them, and the colors they use.

The mark is a split field in two tones, a dagger pointing down-left with its two halves in swapped colors and a white border, and a white swallowtail flag flying from the grip. The flag's notch points back at the bearer.

The artwork is original work made for this project. Apart from the letterforms of the wordmark (see License), it is not traced from, or adapted from, any other mark, icon set or project. The wordmark is outlined to vector shapes, so no font is needed to use it.

## License

The artwork in this folder is licensed under CC BY-SA 4.0. See `assets/LICENSE` and the map in the root `NOTICE`.

The name and the logo are also trademarks of James Thompson. The license covers copyright; `TRADEMARKS.md` says how anyone may use the name and logo to identify something. In short: use them freely, say so if your version is modified, and don't claim to be the official project or to be endorsed by it. Don't use them for software that is not derived from Trucebearer.

The wordmark is set in Fraunces SemiBold, © The Fraunces Project Authors, under the SIL Open Font License 1.1, and outlined to shapes. No font file is in this repository.

## Which file is for what

The SVG files in `masters/` are the sources. Edit those, not the PNGs. The files in `rails/` and `social/` were generated from the masters; to change one, change its master and render it again. The one exception is that no single master is recorded for `icon-192.png` and `apple-touch-icon.png` (see `rails/`): redraw those from the mark.

### `masters/`

Most masters have a 512-unit square `viewBox`. The wordmarks and lockups are drawn on their own proportions, and the social, store and splash masters carry their pixel size in the name. Colors are written into the files.

| File | What it is | Use it for |
|---|---|---|
| `mark-tile.svg` | The full mark on a rounded tile | The default logo, 128 pixels and up |
| `mark-square.svg` | The full mark on a square tile with no rounding | Places that round the corners themselves, such as an app-store icon |
| `mark-small.svg` | The mark redrawn with a thicker border, a straighter blade and no flag notch | Under 48 pixels, where `mark-tile.svg` loses detail (below 32, prefer `favicon.svg`) |
| `mark-no-tile.svg` | The dagger and flag alone, in the tile's Ice and Iron with an Iron outline, with no tile behind them | Light grounds, where a tile would be heavy |
| `mark-maskable.svg` | The mark scaled to sit inside the central 80% of a full-bleed square | PWA maskable icons, which the system crops to a circle or other shape |
| `favicon.svg` | A separate drawing for browser tabs: the split field with a white swallowtail flag and no dagger | 16 to 48 pixels in tabs |
| `wordmark.svg`, `wordmark-on-dark.svg` | "Trucebearer" in Fraunces SemiBold outlines; "Truce" in Iron and "bearer" in Steel, or white and Ice for the dark version (transparent background) | Places that already show the mark nearby |
| `lockup-horizontal.svg`, `lockup-horizontal-on-dark.svg` | The tiled mark beside the wordmark | Headers and README banners |
| `lockup-stacked.svg`, `lockup-stacked-on-dark.svg` | The mark above the wordmark | Narrow or centered places |
| `social-og-1200x630.svg` | Link-preview image artwork, 1200 by 630 | Source for `social/og-image-1200x630.png` |
| `social-github-1280x640.svg` | Repository social-preview artwork, 1280 by 640 | Source for `social/github-social-1280x640.png` |
| `android-adaptive-background.svg`, `android-adaptive-foreground.svg`, `android-adaptive-monochrome.svg` | The three layers of an Android adaptive icon; the foreground and monochrome layers keep the dagger and flag inside the 66-unit circle of 108 | A future Android shell |
| `ios-dark.svg`, `ios-tinted.svg` | The mark for iOS's dark and tinted appearances | A future iOS shell |
| `play-feature-graphic-1024x500.svg` | The 1024 by 500 store feature graphic | A future Android store listing |
| `windows-splash-620x300.svg`, `windows-wide-310x150.svg` | Microsoft Store splash and wide-tile artwork | A future packaged-PWA listing |

When you place a lockup, leave a clear space of at least a quarter of the mark's height on every side; the files don't include it. Don't show the horizontal lockup smaller than 24 pixels tall, or the mark alone smaller than 16 pixels (use the favicon drawing below 32).

The android, ios, play and windows masters have no rendered exports here. The shells that would use them don't exist yet.

### `rails/`

The icon set for a Rails 8 app's `public/` folder.

| File | What it is | Size |
|---|---|---|
| `public/icon.svg` | The favicon drawing (same as `masters/favicon.svg`) | Vector |
| `public/icon.png` | The app icon, from `mark-tile.svg` | 512 by 512 |
| `public/icon-192.png` | The app icon for the manifest, drawn from the mark (no single master recorded) | 192 by 192 |
| `public/icon-maskable-192.png` | The maskable app icon, from `mark-maskable.svg` | 192 by 192 |
| `public/icon-maskable-512.png` | The maskable app icon | 512 by 512 |
| `public/apple-touch-icon.png` | The icon iOS uses on a home screen, drawn from the mark (no single master recorded) | 180 by 180 |
| `public/favicon.ico` | The favicon in an `.ico` file | 16, 32 and 48 |
| `manifest-icons.json` | The matching `icons` list for the web app manifest, plus the theme and background color | |

### `social/`

| File | What it is | Size |
|---|---|---|
| `og-image-1200x630.png` | Link-preview image (`og:image`) | 1200 by 630 |
| `github-social-1280x640.png` | The repository's social preview, set in the GitHub repository settings | 1280 by 640 |

### `tokens/`

| File | What it is |
|---|---|
| `colors.css` | The brand colors as CSS variables (`--tb-ice`, `--tb-iron` and so on) |

## Colors

| Token | Hex | Use |
|---|---|---|
| Ice | `#A7C4D4` | The light field. Text only on dark grounds |
| Iron | `#22262B` | The dark field; "Truce" and body text on light grounds |
| Steel | `#4F7A93` | "bearer" on white, because Ice is too pale to read as text there |
| White | `#FFFFFF` | The flag and the dagger's border |
| Banner | `#16191D` | The ground of the social, store and splash artwork |
| Tile backing | `#3A4048` | A rounded rectangle behind the tile in that artwork, so the tile's Iron half stays visible |
| Ice (dark) | `#4C6573` | The iOS dark-appearance field |
| Iron (dark) | `#131518` | The iOS dark-appearance field |
| Black, mid-grey | `#000000`, `#5A5A5A` | The two tones of the iOS tinted silhouette, which the system recolors |

## Things to know

- **The drawing changes with size.** `mark-tile.svg` has a thin white border and is for 128 pixels and up. `mark-small.svg` has a thicker border and no flag notch, for under 48. There is no separate master for 48 to 127 pixels; use `mark-tile.svg`. Browser tabs use the favicon drawing, which has no dagger.
- **Cropped icon slots.** Use `mark-maskable.svg` and the Android adaptive layers where the system crops the icon. Never use the full-bleed mark there.
- **Monochrome.** The Android monochrome layer and the iOS tinted icon are silhouettes for system theming. They are not a one-color logo, which doesn't exist yet. Don't use them for print.
