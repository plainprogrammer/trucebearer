# Publishing the site

Every step is required, in this order. Run the commands from `site/`. `README.md`, "Hosting", says what the host must do.

1. **Set the effective date.** In `_data/policies.yml`, set `effective` to the day you publish, written like `January 2, 2030`. The privacy policy and the terms both show this one value. Until the policies are first published it is "not set yet", and a site that says so must not go out. Afterward, set it again each time a policy's words have changed since the last publishing, and leave it alone when they haven't. Commit the change before you build, so that `main` holds what is published.
2. **Run the specs.** `bundle exec rspec` must pass. Nothing else stops a blank `play`, `source` or `contact` from building.
3. **Build.** `bundle exec jekyll build` writes the whole site to `_site/`.
4. **Check the date in what was built.** `grep "Effective date" _site/privacy.html _site/terms.html` must show the same real date twice.
5. **Publish `_site/`** at the root of `trucebearer.app`.
6. **Look at the live site.** Open `/`, `/privacy` and `/terms`, then an address that doesn't exist, which must show the site's own 404 page.
