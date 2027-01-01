# Web app documents

These documents describe the Rails app as it is now. A person or an agent new to the project can learn what the app does from them. Decisions both sides of the repository rely on are in `../../docs/architecture.md`.

## Behavior

One file for each area. Each states the current rules once, as present-tense facts with the reason where it is not obvious.

| Document | Area |
|---|---|
| [Games and joining](behavior/games-and-joining.md) | Creating, naming and joining a game; the home page |
| [Phase lifecycle](behavior/phase-lifecycle.md) | Phases, the reveal, reopening, absent powers, ending a game |
| [Orders](behavior/orders.md) | Entering orders; the host stepping into a seat |
| [Results and history](behavior/results-and-history.md) | What a reveal shows; the game history |
| [Access](behavior/access.md) | Accounts, the host, guest seats, seat claims, cookies |
| [Admins and invitations](behavior/admin.md) | Admins, invitations, who may create a game, the admin area |
| [Secrecy](behavior/secrecy.md) | Order secrecy, the stranger response, rate limits, what the sweeps prove |
| [Live updates](behavior/live-updates.md) | Live status and catching up |
| [The board](behavior/board.md) | The position editor, board drift and the board map |
| [About this instance and self-hosting](behavior/about-and-self-hosting.md) | The About page, the operator's privacy policy and terms, brand icons, operator notes |
| [The native shells](behavior/native-shells.md) | The navigation rules served to the native app, the association file and the passkey offer; keeping them in step with the routes |

## API reference

The rules engine, the models and the access concerns carry YARD tags (`@param`, `@return`, `@raise`), listed in `.yardopts`; controllers and views are not documented this way. Build the HTML locally with `bin/yard`, which writes `doc/` (git ignores `doc/` and `.yardoc/`, so generated output is never committed), and open `doc/index.html`. `bin/yard stats --list-undoc` lists any public object of those files without documentation, and `spec/docs/yard_coverage_spec.rb` keeps both that list and the warnings empty. The tags never name a gem class (`gem-boundary.md`).

## Other documents

- [The rules engine boundary](gem-boundary.md): how the app uses the adjudicator gem.
- [Design system](design-system.md): tokens, components and the style guide.
