# The license map of the About page (spec 051 D7): the part, its license as the page words it, and the files that carry the text.
module AboutHelper
  LICENSES = [
    [ "This web app", "AGPL-3.0-or-later, with the additional term of section 7(c) (a modified version must say so) and the trademark term of section 7(e)",
      %w[web/LICENSE web/NOTICE] ],
    [ "The rules engine (trucebearer-adjudicator)", "AGPL-3.0-or-later", %w[adjudicator/LICENSE] ],
    [ "Artwork, logo and unit icons", "CC BY-SA 4.0, © 2026 James Thompson", %w[assets/LICENSE] ],
    [ "The IBM Plex Mono font", "SIL Open Font License 1.1, © 2017 IBM Corp.", %w[web/app/assets/fonts/OFL.txt] ],
    [ "The interface glyphs (Tabler Icons)", "MIT License, © 2020-2026 Paweł Kuna", %w[web/app/assets/images/glyphs/LICENSE] ],
    [ "The wordmark's letter shapes (Fraunces, outlined)", "SIL Open Font License 1.1, © The Fraunces Project Authors", %w[NOTICE] ]
  ].freeze
end
