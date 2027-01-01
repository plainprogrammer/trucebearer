# Implementation Plan: Links to the operator's privacy policy and terms

**Goal:** An operator's two optional addresses show as links, and as one sentence where a person signs in or joins.
**Spec:** web/docs/specs/417-policy-links/spec.md
**Created:** 2027-01-01

Paths are under `web/` unless they start with `web/`.

## Global Constraints

- An instance that sets neither setting looks exactly as it does today.
- The app holds no policy text, adds no dependency and changes no stylesheet file. Nothing on screen or in docs says what a policy says or gives advice about one.
- No real address in any file: examples use `example.org`.
- The account page's view is not touched, and `docs/architecture.md` is not touched (the coordinator changes it separately).
- Code comments and specs give the reason or point at a document and heading; they never cite a spec number.
- Run only targeted specs locally: `mise x -- bundle exec rspec <files>` from `web/`, expected `0 failures`; `mise x -- bundle exec rubocop`, expected no offenses. CI runs the whole suite.
- Each commit message ends with `Co-Authored-By: Claude Sonnet 5.6 <noreply@anthropic.com>`.

## Review Focus

1. **An unset instance changes.** The footer is on every page. Pinned in T2: "the footer is exactly today's when neither is set".
2. **A value that is not text stops every page.** The footer reads it on every request. Pinned in T1: "refuses bytes that are not text".
3. **A privacy-only instance says someone agrees to something.** Pinned in T3: "privacy alone says nothing about agreeing".
4. **Removing the footer guard lets the About link become conditional.** The license needs that link. Pinned in T2: "the About link is outside every condition".
5. **A redrawn page loses the sentence.** The 422 renders go through other controllers. Pinned in T3: "stays on a refused submit".

## Wave 0: Contracts and Stubs

### Task T0: The reading's contract

**Implements:** FR-1
**Files:** `app/models/operator_policies.rb`, `spec/models/operator_policies_spec.rb`, `spec/support/sign_in_env.rb`
**Interfaces:**
- Consumes: nothing.
- Produces: `OperatorPolicies.current -> OperatorPolicies`; `OperatorPolicies.build(env) -> OperatorPolicies`; `#privacy_url -> String | nil`; `#terms_url -> String | nil`; `#links -> Array[[String, String]]` (label and address, "Privacy policy" first, set ones only).
- `SignInEnv::VARIABLES` gains `TRUCEBEARER_PRIVACY_URL` and `TRUCEBEARER_TERMS_URL`, so every example starts with both unset and `with_env(...)` sets them. The module's comment says so.

**Test cases:**
- `keeps an https address` — Given `https://example.org/privacy`, `HTTPS://example.org/t` and `https://example.org:8443/a?b=1#c`, when built, then each is kept as written.
- `squishes` — Given `"  https://example.org/t\n"`, then `https://example.org/t`.
- `treats unset and blank as nothing` — Given no value, `""` and `"  "`, then nil and `links == []`.
- `refuses what is not an https address` — Given `http://example.org`, `example.org/privacy`, `/privacy`, `//example.org/x`, `https:///x`, `https:x`, `https://user@example.org`, `javascript:alert(1)`, `https://exa mple.org`, `https://example.org/datenschutzerklärung`, then nil each.
- `refuses bytes that are not text` — Given `"https://example.org/\xFF"` as invalid UTF-8 and as binary, then nil and no error.
- `lists the set ones in order` — Given both, then `[["Privacy policy", p], ["Terms of service", t]]`; given terms alone, only the second.

**Depends on:** nothing
**Wave:** 0

```ruby
# The links an operator gives to their own privacy policy and terms of service. It reads those two settings and nothing else,
# because the footer of every page asks, and no other setting may stop a page from drawing
# (docs/behavior/about-and-self-hosting.md, "The operator's privacy policy and terms").
class OperatorPolicies < Data.define(:privacy_url, :terms_url)
  def self.current = build(ENV)

  def self.build(env) = new(privacy_url: nil, terms_url: nil)

  def links = []
end
```

The pointer in that comment needs its heading, which T5 writes; `spec/docs/doc_pointers_spec.rb` is run after T5.

Run the model spec and confirm the "keeps", "squishes" and "lists" cases fail. Commit with T1 (the stub alone is not useful history).

## Wave 1: The reading

### Task T1: `OperatorPolicies`

**Files:** Modify: `app/models/operator_policies.rb`
**Interfaces:**
- Consumes: T0's signatures.
- Produces: the same, working. A value counts only when it is ASCII (checked before it is split), and `URI.parse` gives a `URI::HTTPS` with a host and no user information; `URI::Error` means nil.

**Test cases:** all of T0's pass.

**Implements:** FR-1 | **Satisfies:** AC-1.4, AC-1.5
**Depends on:** Wave 0
**Wave:** 1

Commit: `feat(417): read the operator's two policy addresses`.

## Wave 2: The pages and the deploy file

### Task T2: Footer and About page

**Files:**
- Modify: `app/views/shared/_footer.html.erb` (its comment too, which says there is one link and no condition; the new one names neither `ENV` nor `InstanceInfo`), `app/views/about/show.html.erb`, `spec/requests/footer_spec.rb`, `spec/requests/about_spec.rb` (its list of the files that draw the About page gains `app/models/operator_policies.rb`)
- Create: `spec/requests/policy_links_spec.rb`

**Interfaces:**
- Consumes: `OperatorPolicies.current.links`.
- Produces: footer markup. With no link: exactly what the partial draws today. With a link: `<footer class="app-footer stack">`, today's `div.app-column`, then a second `div.app-column` holding the links joined by " · ". The class `stack` gives 16px between the rows with no stylesheet change. About page: in the "Operator" section, after the contact or "no contact" sentence, `ul.list` of `a.list__row`, only when a link is set. Every link has `rel="noreferrer"` and no `target`.

**Test cases:**
- `the footer is exactly today's when neither is set` — Given unset, then blank, then `http` values, when `/` is requested, then the `<footer>` source equals the literal `<footer class="app-footer">\n  <div class="app-column"><a href="/about">About this instance</a></div>\n</footer>`.
- `both` — Given both, then `/`, `/join`, `/about`, `/sign-in` footers hold "About this instance" and a second row "Privacy policy · Terms of service" with those hrefs and `rel="noreferrer"`, no `target`.
- `one` — Given terms alone, then the second row holds that link and no "·".
- `the About page lists them` — Given both, then `#about-operator`'s section has two `a.list__row`s after the contact, each with `rel="noreferrer"` and no `target`; with no contact, after "The operator has not given a contact."; unset, no list.
- `a refused value appears nowhere` — Given `http://refused.example.org` in both, then the bodies of `/`, `/sign-in`, `/about` and `/join/:code` never include `refused.example.org`, and equal the unset bodies (the test environment puts no form token in a page).
- `the About link is outside every condition` (replaces the guard in `footer_spec.rb` that forbade any `if` in the partial) — the partial has one line with `about_path`, that line holds no `if`, `unless` or `case`, no such block is open at it, and the partial names neither `ENV` nor `InstanceInfo`.

**Implements:** FR-2 | **Satisfies:** AC-1.1, AC-1.2, AC-1.3, AC-1.4, AC-1.6, AC-1.7
**Depends on:** Wave 1
**Wave:** 2

Commit: `feat(417): link the operator's policies in the footer and on the About page`.

### Task T3: The sentence

**Files:**
- Create: `app/views/shared/_policy_sentence.html.erb`, `spec/requests/policy_sentence_spec.rb`
- Modify: `app/views/sign_ins/show.html.erb`, `app/views/sign_in_links/show.html.erb`, `app/views/joins/show.html.erb`

**Interfaces:**
- Consumes: `OperatorPolicies.current`.
- Produces: `render "shared/policy_sentence", doing: "signing in" | "joining"`. It draws nothing with no link; otherwise one `p.text-muted`: "By {doing} you agree to the terms of service." when terms are set, then "Read this server's privacy policy." when a privacy address is set. "terms of service" and "privacy policy" are the links (`rel="noreferrer"`).
- Placement: sign-in, after the introduction: in the passkey branch above the passkey block; in the other branch after `passkeys/elsewhere`; both are above the form. "Sign in as ...": above the form with the button, after the warning banner. "Pick a power": after the "Already playing" paragraph, above the tiles, only `unless @taken.size == RulesEngine.powers.size`.

**Test cases:**
- `both` — Given both, then `/sign-in` reads "By signing in you agree to the terms of service. Read this server's privacy policy." (text squished), each link with its href, `rel="noreferrer"` and no `target`.
- `terms alone` — then only the first sentence.
- `privacy alone says nothing about agreeing` — then only "Read this server's privacy policy." and the body holds no "agree".
- `unset` — `/sign-in`, the link page and `/join/:code` hold no "agree" and no "this server's privacy".
- `sign-in order` — the sentence comes before the passkey block and the form in document order; with an iOS shell user agent and no app named, after the "Passkeys work in your browser" sentence and before the form.
- `the link page` — Given a link from `SignInLink.issue!(email, with_code: false)`, which the `sign_in:link` task calls, when opened, then the sentence with "signing in" stands before the form.
- `mail and policies together` — `with_env` unsets every listed variable it is not given and `with_mail_on` is built on it, so a mail block inside a policy block clears both addresses: pass them in one `with_env` call, or request the page after the mail block closes (T6 too).
- `join` — then "By joining you agree ..." before the power tiles; with every seat taken, no sentence and the footer still holds both links.
- `stays on a refused submit` — a bad email address posted to `/sign-in/email`, and a taken power posted to `/join/:code/seat` while another is free, both answer 422 with the sentence.
- `only the footer elsewhere` — `/join` and `/sign-in/check` (after asking): the footer holds both links and `main` holds no link to either address.

**Implements:** FR-2 | **Satisfies:** AC-2.1 to AC-2.8
**Depends on:** Wave 1
**Wave:** 2

Commit: `feat(417): say so where a person signs in or joins`.

### Task T4: Deploy file, README, changelog

**Files:**
- Modify: `config/deploy.yml`, `spec/support/deploy_config.rb`, `spec/config/deploy_config_spec.rb`, `README.md`, `CHANGELOG.md`
- Create: `spec/docs/policy_links_note_spec.rb`

**Interfaces:**
- Consumes: the two variable names.
- Produces: `env.clear` lines for both, written `<%= ENV[name].to_s.split.join(" ").to_json %>` beside the About page's; two rows in the README's variable table (`Deploy machine's shell, optional`, secret `No`); a section `## Privacy policy and terms` after "About this instance" holding what the spec's FR-3 lists; a line under "Unreleased" / "Added" that names both variables and says a private copy of `config/deploy.yml` needs the two lines.

**Test cases:**
- `passes each in the clear, squished, never as a secret` and `renders an empty string when unset` — in `deploy_config_spec.rb`, as the About settings are tested.
- `lists both in the variable table, not secret` — in the note spec.
- `says what an operator is told` — the section matches: `https`; holds no policy text; `TRUCEBEARER_TERMS_URL` puts the agreement sentence on the three pages, each named; a host other than the app's; ASCII; a link that does not show was refused or did not reach the container; `config/deploy.yml`.

**Implements:** FR-1, FR-3 | **Satisfies:** AC-1.8
**Depends on:** Wave 1
**Wave:** 2

Commit: `docs(417): the two settings for an operator`.

## Wave 3: Documents and the phone

### Task T5: Behaviour documents

**Files:** Modify: `docs/behavior/about-and-self-hosting.md`, `docs/behavior/access.md`, `docs/behavior/games-and-joining.md`, `docs/design-system.md`

**Interfaces:**
- Consumes: the behaviour built in T1 to T3.
- Produces: a heading `## The operator's privacy policy and terms` in `about-and-self-hosting.md` holding the spec's lasting rules as present-tense facts with their reasons (the validation, why a refused value is silent, the footer's rule, where the sentence shows, the table of every way in, what is recorded: nothing, shells). The footer bullet there keeps that the layout draws the footer unconditionally, and says the "About this instance" link is unconditional and first, with only the row under it depending on settings. The bullet "The operator sets four optional variables" gains a pointer to the new heading, since the Operator section shows two more. One pointer sentence each in `access.md` ("Accounts and signing in") and `games-and-joining.md` ("Joining a game"). The Footer row of `design-system.md` says what the footer holds.

**Test cases:**
- `doc pointers` — `spec/docs/doc_pointers_spec.rb`, `design_system_spec.rb` and `retired_specs_spec.rb` pass.

**Implements:** FR-2, FR-3 | **Satisfies:** AC-1.3
**Depends on:** Wave 2
**Wave:** 3

Commit: `docs(417): the rules for the policy links`.

### Task T6: Fit on a phone, and pictures

**Files:** Create: `spec/system/policy_links_screens_spec.rb`, `spec/system/policy_links_media_spec.rb`

**Interfaces:**
- Consumes: the pages from T2 and T3; `with_env`, `with_viewport`, `media`.
- Produces: nothing later tasks use.

**Test cases:**
- Pages are reached with `Game.start!(host: host_account, power: ...)` in a browser that is not signed in (a browser holding a seat is sent away from `/join/:code`), and the link page with `SignInLink.issue!`.
- `fits at 320 and 360` — Given both set, then on `/sign-in`, the link page, `/join/:code` and `/about`: no sideways scroll; each footer link and each new About row at least 44 by 44; the two footer rows at least 8px apart (`second.top - first.bottom >= 8`).
- `media` (tagged `media: true`) — screenshots `sign-in`, `sign-in-link`, `pick-a-power`, `about` with both set.

**Implements:** FR-2 | **Satisfies:** AC-2.9
**Depends on:** Wave 2
**Wave:** 3

Commit: `test(417): the policy links fit a phone`.

## Wave 4: Integration Verification

**Implements:** All FRs | **Satisfies:** All ACs
**Depends on:** All earlier waves
**Wave:** 4

- Run the new specs, `footer_spec`, `about_spec`, `about_screens_spec`, `sign_in_screens_spec`, `sign_in_link_spec`, `joining_spec`, `deploy_config_spec`, `native_header_spec`, `spec/styles/words_spec.rb`, the secrecy and passkey-offer request specs and `spec/docs`, then rubocop.
- Take the real-code phone pictures (`MEDIA=1`) and send their paths to the coordinator before the implementation review.
- After the review is clean: fold is done in T5, delete `docs/specs/417-policy-links/`, push, open the draft pull request (it lists that the guide needs no change, since it films with neither set), publish media with `bin/pr-media --only spec/system/policy_links_media_spec.rb <number>`, and let CI run the whole suite. The description also says that the comment over the footer's rules in `layout.css` still speaks of one link, left because no stylesheet file changes.
