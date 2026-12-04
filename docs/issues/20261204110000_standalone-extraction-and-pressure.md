# Standalone extraction and pressure trials

## Participants

- Requesting operator (display name unavailable).

## Decisions

- Keep runtime dependencies empty. The standalone Gemfile is for exercising the optional adapters. Keep the existing authorship and non-publishing gemspec until the rights holder approves a license and distribution.
- Judge correctness before security boundary checks, resource use and code size. Use synthetic page data only. No package or source was published.

## Effects

- Failure reporting no longer replaces an original exception when the recording directory is unavailable. A missing or empty screenshot is not recorded as a frame. A corrupted manifest does not hide intact recordings. `History.open` encodes file URL delimiters. Browser errors are preserved when the consumer has not loaded Playwright. Focused examples failed before the corresponding changes and passed afterward.
- The browser bridge accepted trusted top-level messages and refused other origins, nested frames and messages after close in the boundary test. Playlists deliberately run local commands. Live capture is unchanged: notes, screenshots and review files stay local, and operators can disable live captures with `DEMO_STAGE_HISTORY=0`.
- A real Chromium scenario exercised Capybara with no Rails server or web server gem. An install smoke tested an actual `.gem` in a temporary gem home on Ruby 3.2.3, 3.3.14, 3.4.13 and 4.0.10. The compressed gem measured 36,864 bytes against the 49,152-byte CI limit; the original sample was 35,840 bytes. Build timing is recorded separately.
- `bundle exec rspec --options /dev/null spec` ran 31 examples with no failures on Ruby 4.0.10 and Chromium, with `PLAYWRIGHT_CLI` set to the matching Playwright 1.65.1 executable. One prior run caught a spec checking synchronously for a pin rendered after the save acknowledgement; the spec now waits for the named pin. `ruby bin/check-package` passed on all four listed Rubies. `bundle-audit check` found no advisories in the local database for the resolved test bundle.

### Pressure trials

- Probe: `ruby -Ilib benchmark/pressure.rb --self-test` distinguished stage p95s of 19, 38, 57 and 76 microseconds from the synthetic 100 ms aggregate. The load command was `/usr/bin/time -l ruby -I<variant-lib> benchmark/pressure.rb <load>`, using Ruby 4.0.7 on macOS arm64 with fresh temporary directories. The Dec 4, 2026 run used three alternating samples per build at each load. Each item contributes one note and one 12-frame synthetic recording; each probe opens history and reads notes 12 times. RSS is process lifetime, not stage RSS. CPU-seconds are a resource proxy, not an energy measurement. Network and browser rendering are outside this local-file probe.
- Reliability pass: at 300 items the first post-fix sample set showed CPU median 995 ms versus 939 ms in the initial run. The correctness fixes stay; the sample was not paired, so it does not establish a CPU regression from those changes.
- Note-read pass: write JSON-compatible YAML front matter and preserve the legacy YAML reader. At 300 the first post-change note-list p95 median was 9.42 ms versus 14.15 ms before this change. A legacy note fixture and the real browser annotation specs still read older files.
- Storage pass: share manifest serialization between the portable player and JSON manifest. At 300, median archive bytes went from 3,006,241 to 2,904,539 in adjacent trials. Both outputs are exercised by the offline playback and manifest tests.
- Archive-read pass: enumerate recording directories at one level and keep the final timestamp-and-ID ordering. The final paired 300-item run had a history p95 median of 25.49 ms versus 25.53 ms on the original. Do not claim a material history speedup at that load.
- Render pass: stream history rows instead of joining them. In alternating 300-item runs it increased median history p95 from 19.36 ms to 21.85 ms and peak RSS from roughly 31.18 MB to 31.51 MB. Rolled back.
- Raised-load proof: at 900 items, the first paired run overlapped browser tests. In the repeat without browser tests, median results were 111.78 to 56.08 ms note-list p95, 74,792,960 to 39,813,120 bytes peak RSS, 9,010,724 to 8,711,923 bytes stored, and 3,583 to 3,365 ms CPU. The repeat's note-list p95 samples were 64.90, 111.78 and 131.38 ms before, and 140.88, 56.08 and 43.20 ms after. Latency was noisy. Use this evidence as a first pressure pass, not an accepted ten-cycle ceiling ratchet. No performance ceilings were written.

## Next

- Review the standalone package and choose license and distribution ownership. Keep the push guard until that decision.
- Repeat the load ladder on an idle host before setting a performance gate. Run headed visual review for narrow, keyboard and empty/error surfaces before a public release.

## Source

- `benchmark/pressure.rb`, `usr/scripts/check-package.rb` (formerly `bin/check-package`), `spec/`
