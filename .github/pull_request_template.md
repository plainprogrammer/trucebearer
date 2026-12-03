## Side

<!-- Check exactly one. A pull request touches one side only. -->

- [ ] `adjudicator/`
- [ ] `web/`
- [ ] `guide/`
- [ ] `mobile/`
- [ ] `site/`
- [ ] Root files only (`AGENTS.md`, `docs/`, `.github/`, license files)

## What and why

<!-- Link the Issue this closes. -->

## Screenshots

<!-- Web pull requests that change a screen or an interaction: phone-width screenshots and, for an interaction, a short GIF, published with `bin/pr-media <PR number>` (see `web/README.md`, "Pull request media"). Mobile pull requests that change a screen: simulator screenshots, published to a folder for the pull request on the `pr-media` branch (see `docs/repository-layout.md`, "The native shells"). Site pull requests that change a page: screenshots in light and dark, published the same way (see `docs/repository-layout.md`, "The site"). Otherwise write "No visible change". -->

## Checklist

- [ ] Tests were written first and pass
- [ ] No rulebook or DATC text has been copied anywhere; section numbers are cited instead
- [ ] No name contains or echoes "Diplomacy" or "Dip"
- [ ] Adjudicator: if `docs/interface.md` changed, `CHANGELOG.md` has a "Changed" entry and an "Interface change" Issue is open
- [ ] Web: the gem is still pinned to a release tag, not a local path
- [ ] Mobile: no file in `web/` changed, and no signing identity or team ID is committed
- [ ] Site: no file outside `site/` changed, and the pages load nothing from another host
