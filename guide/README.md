# How to Play with Trucebearer

A guide for the people at the table: one page, with a short phone clip for each step, first for every player and then for the host. Open `index.html` in a browser to read it.

## Getting the clips

The clips in `video/` are stored with Git LFS. Run `git lfs install` once on your machine, then `git lfs pull` in your clone. Without LFS, `video/` holds small pointer files and the page shows no clips.

## Filming

The clips are filmed from the real app, so you need the web app's development setup:

1. In `web/`: `bundle install`, and Chrome installed (the app's system specs use it).
2. ImageMagick 7 (`magick`) and ffmpeg on your `PATH`. On macOS: `brew install imagemagick ffmpeg`.
3. From the repository root: `guide/capture/bin/film`.

It runs the scene specs in `capture/scenes/` against the app's test database, writes stills to `raw/`, builds the opening montage, and composes each scene into `video/<scene>.mp4` and a poster `video/<scene>.jpg`. Pass rspec options to film only some scenes, for example `guide/capture/bin/film -e "02 enters"`.

## How a clip is made

- **The camera** (`capture/camera.rb`) lays the page out at 390 by 844 CSS pixels at twice the pixel density. For each step it records a screenshot, the caption, how long to hold the step, and, for a tap, the rectangle of the tapped control.
- **The compositor** (`capture/compose.rb`) puts each still in a plain phone frame with the caption beneath. For a tap it draws a ring that grows and fades over the control. It crossfades between steps and encodes an H.264 MP4 that browsers and phones play.

## License

The guide's text, page and clips are under CC BY-SA 4.0 (`LICENSE`). The scripts in `capture/` are under AGPL-3.0-or-later (`capture/LICENSE`). The Trucebearer mark on the page comes from `assets/brand/` and stays under CC BY-SA 4.0; its use follows `TRADEMARKS.md`.
