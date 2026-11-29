# Feature 051: The "About this instance" page

**Status:** Approved
**Version:** 1.0.3
**Created:** 2026-11-29
**Last Updated:** 2026-11-29
**Issue:** #51
**Branch:** `web/51-about-instance`

---

## Changelog

| Version | Date | Change |
|---------|------|--------|
| 1.0.3 | 2026-11-29 | Patch from the plan review: AC-6.1 asks the footer section for the layout's own footer plus one sample copy (the component has no variant to exercise), and prose and key-value for two samples each. AC-9.2 is checked on the six viewers of the invariance sweep, in `order_secrecy_spec.rb`. No requirement is added or dropped. |
| 1.0.2 | 2026-11-29 | Approved at Gate A (the coordinator, under the maintainer's delegation), as written: environment variables for the operator's text (Open Question 1), `TRUCEBEARER_SOURCE_URL` (2), the disclaimer read from `web/NOTICE` with a test that `NOTICE` ships in the image (3), the Notices block (4), local builds showing "does not claim" with `builder.args` documented (5). The 1,500-byte CSS cap stands; if the CSS does not fit, stop and ask. Root docs are tracked in #130. |
| 1.0.1 | 2026-11-29 | Changed after the first Fable review (verdict: changes required); the second review (approved with minor fixes) added: leftovers of D5 and D10 cleaned up, Kamal passes clear values on the command line (D3), the notice check joins line breaks (D7), `POST /games`'s refusal is its own case (AC-5.1).<br>• **B1:** a modified instance with no `TRUCEBEARER_SOURCE_URL` no longer offers the project's repository as its own source (D5, D4, AC-3.6, AC-4.1, AC-8.4).<br>• **B2:** operator text reaches `deploy.yml` through a JSON-encoded, whitespace-collapsed value, with hostile-value cases (D3, AC-8.1).<br>• **M1:** the term's "any other dependency" clause is in the table and the README (AC-8.3).<br>• **M2:** the "may not be removed" row now rests on `NOTICE` shipping in the image (AC-2.4, AC-8.6).<br>• **M3:** "no cookie" reworded to the game cookies (D10, AC-9.2, AC-9.3).<br>• **M4:** the local Kamal build path is stated as accepted (D1, AC-8.3).<br>• **M5:** the license strings are fixed (D7, AC-4.6).<br>• **M6:** the footer is checked on every swept route (AC-5.1).<br>• **M7:** a notices block (copyright, no warranty) is added and raised at Gate A (D12, Open Questions).<br>• Nits: `ENV KEY=value`, CSS block comment style, amendment-row wording, the `TRADEMARKS.md` ref, how request specs set the environment, measurable overflow checks, the banner's alert role. |
| 1.0.0 | 2026-11-29 | First draft |

## Problem Statement

The web app's license adds a term under AGPL section 7(c) (`web/NOTICE`): an instance that has been modified must say so in its interface, on the page that offers its Corresponding Source under section 13, with a short description of the modifications and the date of the most recent one. AGPL section 13 also requires every network instance to offer its source. The app has neither a page that offers the source nor a place where an operator can say what they changed. Players also cannot tell which version they are using, and a self-hoster has no way to tell the people at their table who runs the instance.

`docs/repository-layout.md` ("Left for the builder") lists this page, linked from every page. It is a condition of the license, so it ships before the app is offered to anyone outside the maintainer's own table.

## Goals

- One page, `/about`, reachable from a link on every page, that holds everything the license asks the instance to show: the source link, the version and commit, whether the build matches a published version, the operator's description of any modifications with its date, how to reach the operator, the license map and the disclaimer (D12).
- The app learns its version and commit at image build time through two build arguments, and claims a published version only when both are present and well-formed (D1, D2).
- The operator says what they changed, when, and how to reach them through environment variables, as every other setting of the app does (D3).
- Each part of the additional term in `web/NOTICE` is met by a named part of the page and a named check (the table under "How the page meets the additional term").
- `.prose`, `.key-value` and `.app-footer` are built to the design system and listed in `/styleguide` and in the catalog (D9).

## Non-Goals

- Detecting modifications. The app cannot see whether its own source or its gem was changed. It reports what the build arguments say and what the operator says, and the page says so (D2, "The honesty limit").
- Showing the pinned `trucebearer-adjudicator` version. `Gemfile.lock` holds it, and the page's source link leads there.
- The publishing workflow for the image (#53). This feature names the two build arguments it needs and adds the lines that receive them to `web/Dockerfile`. It never edits `.github/`.
- A setting that hides, shortens or disables the page or the footer link. The term "may not be removed" (D8).
- Translating the page, an admin screen for the operator's text, or markdown or HTML in that text (D3).
- Per-game or per-viewer content. The page is the same for every viewer.
- Updating root files. `docs/architecture.md` (the list of environment variables) and the "Left for the builder" bullet in `docs/repository-layout.md` need a root pull request afterwards (see "Out of Scope").

## Users and Context

**Primary users:** A player or host at the table who taps the footer link on a phone at about 360 pixels wide, wanting to know who runs this instance and what it runs.
**Secondary users:** The operator of a self-hosted instance, who sets four environment variables and reads the page to check them. A person who found the instance on the internet and wants its source.
**Usage context:** A short read, away from any game. No sign-in, no game cookie, no game data.
**User mental model:** "Where is the small print? What is this, who runs it, can I get the code?"

## How the page meets the additional term

Quoted parts of the term are paraphrased; the source is `web/NOTICE`.

| Part of the term | How the page meets it | Checked by |
|---|---|---|
| The instance marks itself as modified in its user interface | When the operator has described modifications, the About page opens with a warning banner saying the instance is modified (D4). The mark is on the page the term names (its second sentence), not on every page: the footer link is the same on every instance and leads to it. That is a decision, not an oversight. | AC-3.1, AC-5.1 |
| The notice sits on the page that offers the Corresponding Source under section 13 | The source link and the modification notice are on the same page, `/about`. When a modified instance has not said where its source is, that page says so in words and does not offer the project's repository as its own source (D5). | AC-3.6 |
| A short description of the modifications | The operator's text, shown as plain text under "Changes by the operator" (D3). | AC-3.2 |
| The date of the most recent modification | The operator's date, shown as a date. A modified instance whose date is missing or not a date says so in words (D4). | AC-3.3, AC-3.4 |
| "Modified" means any change to the program or the bundled gem, compared with a published version or an official image; changing or updating any other dependency is a modification too | The page reports whether the build claims to be a published version, through the build arguments (D1, D2). The operator declares changes, including a changed or updated dependency, in their own words (D3). The README tells an operator who runs `bundle update` to declare it. | AC-1.1, AC-2.1, AC-8.3 |
| Configuring the program through its settings and variables, changing deployment files that don't alter behavior, and moving to another published version are not modifications | The page shows no notice for them. `web/README.md` says that setting the four variables is configuration, and that `TRUCEBEARER_MODIFICATIONS` is how an operator declares changes to the program. | AC-8.4 |
| The term may not be removed from copies of the program | The term lives in `web/NOTICE`, which `.dockerignore` does not exclude, so it ships in every image. Separately, as a design choice (D8), the route, the page and the footer link are unconditional: no variable switches any of them off. | AC-2.4, AC-8.6, AC-5.4, AC-4.7 |
| The trademark term (section 7(e)) and the disclaimer in `web/NOTICE` | The page links `TRADEMARKS.md` and shows the disclaimer paragraph of `web/NOTICE`, read from that file (D6). | AC-4.4, AC-4.5 |

## Decisions

**D1. The app learns its version and commit from two build arguments. Approved by the coordinator.** `web/.dockerignore` excludes `/.git` and the image's build context is `web/`, so the app cannot read its own commit at run time. It is told at build time:

- `TRUCEBEARER_VERSION`: the bare version with no prefix. For the tag `web-v0.3.1` it is `0.3.1`. The shape is `MAJOR.MINOR.PATCH` with an optional `-prerelease` suffix.
- `TRUCEBEARER_COMMIT`: the full 40-character lowercase SHA the tag points at.

`web/Dockerfile` declares both as `ARG` with an empty default and copies them to `ENV` in the final stage, after the lines that copy the app in, so that the gem layer's cache is not disturbed and the values persist in the image. The #53 workflow passes them as build arguments when it builds a `web-vX.Y.Z` tag. The lines use the `ENV KEY=value` form, because the Dockerfile's `# check=error=true` rejects the legacy form. With neither argument, nothing changes: the image behaves as today. The app reads the two names from the environment each time the page is drawn (as `TRUCEBEARER_TIME_ZONE` is), and an empty value counts as unset.

**Accepted limit.** Until #53 publishes images, the only deploy path (the README's local Kamal build) never passes the arguments, so every instance reads "does not claim to match a published version", the maintainer's at a clean tag included. An operator who builds from a checkout of a tag may pass the two values under `builder.args` in `deploy.yml` (a deployment file, so it is not a modification), and the README shows how. Nothing in `deploy.yml` passes them by default.

*Alternatives weighed.* (a) A `VERSION` file in `web/`: a second place to keep in step with the git tag, and no commit. (b) Reading `git` at boot: the image has no `.git`. (c) Kamal's own version label: it describes a deploy, not a published release, and a dirty working copy gets a suffix. Build arguments keep one source of truth, the tag.

**D2. "Matches a published version" means: both build arguments are present and well-formed.** The page calls a build *published* when `TRUCEBEARER_VERSION` matches `\A\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?\z` and `TRUCEBEARER_COMMIT` matches `\A[0-9a-f]{40}\z`. Otherwise it claims no published version and shows neither value (a value that cannot be backed up is not shown). A published build shows the version, the commit as its first 12 characters linked to the commit in the project's repository, and a link to the tag `web-v<version>`. A reader who doubts it can compare the commit with the tag on GitHub.

**The honesty limit.** The arguments prove nothing cryptographically: anyone who builds the image can pass any values, and anyone who runs it can override the two variables at run time. The disclosure that the license asks for is the operator's own description of changes (D3). The page words its claim accordingly ("This build says it is...") and the README says the same. A published build with an operator's modification text shows both: the build was labeled as a release, and the operator reports changes on top of it.

**D3. The operator sets four environment variables. Recommended; to confirm at Gate A.** Three are about modifications and contact, one about the source link (D5). None is a secret, so each goes under `env.clear` in `config/deploy.yml`, read from the deploy machine's environment, like `TRUCEBEARER_CABLE_ORIGINS`.

| Variable | What it holds |
|---|---|
| `TRUCEBEARER_MODIFICATIONS` | A short description of how this instance differs from the published program. Plain text, shown escaped. Setting it makes the page say the instance is modified. |
| `TRUCEBEARER_MODIFIED_ON` | The date of the most recent modification, `YYYY-MM-DD`. |
| `TRUCEBEARER_OPERATOR_CONTACT` | How to reach the operator, plain text (an email address or a URL, written out). Shown whether or not the instance is modified. |
| `TRUCEBEARER_SOURCE_URL` | Where this instance's source is offered, an `http` or `https` URL. For an instance that reports no modifications the default is the project's repository; a modified instance must set it (D5). |

Blank and unset are the same for every variable. Every value is one line: runs of whitespace, newlines included, collapse to a single space (`split.join(" ")`, plain Ruby, in the app and in `deploy.yml`), and stray spaces are trimmed. `deploy.yml` writes each value with `to_json`, so a double quote, a backslash, a colon, a `#` or a `%` in the operator's text cannot break the YAML or change the value. Kamal passes each clear value on the `docker run` command line, so a `$` followed by braces in a value would be expanded by the server's shell; the README tells the operator to avoid it. A variable left unset renders as an empty string, which Kamal passes as a bare `--env NAME`, so Docker uses the server's own value for that name if it has one. That is harmless and documented, not worked around.

*Alternatives weighed.* Rails credentials: the README and `web/AGENTS.md` already say that every setting comes from environment variables so that self-hosters run the same image; credentials need the master key and a rebuild or file edit to change a sentence. A file mounted into the volume: a new moving part. Environment variables it is.

*Plain text only.* The text is escaped and not linkified. It is operator-written and trusted, but nothing in it should be able to change the page's structure, and the contact line works as plain text.

**D4. The four states.** The page's text depends on two facts: is the build published (D2) and has the operator described modifications (`TRUCEBEARER_MODIFICATIONS` present).

| Build | Modifications text | The page says |
|---|---|---|
| published | none | The build says it is version V at commit C. "The operator has not reported any changes to the program." |
| published | present | The warning banner (modified). Build rows as above. The description, and the date or "The operator has not given a date." |
| not published | none | "This build does not claim to match a published version." "The operator has not reported any changes to the program." |
| not published | present | The warning banner. "This build does not claim to match a published version." The description, and the date or its absence. |

The banner is the app's existing `shared/_banner` partial, kind `warning`, so it carries the word "Warning:". Its sentence: "This instance has been modified from the program the Trucebearer project publishes." A date that is present but not a real calendar date counts as not given. The partial gives a warning `role="alert"`, so the notice is announced on each load of this one page. That is accepted: it is the notice the license asks for.

**D5. The source link defaults to the project's repository and can be changed, and a modified instance must say where its own source is.** AGPL section 13 asks an instance to offer the source of the version it runs. For an instance that reports no modifications, that is the project's repository, `https://github.com/plainprogrammer/trucebearer`. Three cases:

| Modifications | `TRUCEBEARER_SOURCE_URL` | "Source code" shows |
|---|---|---|
| none | unset or invalid | A link "Source code of this instance" to the project's repository. |
| any | set and valid | A link "Source code of this instance" to that address, and a second link "The project's repository". |
| present | unset or invalid | No "Source code of this instance" link. The sentence "The operator has not said where the source of the modified version is offered. Ask the operator." (with the contact, when given), and the project's repository linked as "The project's repository, which this instance was changed from". |

A modified instance that has not said where its source is never presents the project's repository as its own. A value that is not an `http` or `https` URL with a host is invalid, and the page never shows it. The links for the commit, the tag and the license files always point at the project's repository, because they describe the upstream build.

**D6. The disclaimer is read from `web/NOTICE`, not typed into the app.** The spec for the base stylesheet (020 AC-6.5, `spec/styles/words_spec.rb`) forbids the game's name under `app/`, `lib/` and `spec/`, while `web/AGENTS.md` allows it in plain body text and `web/NOTICE` already holds the disclaimer paragraph the page must show. So the page reads the last paragraph of `web/NOTICE` (the one that starts "Trucebearer is an independent, unofficial companion") through a small class, `NoticeText`, and draws it in `.prose` at body size, as plain text. One source of truth: the notice cannot drift from the page, and the words rule needs no exemption. `NOTICE` ships in the image (the Dockerfile's `COPY . .` and `.dockerignore` keep it; a spec guards both). If the paragraph cannot be found, the page raises, so a changed `NOTICE` fails a spec and never silently drops the disclaimer.

*Alternative weighed.* Typing the paragraph into a view and exempting that one file from the words rule: it copies the text a second time and amends spec 020.

**D7. The license map is written in the view, in the app's own words, from the root `NOTICE`.** The root `NOTICE` is outside the Docker build context, so the page cannot read it; `web/NOTICE` carries only part of it. The page lists what the running app is made of, one `.key-value` row each, and links `LICENSE` and `NOTICE` files in the repository at the build's tag (or at `main` for a build that is not published):

| Part | License, as the page words it |
|---|---|
| This web app | AGPL-3.0-or-later, with the additional term of section 7(c) (a modified version must say so) and the trademark term of section 7(e) |
| The rules engine (`trucebearer-adjudicator`) | AGPL-3.0-or-later |
| Artwork, logo and unit icons | CC BY-SA 4.0, © 2026 James Thompson |
| The IBM Plex Mono font | SIL Open Font License 1.1, © 2017 IBM Corp. |
| The wordmark's letter shapes (Fraunces, outlined) | SIL Open Font License 1.1, © The Fraunces Project Authors |

A last line says that other gems and libraries keep their own licenses and links `Gemfile.lock`. A spec reads the root `NOTICE` and `web/NOTICE` in the repository (it is a repository spec, and may read them, as `spec/assets/icons_spec.rb` reads `assets/`) and fails when a row's license does not appear in the file that names it: `AGPL-3.0-or-later` and `CC BY-SA 4.0` in the root `NOTICE`, `SIL Open Font License 1.1` in both, with `(C)` read as `©` and line breaks joined before matching (`web/NOTICE` wraps some holders across lines), and each copyright holder and year in `web/NOTICE` or the root `NOTICE`. A root-only pull request does not run the web specs (the web workflow is path-filtered), so a later change to the root `NOTICE` can only be caught by the next web pull request. That is a known limit.

**D8. The footer: one link, after `main`, on every page the layout draws.** The layout renders `shared/_footer` after `<main>` and before the sticky action area, unconditionally (not inside `if` and not behind any setting). The footer holds one link, "About this instance", to `/about`. It sits before the action area so that, at the bottom of a page with a sticky bar, the link scrolls clear of the bar and is never covered. Pages the layout does not draw (the static files in `public/`, such as the 404 page) have no footer, and are not "pages" of the app in this sense; they hold no instance information. The About page carries the footer too.

**D9. The three components.**

- **`.prose`.** A block of running text: a comfortable line length (about 65 characters), the base spacing between paragraphs and lists, links inheriting the link tokens. Used for the About page's sentences and the disclaimer.
- **`.key-value`.** A `<dl>` of term/value rows: the term in muted small text above the value, a row border from `border`, values that break long words (`overflow-wrap: anywhere`) so a 40-character string or URL never scrolls the page sideways. No mono face: the design system keeps it for a short list of uses, and a commit is shown as a 12-character link. Used for the build rows, the operator's contact and date, and the license map.
- **`.app-footer`.** The footer of D8: `page` ground, the link a 44-pixel target in the link tokens, a top rule from `border`.

Each uses existing tokens only. Their CSS is in `components.css` (`.prose`, `.key-value`) and `layout.css` (`.app-footer`), each block under a two-space-indented `/* ---- Name (#51): what it is ---- */` comment, in the house style (the game card's size check ends its block at the next two-space `/* ----` line), and together stays within 1,500 bytes (AC-6.4). **Risk:** the stylesheets stand at 31,057 of 32,768 bytes, so about 1,700 bytes remain for these three and any style-guide sample rules. If the real CSS does not fit, the plan stops and asks before the cap is raised (spec 022 changelog 1.2.0 is the precedent).

**D10. The route.** `GET /about` to `AboutController#show`, named `about`. The page reads, sets and deletes no `host_`, `seat_` or `step_in_` cookie (the layout's CSRF tags still set Rails' own session cookie, which `comparable` leaves out, as spec 028 D7 records), and the page is the same for every viewer and every request, apart from the deployment's own environment. Request specs set the environment by giving the controller's `InstanceInfo.current` a value built with `InstanceInfo.build(hash)`; the process environment is not touched. It is classified `shows: :none, revealed: :none` in `spec/support/secrecy_routes.rb` with a `why` text, so the route-table guard and the invariance sweep (which then request `/about` as each of the six viewers) cover it. A plain Turbo Drive page with a meaningful URL, as `web/AGENTS.md` asks for Hotwire Native.

**D11. Specs and docs this feature amends.**

- Spec 022 (the next free minor): FR-9's route table gets a `GET /about` row ("No game data. Static text and the deployment's settings"), recorded by a changelog row, placed newest first, that names FR-9, `GET /about` and spec 051 and none of the strings that `spec_amendments_spec.rb` uses to find other rows ("spec 028", "spec 029", "Amended by spec 027"), and checked in that file.
- `web/docs/design-system.md`: the catalog row "Prose page, key-value list" and "Footer" turn into built rows naming #51, the classes and the partials; the "Component catalog" intro and its "Built by" cells follow the existing pattern, and `spec/docs/design_system_spec.rb` checks them.
- `web/README.md`: the self-host note's variable table gets the four variables, and a short section "About this instance" says what the page shows, that the variables are configuration and not modifications, and the honesty limit. `spec/docs/self_host_note_spec.rb` already requires every `env.clear` key to appear in the README.
- `web/config/deploy.yml`: the four variables under `env.clear`, each as `<%= value.to_json %>` of the value with whitespace squished and stripped, and a commented example of `builder.args` for the two build arguments. `spec/support/deploy_config.rb` lists the variables it lets a spec set, and gains the four.
- `web/Dockerfile`: the two `ARG`/`ENV` pairs of D1.

**D12. Page content, in order.**

1. `h1` "About this instance", then one sentence: what Trucebearer is for, in plain body text, and that this page says who runs this copy and what it is made of. The sentence does not name the game.
2. When modified: the warning banner (D4).
3. `h2` "This build": `.key-value` rows Version, Commit, Published version (D2, D4).
4. `h2` "Changes by the operator": the D4 text, the description, the date.
5. `h2` "Operator": the contact row, or "The operator has not given a contact."
6. `h2` "Source code": the source link (D5) and one sentence on the right to the source under AGPL section 13.
7. `h2` "Licenses": the map of D7.
8. `h2` "Notices": the copyright line of `web/NOTICE` ("Copyright © 2026 James Thompson"), one sentence that the program comes with no warranty, as the license says, and a link to `LICENSE`; the trademark sentence and the link to `TRADEMARKS.md` (at `main`, as `web/NOTICE` links it); and the disclaimer paragraph of D6. *Pending Gate A (Open Question 4):* AGPL section 5(d) asks an interactive interface to display its legal notices, and the copyright and no-warranty sentences are those.

## URLs

| Path | Method | Notes |
|---|---|---|
| `/about` | GET | The page above. Status 200, no game cookie, no game data. |

No other route changes.

## User Stories

### Story 1: A published build says what it is (the first test)

**As a** player
**I want** to see which version I am using
**So that** I can tell it from a copy someone changed

**Acceptance criteria:**

- [ ] **AC-1.1** *(the first test, a request spec)* Given `TRUCEBEARER_VERSION=0.3.1` and `TRUCEBEARER_COMMIT` set to 40 lowercase hex characters, and no operator variables When a browser requests `/about` Then the response is 200, the `.key-value` list has a "Version" row with `0.3.1`, a "Commit" row whose link text is the first 12 characters and whose `href` is the commit in `https://github.com/plainprogrammer/trucebearer`, and a "Published version" row that names `web-v0.3.1` and links that tag
- [ ] **AC-1.2** Given the same build and no `TRUCEBEARER_MODIFICATIONS` Then there is no banner on the page and "Changes by the operator" says the operator has not reported any changes to the program
- [ ] **AC-1.3** Given a version with a prerelease suffix (`1.0.0-rc.1`) and a valid commit Then the build counts as published and the tag link names `web-v1.0.0-rc.1`
- [ ] **AC-1.4** Given `InstanceInfo.build(hash)` Then it reads only the hash passed to it, and `InstanceInfo.current` is `build(ENV)`, so a unit spec decides each case without touching the process environment

### Story 2: A build that does not claim to be published

**Acceptance criteria:**

- [ ] **AC-2.1** Given neither build argument When `/about` is requested Then it says "This build does not claim to match a published version.", has no "Version" row and no "Commit" row, and no link to a tag or a commit
- [ ] **AC-2.2** Given only a version, only a commit, a version that is not `X.Y.Z` (`v1.2.3`, `1.2`, `1.2.3.4`, `1.2.x`), a commit of 39 or 41 characters, upper-case or non-hex characters Then each case reads as not published and shows neither value
- [ ] **AC-2.3** Given a blank or whitespace-only value for either argument Then it is the same as unset
- [ ] **AC-2.4** Given `web/Dockerfile` Then its final stage declares `ARG TRUCEBEARER_VERSION` and `ARG TRUCEBEARER_COMMIT`, each with an empty default, and copies each to `ENV` after the final stage's `COPY` of the app, and neither is declared in an earlier stage than the final one; and `.dockerignore` does not exclude `NOTICE` or `LICENSE`, and the `ENV` lines use the `KEY=value` form

### Story 3: An operator says what they changed (the additional term)

**As an** operator of a modified instance
**I want** the page to carry my notice, my description and my date
**So that** my instance follows the license

**Acceptance criteria:**

- [ ] **AC-3.1** Given `TRUCEBEARER_MODIFICATIONS="Changed the order pickers"` (published build or not) When `/about` is requested Then the first block of `main` after the `h1` and its sentence is a `.banner--warning` with the word "Warning:" and the sentence "This instance has been modified from the program the Trucebearer project publishes."
- [ ] **AC-3.2** Given the same Then "Changes by the operator" holds the description text as given (whitespace squished), escaped (a value with `<b>x</b> & "quotes"` appears as text, and the page has no `b` element from it)
- [ ] **AC-3.3** Given `TRUCEBEARER_MODIFIED_ON=2026-11-20` Then the page shows the date as a `<time datetime="2026-11-20">` reading "20 Nov 2026"
- [ ] **AC-3.4** Given modifications and no date, or a date that is not a calendar date (`2026-02-30`, `yesterday`, `20/11/2026`) Then the page says "The operator has not given a date." in the same place, and does not raise
- [ ] **AC-3.5** Given a date but no modifications text Then the page shows no banner and no date (a date alone declares nothing)
- [ ] **AC-3.6** Given modifications and a valid `TRUCEBEARER_SOURCE_URL` Then the notice and the link "Source code of this instance" (to that address) are in the same response body of `/about` (the page that offers the source); and given modifications and no valid source URL Then the page has no "Source code of this instance" link, says "The operator has not said where the source of the modified version is offered. Ask the operator.", and links the project's repository only as "The project's repository, which this instance was changed from"
- [ ] **AC-3.7** Given the four D4 states Then each shows exactly the text of its row, so a published build with modifications shows the banner and the build rows, and an unpublished build without modifications shows no banner

### Story 4: Source, operator, licenses and the disclaimer

**Acceptance criteria:**

- [ ] **AC-4.1** Given no operator variables Then "Source code of this instance" links `https://github.com/plainprogrammer/trucebearer`, and says that the program's license gives every user of the instance the right to its source (in the page's own words)
- [ ] **AC-4.2** Given `TRUCEBEARER_SOURCE_URL=https://git.example.org/me/trucebearer` Then "Source code of this instance" links that address and "The project's repository" links the project's; and given a value that is not a URL (`javascript:alert(1)`, `ftp://x`, `not a url`, `https://`) or is blank Then, with no modifications, the default shows, and, with modifications, the page is the third case of D5 (AC-3.6); either way the bad value appears nowhere in the body
- [ ] **AC-4.3** Given `TRUCEBEARER_OPERATOR_CONTACT=ops@example.org` Then the "Operator" section shows it as escaped plain text, whether or not the instance is modified; unset, it says "The operator has not given a contact."
- [ ] **AC-4.4** Given the page Then it links `TRADEMARKS.md` in the project's repository at `main` and has the sentence that the name and logo are trademarks of James Thompson, usable on the terms of that file
- [ ] **AC-4.5** Given `web/NOTICE` Then the disclaimer paragraph on the page is equal to the last paragraph of `web/NOTICE` with its line breaks joined, and `NoticeText` raises if the paragraph is not found (tested with a temporary file)
- [ ] **AC-4.6** Given the license map Then it has one `.key-value` row for each part of D7 with exactly the license strings of D7's table, and the repository spec of D7 passes (each license, holder and year appears in the notice file that names it)
- [ ] **AC-4.7** Given any setting of the four variables and the two build arguments, including none Then `/about` answers 200 and the "Source code" section (a link or, for a modified instance with no valid source URL, the sentence of AC-3.6), a link to the project's repository, the license map and the disclaimer are always on it (no variable removes them)
- [ ] **AC-4.8** Given a published build Then the links to `LICENSE` and `NOTICE` files point at the project's repository at the tag `web-v<version>`, and given a build that is not published they point at `main`
- [ ] **AC-4.9** Given the source files that draw the page Then the words rule (`spec/styles/words_spec.rb`) passes unchanged, and the page's own sentences never use the game's name outside the `NOTICE` paragraph
- [ ] **AC-4.10** Given the "Notices" section Then it shows the copyright line of `web/NOTICE`, a no-warranty sentence and a link to `LICENSE` (pending Gate A, Open Question 4)

### Story 5: The footer link on every page

**Acceptance criteria:**

- [ ] **AC-5.1** *(request spec)* Given each of: the home page, the new-game form, the join page, a game's seat page, the host page, a phase's results page, the stranger response, the style guide and `/about` itself, and every readable GET path of `SecrecyRoutes` that the invariance sweep requests (the confirmation pages, the position editor, the picker steps and the step-in pages among them), and the 403 refusal that `POST /games` answers without a passphrase When it is requested Then the body has exactly one `footer.app-footer` holding one link "About this instance" to `/about`, after `main` and, when the page has an action area, before it
- [ ] **AC-5.2** Given the stranger responses for an existing game and a missing one Then they are still identical in status, body, headers and cookies (spec 021 AC-5.5), now including the footer
- [ ] **AC-5.3** Given the layout Then the footer is rendered in one place and not inside a conditional (a scan of `app/views/layouts/application.html.erb`)
- [ ] **AC-5.4** Given any configuration of the four variables and two build arguments Then the footer link is present on `/` (no variable hides it)
- [ ] **AC-5.5** Given the existing layout and root specs Then they pass: one `header`, one `main`, no action area unless a page gives one

### Story 6: The three components

**Acceptance criteria:**

- [ ] **AC-6.1** Given `/styleguide` Then it has sections `data-component="prose"`, `"key-value"` and `"app-footer"`, `prose` and `key-value` each with at least two samples that exercise the variants (a long unbroken string in `key-value`, a list and a link in `prose`), and `app-footer` with one sample beside the footer the layout draws on the same page (a `div`, so the page keeps exactly one `footer.app-footer`), and the components list of `spec/requests/styleguide_spec.rb` names them
- [ ] **AC-6.2** Given `web/docs/design-system.md` Then the catalog rows for `.prose`, `.key-value` and `.app-footer` name #51, say "built", and name the partials and class names, and `spec/docs/design_system_spec.rb` checks each
- [ ] **AC-6.3** Given the stylesheets Then the three components use tokens only (`stylesheet_rules_spec` passes), the total stays at or under 32,768 bytes and `styleguide.css` at or under 6,144
- [ ] **AC-6.4** Given the three blocks Then each is under a two-space-indented `/* ---- Name (#51): ... ---- */` comment, a spec measures each from its comment to the next two-space `/* ----` line, and together they are at most 1,500 bytes
- [ ] **AC-6.5** Given a link in `.prose` and in `.key-value` Then it is a real link with the link and visited tokens, and the documented contrast pairs still pass (no new color)

### Story 7: The screens at 360 pixels

**Acceptance criteria:**

- [ ] **AC-7.1** *(system spec)* Given `/about` for a published, unmodified build with a contact, at 360 pixels Then there is no sideways scroll (`scrollWidth <= clientWidth` for the document and for each `.key-value` and `.prose` block), and the commit link and the source link are at least 44 pixels tall
- [ ] **AC-7.2** Given `/about` for a modified, unpublished build with the longest sensible values (a 400-character description, a 120-character contact with no spaces, a long source URL) at 360 pixels Then there is no sideways scroll
- [ ] **AC-7.3** Given a page with a sticky action area (a seat's order screen) scrolled to its end at 360 pixels Then the footer link is fully visible above the action area and is at least 44 pixels tall
- [ ] **AC-7.4** With `SCREENSHOTS=<dir>` the spec writes screenshots at 360 pixels of the published page, the modified page and the home page's footer; the pull request holds them under `web/docs/specs/051-about-instance/screens/`

### Story 8: Deployment and the docs

**Acceptance criteria:**

- [ ] **AC-8.1** Given `config/deploy.yml` rendered with the four variables set and unset Then `env.clear` passes each of them (a trimmed, single-line string, an empty string when unset) and none is listed under `env.secret`, and rendering without them still works; and given a value holding a double quote, a backslash, a colon, a `#`, a `%`, `{{` and a newline Then the rendered file parses and the value that reaches `env.clear` is the squished original
- [ ] **AC-8.2** Given `web/README.md` Then the self-host note's table has a row for each of the four variables with "No" in the secret column, and the existing note specs pass
- [ ] **AC-8.3** Given `web/README.md` Then a section "About this instance" names the page, the four variables and the two build arguments, says that the build arguments prove nothing cryptographically, and says that the variables are configuration and not modifications of the program, that changing or updating any other dependency (`bundle update`) is a modification to declare, that a `$` followed by braces in the text is expanded by the server's shell and so should be avoided, and how to pass the two build arguments under `builder.args` for a local build from a tag (D1, accepted limit)
- [ ] **AC-8.4** Given that section Then it tells an operator who modified the program to set `TRUCEBEARER_MODIFICATIONS`, `TRUCEBEARER_MODIFIED_ON` and `TRUCEBEARER_SOURCE_URL` (the last is required for a modified instance: without it the page says the operator has not said where the source is), and says that the page cannot detect changes on its own
- [ ] **AC-8.5** Given spec 022 Then its changelog has a row for spec 051 (the next free minor) that names FR-9 and `GET /about`, FR-9's table has a `GET /about` row, its version line is at least that row's, and `spec/docs/spec_amendments_spec.rb` checks the row

- [ ] **AC-8.6** Given the repository Then `web/NOTICE` is present and holds the heading "Additional term under AGPL section 7(c)", so the term travels in the image beside the page that serves it

### Story 9: Secrecy and sameness

**Acceptance criteria:**

- [ ] **AC-9.1** Given the route table Then `GET /about` is classified `shows: :none, revealed: :none` with a `why`, and the guard that every route is classified passes
- [ ] **AC-9.2** Given the invariance sweep's six viewers and a viewer with no cookies When each requests `/about` Then the responses are equal under `comparable` (status, body, the three headers and the game cookie lines: no `host_`, `seat_` or `step_in_` cookie is set or deleted), apart from the CSRF token
- [ ] **AC-9.3** Given the files this feature adds (the controller, `InstanceInfo`, `NoticeText`, the page's views and the two partials; the shared layout is outside this scan and is covered by AC-9.2) Then a scan finds no read of `cookies`, `Game`, `Seat`, `Phase`, `saved_orders`, `SavedOrder` or `Submission`
- [ ] **AC-9.4** Given `bundle exec rspec` Then the whole suite passes, including the boundary spec for the rules engine (this feature adds no use of the gem's constants)

## Functional Requirements

### FR-1: InstanceInfo

`InstanceInfo.build(env)` returns (and `InstanceInfo.current` is `build(ENV)`) an immutable value (built on `Data`) with: `version`, `commit` (nil unless both build arguments are well-formed), `published?`, `modifications`, `modified_on` (a `Date` or nil), `modified?` (modifications present), `contact`, and `source_url`. It trims every value, treats blank as nil, applies the shapes of D2, the date rule of D4 and the URL rule of D5, and raises on nothing. It has helpers for the project's repository addresses (commit, tag, a file at the build's ref).

### FR-2: NoticeText

`NoticeText.disclaimer` returns the last paragraph of `Rails.root/NOTICE` with line breaks joined, and raises when the file or the paragraph is missing.

### FR-3: The page and the footer

`AboutController#show` assigns `InstanceInfo.current` and draws the page of D12 with `shared/_banner`, `.key-value`, `.prose`. `shared/_footer` draws the footer. Both partials hold the only copy of their markup.

### FR-4: The build arguments

The Dockerfile of D1.

## Non-Functional Requirements

### Security

- Every operator value is escaped; no value is rendered as HTML or used as a link `href` except the source URL (D5), which must be `http` or `https` with a host.
- The page reads no game cookie and no game data, and holds no token or join code.
- The environment is read only through the four variable names and two build-argument names of D1 and D3.

### Accessibility and layout

- One `h1`, `h2`s in the order of D12, each `.key-value` a real `dl` with `dt` and `dd`. Links are real links; targets are at least 44 pixels tall; no information is carried by color alone, and the modified notice is words in the banner.

### Reliability

- A bad value in any variable never raises: it reads as not given. The one raise is a damaged `NOTICE` (D6), which a spec catches.

## Error Scenarios

| Situation | Result |
|---|---|
| No variable and no build argument set | The page of the "not published, none" row of D4, source link to the project |
| A malformed build argument | Treated as not published; neither value shown |
| A malformed date, or modifications with no date | "The operator has not given a date." |
| A source URL that is not `http(s)` with a host | Ignored. With no modifications the project's repository is shown as the source; with modifications the page says the operator has not said where the source is (D5) |
| `NOTICE` without its disclaimer paragraph | The page raises; `NoticeText`'s spec fails first |

## Open Questions

All five were settled at Gate A (changelog 1.0.2); they are kept below with the reason for each answer.

1. **D3: environment variables or credentials for the operator's text.** Recommended: environment variables, as the self-host note does for every other setting. To confirm at Gate A.
2. **D5: `TRUCEBEARER_SOURCE_URL`.** The Issue names "the source link" only. A fork that is hosted elsewhere cannot satisfy section 13 with a link to the upstream repository, so the recommendation adds one variable. If the maintainer wants no fourth variable, D5 becomes a constant, and a modified instance's operator links their source in their modification text.
3. **D6: reading the disclaimer from `web/NOTICE`.** Recommended over typing it in a view and exempting that file from the words rule. To confirm at Gate A.
4. **D12: a copyright and no-warranty notice.** The Issue says "the disclaimer", which may mean only the trademark disclaimer. AGPL section 5(d) also asks an interactive interface for its legal notices. Recommended: include the copyright line and one no-warranty sentence (two lines, AC-4.10). If the maintainer wants the Issue's list only, drop them and AC-4.10.
5. **D1: local Kamal builds show "does not claim" until the operator passes the build arguments.** Accepted as written; raised in case the maintainer wanted `deploy.yml` to pass them by default.

## Out of Scope (Future Considerations)

- A root pull request, with an Issue labeled `repo` opened by the coordinator: `docs/architecture.md` (the list of the app's environment variables, now four longer, and the two build arguments) and `docs/repository-layout.md` (the "About this instance" bullet under "Left for the builder" is done).
- Showing the pinned gem version (read through `RulesEngine`).
- A check that the commit really is the one the tag names (it needs the network).
- Glyphs in the banner and the footer (#82).
