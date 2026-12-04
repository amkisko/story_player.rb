# Specs

Run the suite with `make test` or a single file with `bundle exec rspec spec/runner_spec.rb`.
Install the matching Playwright CLI and Chromium with `make browser-install`.
See [Development](../README.md#development) for the Appraisal bundles.

On Rubies with Polyrun, run `POLYRUN_COVERAGE=1 make test-polyrun` to write merged coverage to `coverage/`.

- Use temporary directories for recordings, notes, and subprocess fixtures.
- Use a fake page for recording and runner behavior that does not require Chromium.
- Use real Chromium for navigation, bindings, and annotation targeting. Keep fixture pages local and use synthetic data.
- Keep the minimal-bundle spec and `make package` passing without installing any optional dependencies into the test consumer's bundle.
