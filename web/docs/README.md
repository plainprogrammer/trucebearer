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
| [Secrecy](behavior/secrecy.md) | Order secrecy, the stranger response, rate limits, what the sweeps prove |
| [Live updates](behavior/live-updates.md) | Live status and catching up |
| [The board](behavior/board.md) | The position editor and board drift |
| [About this instance and self-hosting](behavior/about-and-self-hosting.md) | The About page, brand icons, operator notes |

## Other documents

- [The rules engine boundary](gem-boundary.md): how the app uses the adjudicator gem.
- [Design system](design-system.md): tokens, components and the style guide.
