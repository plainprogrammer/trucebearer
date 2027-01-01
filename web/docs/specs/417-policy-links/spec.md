# Feature 417: Links to the operator's privacy policy and terms

**Type:** architectural
**Status:** Approved
**Version:** 1.0.1
**Created:** 2027-01-01
**Last Updated:** 2027-01-01
**Branch:** `web/417-policy-links`

---

## Problem Statement

An operator who opens an instance to the public needs to show their own privacy policy and terms of service. Each instance has its own operator, so the app cannot hold the text, and a home instance for friends may need neither. Today an operator has no way to link either document without changing the program.

## Goals

- An operator names the address of each document with an optional setting, and the app links it where people look for it and where they give something to the server.
- An instance that sets neither setting looks exactly as it does today.
- The app holds no policy text, adds no dependency and changes no stylesheet file.

## Non-Goals

- No policy text or template in the app.
- No cookie banner.
- No consent checkbox, and no record that anyone accepted anything.
- No link in any email.
- No change to the account page's view (it gets the footer from the layout, as every page does).
- No startup failure, warning or log line for an address that is not valid. A policy link is optional, so a typing mistake must not take a running instance down; the README says what a missing link means.
- No change to the native shells or their rules.

## Users and Context

**Primary users:** the operator, who sets the addresses on the deploy machine.
**Secondary users:** a person signing in, a guest joining a game, and anyone reading a page of the instance, in a browser or a native shell.
**Usage context:** the operator sets the addresses once. People meet the links on a phone.
**User mental model:** "Privacy policy" and "Terms of service" are this server's own documents, found at the foot of a page and near the place where one signs up.

## User Stories

### Story 1: The operator links their documents

**As an** operator
**I want** to name the addresses of my privacy policy and terms
**So that** people who use my instance can read them

**Acceptance criteria:**

- [ ] **AC-1.1** Given `TRUCEBEARER_PRIVACY_URL` and `TRUCEBEARER_TERMS_URL` both hold valid addresses When any page the layout draws is requested Then the footer holds "About this instance" and under it one line with "Privacy policy" and "Terms of service", in that order, separated by " · ", each linking to its address
- [ ] **AC-1.2** Given exactly one of the two holds a valid address When any page the layout draws is requested Then the footer's second line holds only that link and no separator
- [ ] **AC-1.3** Given neither is set, or each is empty or only whitespace When any page the layout draws is requested Then the footer's markup is exactly `<footer class="app-footer">` holding one `<div class="app-column">` with the "About this instance" link, as it is today, and no page holds a new sentence, link or list
- [ ] **AC-1.4** Given a setting holds a value that is not a valid address (`http`, no scheme, a relative path, no host, user information, another scheme such as `javascript:`, a character outside ASCII, or text that does not parse as a URL) When the home, sign-in, "Pick a power" and About pages are requested Then each is what it would be with the setting unset, and the value appears nowhere
- [ ] **AC-1.5** Given a valid address with spaces or a newline around it When a page is requested Then the link holds the address without them
- [ ] **AC-1.6** Given a valid address is set When the About page is requested Then the "Operator" section links each set document as a list row, after the contact or the sentence that none was given
- [ ] **AC-1.7** Given a valid address is set When any link to it is drawn Then the link carries `rel="noreferrer"` and no `target`
- [ ] **AC-1.8** Given the operator exports either variable on the deploy machine When `config/deploy.yml` is rendered Then it appears under `env.clear` with whitespace squished and never under `env.secret`, and it renders as an empty string when unset

### Story 2: A person sees the documents where they give something to the server

**As a** person signing in or joining a game
**I want** to see the server's documents next to the control I am about to use
**So that** I can read them first

The maintainer chose this wording over the two links alone and over a sentence that only invites reading. The agreement sentence shows only when the operator has set terms, so setting them is what makes the app say it. The app records nothing about it.

**Acceptance criteria:**

- [ ] **AC-2.1** Given both addresses are set When the sign-in page is requested Then after its introduction and before the passkey button and the email form (in a native shell that is not offered passkeys, after the sentence that says so) it reads "By signing in you agree to the terms of service. Read this server's privacy policy.", with "terms of service" and "privacy policy" linking to their addresses
- [ ] **AC-2.2** Given only the terms address is set When the sign-in page is requested Then the line reads "By signing in you agree to the terms of service."
- [ ] **AC-2.3** Given only the privacy address is set When the sign-in page is requested Then the line reads "Read this server's privacy policy." and nothing says that anyone agrees to anything
- [ ] **AC-2.4** Given an address is set and a power is free When the "Pick a power" page is requested Then the same line, with "joining" in place of "signing in", stands above the power tiles
- [ ] **AC-2.5** Given every seat is taken When the "Pick a power" page is requested Then it holds no such line, because there is nothing to join; the footer still links
- [ ] **AC-2.6** Given an address is set When the sign-in page is drawn again after a refused email address, or the "Pick a power" page after a seat that was already taken while another power is free Then the line is still there
- [ ] **AC-2.7** Given an address is set When the page an emailed sign-in link opens ("Sign in as ...") is requested Then the sign-in page's line stands above its "Sign in" button, because that button can make the account in a browser that never showed the sign-in page
- [ ] **AC-2.8** Given both addresses are set When the code-entry page at `/join` or the "Check your email" page is requested Then it holds the links only in its footer, because the first takes nothing from the person and the code on the second works only in a browser that has shown the sign-in page
- [ ] **AC-2.9** Given both addresses are set and a screen 320 or 360 pixels wide When the sign-in page, the "Sign in as ..." page, the "Pick a power" page or the About page is shown Then nothing scrolls sideways, each footer link and each new About row is at least 44 by 44 CSS pixels, and the footer's two rows are at least 8 pixels apart

### Every way in, and whether it shows the sentence

The app starts a session in three places and hands out a seat cookie in three places. The sentence is true on each page that shows it: every control under it on the sign-in page begins or completes signing in, and every tile under it on "Pick a power" takes a seat.

| Way in | Shows the sentence? |
|--------|---------------------|
| Sign in with a passkey | Yes, on the sign-in page, above the button |
| Ask for an email, then type its code | On the sign-in page. Not again on "Check your email", which only a browser that has shown the sign-in page can use |
| Ask for an email, then open its link | On the sign-in page, and again on "Sign in as ..." |
| A link the operator issues with the `sign_in:link` task | On "Sign in as ..." |
| An invitation to host | Not on the invitation page. Signing in from it goes through the sign-in page, which shows it. Someone already signed in who accepts does not see it |
| A session that began before the terms were set | No. Nobody is asked again |
| Pick a power (a join QR code, the join link or the code-entry page lead here) | Yes, above the tiles, while a power is free. The code-entry page itself takes no seat and shows none |
| A seat link, including a reissued seat's QR code | No. No page comes between the link and the seat. (The host's own browser is sent to step in instead, which needs a signed-in account.) |
| Creating a game, which seats the host | Not on that page. The host signed in first |
| A claimed seat opened on another phone, or entering orders for a seat as host | Not on that page. Both need a signed-in account |
| A seat taken before the terms were set | No. Nobody is asked again |
| Claiming a seat, or an old playtest game, with an account | Not on the claim control. Signed out, it goes through the sign-in page, which shows it |

## Functional Requirements

### FR-1: The two settings

**Must:**
- Read `TRUCEBEARER_PRIVACY_URL` and `TRUCEBEARER_TERMS_URL` from the environment each time a page is drawn, as the About page's settings are read.
- Squish each value to one line, and treat blank as unset.
- Count a value as valid only when it is all ASCII and an `https` URL, in any letter case, with a host and no user information.
- Draw the footer's "About this instance" link whatever any setting holds. Drawing the footer reads these two settings alone, so no other setting can stop a page from drawing.

**Must not:**
- Treat either value as secret.
- Put any real address in a file of the repository.

### FR-2: Where the links show

**Must:**
- Show them in the footer of every page the layout draws, in the About page's "Operator" section, on the sign-in page, on the page an emailed sign-in link opens and on the "Pick a power" page.
- Open each as an ordinary link in the same tab, with `rel="noreferrer"`.
- Name only the documents that are set.
- Change the footer's standing rule to this: the "About this instance" link is unconditional and first, and only the row under it depends on settings.

**Must not:**
- Show anything about a setting that is unset or not valid.
- Say what either document says.

### FR-3: What the operator is told

**Must:**
- `web/README.md` lists both variables with the others, says that each must be an `https` address and that the app holds no text, and says plainly that setting `TRUCEBEARER_TERMS_URL` puts the sentence that a person agrees to the terms on the sign-in page, the page an emailed sign-in link opens and the "Pick a power" page.
- `web/README.md` says to use a host name other than the app's own, so that a native shell opens the document in its in-app browser.
- `web/README.md` says to write each address in ASCII (an international name in its encoded form), that a link which does not show was refused or did not reach the container, and that a private copy of `config/deploy.yml` needs the two lines added. The changelog entry says the last too.

**Must not:**
- Give advice on what the documents should say or whether an operator needs them.

## Design and Contracts

### Data Model

- No table or column changes. Beside the About page's description of the instance there is a second, small reading of these two variables alone, giving each as a valid address or nothing. The footer and every page that links use it.

### Markup

- The footer gains a second `.app-column` block only when a link is set, spaced from the first with an existing class. The About page uses the `.list` of `a.list__row` rows its source section already uses. The sentence is an ordinary muted paragraph. No file in `app/assets/stylesheets/` changes.
- Every example starts with both variables unset, as with the sign-in settings, and sets the ones it needs, so a machine that exports them runs the same suite.

### Interface Contracts

| Variable | Secret | Valid value | Otherwise |
|---|---|---|---|
| `TRUCEBEARER_PRIVACY_URL` | No | ASCII `https` URL with a host and no user information | As unset |
| `TRUCEBEARER_TERMS_URL` | No | the same | As unset |

- Link text is exactly "Privacy policy" and "Terms of service" in the footer and on the About page. In the sentences on the sign-in page, the "Sign in as ..." page and the "Pick a power" page it is "privacy policy" and "terms of service".

## Non-Functional Requirements

### Performance

- No database query and no request to the linked addresses is added to any page.

### Security

- The links carry no referrer, so the site that holds a document does not learn which instance or page sent a visitor.
- The values are escaped as text and attributes. Only an `https` URL ever becomes a link.
- The added markup is the same for every viewer of an instance, so it changes nothing about what one viewer can learn of another (`docs/behavior/secrecy.md`).

### Reliability

- A value that is not valid never stops the app from starting or a page from drawing.

## Error Scenarios

| Scenario | Expected Behavior |
|----------|-------------------|
| A setting holds an `http` address or a typing mistake | No link and no sentence for it anywhere; the app runs |
| The linked page is down or gone | The browser or the shell's in-app browser shows its own error; the app is not involved |
| The address is on the app's own host | The link is still drawn. A browser loads it. A native shell treats it as one of its own pages, which the README tells the operator to avoid |
| A seat is taken by a seat link or a reissued seat's QR code | No sentence is shown ("Every way in", above); the footer of the seat page links |

## Open Questions

None.

## Accepted limits

- A native shell opens a link to another host in its in-app browser by the library's default (`mobile/docs/navigation.md`). No check of this feature runs in a shell.
- `docs/architecture.md`, "Hosting", lists the app's settings. It is a root file, so the two new ones are added there by a separate `repo` change.
- The sentence is not on every way in ("Every way in, and whether it shows the sentence"). An operator who needs everyone to be asked cannot get that from these two settings.

## Documents this changes

- `web/docs/behavior/about-and-self-hosting.md` states the rules and the footer's new one. `access.md` ("Accounts and signing in") and `games-and-joining.md` ("Joining a game") point at it. `web/docs/design-system.md`'s Footer row says what the footer holds.

## Out of Scope (Future Considerations)

- Recording acceptance, or asking for it again when a document changes.
- A link in sign-in or invitation email.
- The address the app stores ask for, which the store listing gives (#211).

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.0 | 2027-01-01 | Initial approved spec |
| 1.0.1 | 2027-01-01 | How the examples set the values: through the environment, not a stub |
