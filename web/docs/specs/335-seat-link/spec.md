# Feature 335: Link back to the seat page from Your orders

**Type:** bounded
**Status:** Approved
**Version:** 1.0.0
**Created:** 2026-12-24
**Branch:** `web/335-seat-link`
**Layout:** the maintainer chose the link beside "Submit orders" on 2026-12-24.

## Problem

The order screen ("Your orders") offers no way back to the seat page while the seat has orders to give and has not submitted. The seat page holds the last results, who has submitted and "Check the board", which a player wants while ordering. The other two states already link back: submitted (in the submit bar) and nothing to order (in the action area).

## Acceptance Criteria

- [ ] **AC-1.1** Given a seat with orders to give and not submitted When it opens its order screen Then the action area holds the "Submit orders" button and, after it, one link "Back to your seat" in the secondary button style, to the game's seat page
- [ ] **AC-1.2** Given a seat whose last save was refused When the order screen is drawn again with the refusal Then the action area holds the same link
- [ ] **AC-1.3** Given a seat that has submitted When it opens its order screen Then there is one link "Back to your seat" and no "Submit orders" button, laid out as now
- [ ] **AC-1.4** Given a seat with nothing to order When it opens its order screen Then there is one link "Back to your seat", as now
- [ ] **AC-2.1** Given a stepped-in host on a power with orders to give and not submitted When the order screen is drawn Then the action area holds "Submit orders" and, after it, one link "Your own seat" to the host's seat page, or to the host page when the host holds no seat, and no link "Back to your seat"
- [ ] **AC-3.1** Given a 360 pixel or a 320 pixel wide screen, 640 high, and a seat not submitted (five units in a movement phase; an adjustment phase with the fewer-than-due sentence) When the order screen is drawn Then "Submit orders" and the link share one row, "Submit orders" on the left and the wider, its count on a second line, both at least 44 by 44 and entirely on screen, the action area stuck to the bottom, and nothing scrolls sideways
- [ ] **AC-3.2** Given the same screen at 360 by 640 When a unit row under the action area takes focus Then the whole row is scrolled clear of it
- [ ] **AC-4.1** Given a request from a native shell (Hotwire Native user agent) and a seat with orders to give, before and after submitting When the order screen is drawn Then it holds the same link, words and address as a browser's page, and no header

## Contracts

- **Where it goes before submitting.** In the submit bar, beside "Submit orders", on the bar's right. Submit keeps the only primary fill and about three fifths of the row. The submitted and nothing-to-order states are not changed, so the link is in the action area in all three.
- **Why beside.** Measured in headless Chrome at 360 by 640: the action area is 134 pixels today, 148 with the link beside Submit and 186 with it stacked underneath, which hides one more unit row. It follows the frame's rule that two buttons share a row (`docs/design-system.md`, "The frame"), with an unequal split so Submit stays the main action.
- **A stylesheet change is needed.** Today "Submit orders" is only as wide as its words, on one line. The submit bar gets a rule for the shared row (and, for AC-3.2, one for the page's bottom scroll padding under a submit bar), inside the 34 KB cap (32,602 bytes used now).
- **Native shells show it.** A shell's pages equal a browser's apart from the header and the passkey sentence (`docs/behavior/native-shells.md`, "Passkeys in a shell"), and the submitted and nothing-to-order states already show this link there. It is not a second Back control: it sits at the bottom and names its destination. A player reaches their order screen from "Enter orders" on the seat page, so the seat page is the screen below, and the iOS shell pops to it instead of pushing a second copy (Hotwire Native's own stack rule; `mobile/docs/navigation.md`, "Pushing, and going back"). Picks and Submit replace the order screen and leave the seat page below. The seat page opts out of Turbo's cache, so the pop should load it fresh. This is read from the library's source, not run on a simulator, and `web/` cannot test it. The app adds no shell branch and `mobile/` needs no change.
- **Where the pop does not apply, as now:** a stepped-in host comes from the host page, so "Your own seat" pushes the seat page; so does the order screen reached from the "already revealed" page. A refused pick in a shell draws the order list inside the picker's sheet, where the link dismisses the sheet.
- **No new route, controller or script.** The link uses the targets the submitted state already uses, and carries the game's public id and no order, token or seat.
- **Existing checks to update:** `spec/system/phase_screens_spec.rb` lists the action area's controls on the not-submitted screens.
- **Retires into:** `docs/behavior/orders.md`, "Order pickers" (the submit bar), and `docs/design-system.md` (the submit bar's row, and "The frame" for the scroll padding).

## Out of Scope

- The order picker pages (their Back link goes one step back, to the list)
- The 409 "already revealed" page and the unit rows (`_unit_row.html.erb`, #334)
- Any change to `mobile/`
- Re-filming the guide's clips of this screen (a `guide` Issue if wanted)
