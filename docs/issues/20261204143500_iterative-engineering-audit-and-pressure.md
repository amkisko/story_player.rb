# Iterative engineering audit and pressure trials

## Participants

- Requesting operator (session display name unavailable).

## Decisions

- Apply the requested priority order: correctness, security, performance, then code size. Use synthetic fixtures, local file IO, and intercepted browser routes.
- Review Ruby adapters and CLI ingress, browser origins and command lifecycle, recording and note stores, portable output and package build. Keep performance ceilings local to the episode.

## Effects

### Ranked findings before remediation

1. High confidence, medium severity, runner lifecycle. An unavailable live page replaced the original test exception with a fixture error. Preserve the test failure when its report fails.
2. High confidence, medium severity, screenshot persistence. Interrupted capture followed by an empty retry published the partial image as a valid frame. Remove failed captures before retry.
3. High confidence, medium severity, browser lifecycle. With legacy disposal behavior, an inactive player mounted after navigation. A second session could not display its live controls and timed out. Check lifecycle before mounting.
4. High confidence, medium severity, annotation read. One directory with a Markdown extension stopped all notes from opening. Skip the invalid entry.
5. High confidence, medium severity, archive read. Deleting the recording pointed to by the latest marker made both play commands fail despite another intact run. Fall back to the ordered archive.
6. High confidence, low severity, history rendering. A copied recording with a URL delimiter in its directory name appeared in the history and its link failed. Encode the directory name as one URL segment.
7. High confidence, low severity, browser boundary. A configured HTTPS origin with a mixed-case host and explicit default port was refused. Canonicalize the origin, and keep the negative checks for unlisted origins, nested frames, and closed bridges.
8. High confidence, medium severity, archive read. A directory in place of one manifest made the entire recording history unreadable. Skip the invalid entry. Found and replicated during final verification.
9. Measured candidates, local hot paths. One history read for 600 recordings took 32.37 to 34.74 ms p95. One note list took 16.62 to 20.82 ms p95. Every history pass parses the full manifests. Every note pass splits and parses each Markdown file. The recorder reads its static template on each finish.

The source flow runs from the test adapter or CLI through the run controller to the browser bridge and local disk, then to the live overlay or offline pages. The process authorizes browser messages by origin and frame, validates operations, and caps the playback queue. Allowed pages are trusted for the overlay. Playlists are operator-selected local commands. The package check exercises the gem with no adapter dependencies. The release guard is set in the gemspec. No separate service, worker, trained model, physical controller, or native interface is part of this tree. Any application visited by a host test has its own identity and authorization policy.

Screenshots, labels, note bodies and accessibility paths can contain page data. The local artifacts contain titles and timestamps. Annotation drafts persist in the current tab's session storage. A saved synthetic note from a URL with a query and fragment contained only the page path. Browser traffic outside intercepted test fixtures and artifact handling by the host were outside this episode.

### Behavior checks

- `bundle exec rspec spec/reliability_spec.rb spec/artifacts_spec.rb spec/browser_boundary_spec.rb spec/review_spec.rb spec/live_spec.rb` reproduced five failures in Ruby and could not launch Chromium in the macOS workspace sandbox. The same browser launcher ran outside that sandbox. The focused command `bundle exec rspec spec/review_spec.rb:28 spec/live_spec.rb:144` then reproduced the two browser failures. Each corresponding focused test passed after its fix.
- `bundle exec rspec spec/artifacts_spec.rb:15 spec/reliability_spec.rb:80` reproduced the manifest directory failure. The temporary capture directory removal hypothesis passed before any change and was dropped. `bundle exec rspec spec/artifacts_spec.rb spec/reliability_spec.rb` passed all 12 examples after the manifest read fix.
- `make check` passed Ruby syntax checks, 39 test examples across four workers, and installed-package checks on Ruby 4.0.10. `node --check lib/story_player/assets/stage.js` passed. `RBENV_VERSION=3.2.3 make package`, `RBENV_VERSION=3.3.14 make package`, and `RBENV_VERSION=3.4.13 make package` all built, installed, and exercised the gem.
- The new and base gems both measured 38,400 compressed bytes against the 49,152-byte limit using Ruby 4.0.10 on the same host. Single build times were 101 ms and 98 ms, respectively. The size check keeps the publication guard and empty runtime dependency list in scope.
- In Chromium at 320 by 430 CSS pixels and 2x scale, the live player showed the story then the current step, status, and controls. The recovery message wrapped within the control panel with the retry control still focused and available. An open annotation panel covered part of the underlying fixture, and its close button remained visible. Keyboard stepping, recovery after one failure, draft recovery after reload, comment save, and the empty recording state worked. Playwright 1.65.1 simulated the legacy cleanup API. Headed assistive-technology testing and the appearance of the transient loading state remain unverified.

### Pressure measurements

Episode observed from 2026-12-04 14:32 EET on macOS 27.2.1 arm64, Ruby 4.0.10. The checkout had no commits. Sorted relative library paths and their bytes identify the snapshots. Original SHA-256 `0d3fd49977af11a7504caf32b2e74625b3a46d0d4c602e77006173fde3058157`. Verified SHA-256 `9e8edda7e854ce55f4dab12af1ce0542010a931521a6da512ee08ea1d3411896`.

`ruby -Ilib benchmark/pressure.rb --self-test` returned stage p95s of 19, 38, 57, and 76 microseconds with a separate 100.02 ms wall value and 0.02 ms CPU value. The real 150-item harness reported stage p95s of 2.71, 15.79, 0.42, and 4.45 ms at the medians, with 495.00 ms wall and 492.28 ms CPU. The workspace denied `ps`, so the probe dropped its in-process RSS snapshot and the sample wrapper read peak child RSS. Each sample ran a single Ruby process under a fresh Python process.

Run `ruby -I<variant-lib> benchmark/pressure.rb <load>` from the checkout. The sample wrapper executed that command with Python `subprocess.check_output`, parsed the JSON, and used `resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss` for macOS peak RSS in bytes. This is process-lifetime RSS. Each sample used fresh directories, one 12-frame synthetic recording and one comment per item, ten repeating story titles, and 12 full history builds and 12 note lists. Startup and first reads are included. Each variant had three samples and the variant order reversed on the second pass. Storage is the sum of logical file bytes. CPU time is the only energy proxy. Network is outside this local-file probe. An equivalent single-sample command on macOS follows.

```sh
python3 -c 'import json, resource, subprocess, sys
sample = json.loads(subprocess.check_output(sys.argv[1:]))
sample["peak_rss_bytes"] = resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss
print(json.dumps(sample))' ruby -Ilib benchmark/pressure.rb 600
```

The 600-item proposal was the ceiling of 1.15 times the maximum stress sample for each numeric series. There was no prior promoted ceiling. In the field order below the limits were `3400, 39953, 493, 23948, 2395, 2299, 39529677, 6679467`. Apply the limit to every sample in the three-sample set. The 1,200-item measurements are an additional load step.

### Iterations at 600 items

Each behavior change had a failing focused regression before the fix. Each snapshot also ran the same load. A pressure miss did not displace a behavior fix. The optimization trials each changed one hypothesis and used the pre-trial corrected source as their control.

1. Original failure and archived outcome. Retained both after live page resolution failed. Pressure gate record, history.
2. Valid screenshot frames. Removed the interrupted capture before the retry. Pressure gate record, history, save_note, list_notes, wall_ms.
3. Second browser session. Mounted live controls after navigating with legacy handles. Pressure gate pass.
4. Readable notes. Skipped a directory named as a note. Pressure gate record, history, save_note, list_notes, wall_ms, cpu_ms.
5. Playable latest recording. Found the remaining recording through the archive. Pressure gate record, history, save_note, list_notes, wall_ms, cpu_ms.
6. Playable history link. Encoded one copied directory name as one URL segment. Pressure gate record, save_note, wall_ms, cpu_ms.
7. Origin decisions. Accepted the configured origin while three refusals still passed. Pressure gate pass.
8. `record` p95 median 2.75 to 2.64 ms. Read the template once. Discarded the candidate because the p95 shift was inside baseline spread. Pressure gate pass.
9. `history` p95 median 34.42 to 34.70 ms. Parsed frozen JSON. Discarded the candidate after higher p95, CPU and peak RSS. Pressure gate record, history, save_note, list_notes.
10. `list_notes` p95 median 19.95 to 22.24 ms. Removed string copies on note read. Discarded the candidate after higher p95. Pressure gate save_note, list_notes.
11. `record` p95 median 2.47 to 2.53 ms. Split the template once and wrote multiple strings. Discarded the candidate after higher p95 and other stage misses despite lower peak RSS. Pressure gate history, list_notes.
12. `record` p95 median 2.47 to 2.64 ms. Published by renaming the recording directory. Discarded the candidate after higher p95 and several stage misses. Pressure gate record, history, save_note.
13. `history` p95 median 30.51 to 31.23 ms. Accumulated rows in one mutable string. Discarded the candidate after higher history p95, despite lower note-list p95 in the same samples. Pressure gate pass.
14. History URL encoding. Used the standard library's component encoder, removing a separate local variable and a custom character pattern. History p95 median moved from 32.83 to 31.72 ms against the preceding correct encoder. This shift was inside measured variation. The copied directory test passed with spaces, a fragment delimiter, a percent sign, and accented text. Pressure gate pass.
15. Readable recording history. Skipped a directory in place of a manifest. The malformed-recording regression passed and the verified 600-item pressure gate passed.

### Retained result

- At 600 items in the final repeat, original to verified medians were 31.81 to 32.33 ms history p95, 15.80 to 16.84 ms note-list p95, 1,745.50 to 1,803.34 ms CPU, and 32,620,544 to 32,653,312 bytes peak RSS. Both snapshots met the local proposal in this repeat. An earlier paired block showed smaller latency medians after the fixes.
- At 1,200 items, history p95 increased in both paired comparisons. In the final repeat the median was 54.08 to 58.11 ms and note-list p95 was 31.59 to 32.93 ms. CPU was 3,624.27 to 3,633.08 ms. Peak RSS was 39,796,736 to 42,172,416 bytes. The sample ranges overlap.
- A follow-up held the 1,200-recording archive and recording reader constant and alternated the original and updated history writers in one process. Both wrote byte-identical HTML for the generated directory names. Three independent processes produced p95 pairs of 98.15/57.61, 84.85/62.51, and 82.34/94.23 ms, in original/current order. This check did not reproduce a consistent slowdown from URL encoding.
- Kept eight behavior fixes and the standard-library simplification. Six performance candidates were discarded. No performance ceiling was promoted. The 1,200-item evidence leaves larger archives as the place to isolate history rendering and manifest IO if lower latency becomes a requirement.

### Raw samples

Each row lists the variant followed by one sample. Stage p95s are in microseconds, wall and CPU in milliseconds, RSS and storage in bytes. The `final` variant preceded the manifest-directory recovery fix. The `verified` variant includes all retained changes.

```text
variant record history save_note list_notes wall_ms cpu_ms peak_rss_bytes stored_bytes
baseline
original 2708 15788 423 4116 495.0 492.28 30539776 1452690
original 2523 15327 372 4451 490.85 488.21 30375936 1452692
original 3947 19756 696 5092 574.58 545.69 30588928 1452694
stress
original 2956 34626 412 20824 2082.05 1998.67 32784384 5808230
original 2652 32373 390 16622 1995.25 1936.57 34373632 5808232
original 2842 34741 428 17101 1943.79 1912.19 32735232 5808227
correctness
cycle-01 4089 40421 475 21258 2262.97 2054.64 32620544 5808227
cycle-01 2647 35701 407 19178 1938.45 1923.41 32866304 5807624
cycle-01 2547 32143 385 20317 1876.88 1857.77 32604160 5807624
cycle-02 3967 43397 533 40306 2457.79 2290.29 32817152 5808228
cycle-02 2493 33926 378 16684 1929.75 1886.36 33669120 5807623
cycle-02 2580 39062 389 20364 1926.44 1910.09 32489472 5808233
cycle-03 2759 32648 383 23522 1989.34 1952.94 32555008 5807012
cycle-03 3238 32023 442 15347 2034.69 1927.09 33341440 5807620
cycle-03 2644 31939 405 16053 1946.52 1927.8 32784384 5808233
cycle-04 9679 162209 1145 110449 4490.83 2755.82 31752192 5807625
cycle-04 2647 30561 395 15436 1919.54 1907.69 33521664 5807613
cycle-04 3076 39114 475 25113 2236.08 2074.49 32817152 5808226
cycle-05 6434 54134 873 182022 3239.48 2476.91 34226176 5807621
cycle-05 3424 35489 547 20585 2124.34 2070.14 33800192 5807624
cycle-05 3922 30489 489 15491 2119.46 1955.18 33177600 5808235
cycle-06 5630 37254 927 18404 2652.98 2349.62 33439744 5807623
cycle-06 4934 38585 552 22496 2317.68 2111.46 32784384 5807625
cycle-06 2570 35531 391 16261 1910.49 1883.43 34635776 5808233
cycle-07 2713 31977 417 15918 1945.56 1909.0 33636352 5807618
cycle-07 2738 36821 429 18859 2006.99 1975.03 32423936 5807614
cycle-07 2539 32406 372 14975 1861.97 1852.86 32800768 5808227
trials
cycle-07 2586 34418 417 19950 1882.47 1868.87 32555008 5808233
cycle-07 3394 36832 481 19498 2050.79 1966.26 32604160 5808223
cycle-07 2751 32443 410 25975 1962.31 1901.88 32768000 5808237
trial-template 3269 36433 492 17760 2020.66 1932.38 32063488 5808237
trial-template 2531 32355 395 21696 1901.62 1880.61 32079872 5808238
trial-template 2639 35355 380 19580 1919.02 1894.82 32178176 5808236
trial-frozen-json 3262 34696 485 20642 2083.66 2002.23 33390592 5808229
trial-frozen-json 2578 33398 385 16508 1917.25 1881.24 33439744 5808229
trial-frozen-json 4498 45476 508 28697 2297.47 2089.9 33013760 5808232
trial-note-copy 2677 33636 420 16051 1929.87 1887.96 31784960 5808227
trial-note-copy 3165 31403 547 22237 2073.84 1961.89 31932416 5808227
trial-note-copy 2519 36028 373 24392 1921.95 1889.03 31604736 5808230
trials-extra
cycle-07 2470 30511 376 33402 1842.34 1821.91 32587776 5808227
cycle-07 2367 30333 330 19557 1808.82 1800.28 32784384 5808228
cycle-07 2561 33933 382 19777 1882.07 1869.63 34160640 5808225
trial-split-template 2466 38218 349 23132 1893.16 1874.66 31162368 5808237
trial-split-template 2731 34166 423 18289 1887.54 1842.65 31358976 5808231
trial-split-template 2533 54094 373 53435 1915.14 1856.66 31178752 5808233
trial-directory-publish 2612 45958 407 22688 1986.23 1906.63 33701888 5808231
trial-directory-publish 3539 39994 533 20549 2056.16 1974.54 33538048 5808226
trial-directory-publish 2636 40596 416 20394 1885.58 1872.64 35667968 5808231
trial-history-buffer 2552 31060 371 15697 1854.28 1838.42 33046528 5808225
trial-history-buffer 2826 34371 380 16230 1951.26 1874.77 32833536 5808218
trial-history-buffer 3083 31231 435 15634 1977.36 1877.26 32849920 5808236
final-600
original 2321 34716 316 16389 1789.76 1765.26 32440320 5808232
original 2664 33342 366 15105 1878.55 1839.89 34291712 5808233
original 4913 33989 659 39348 2217.49 1973.67 32555008 5808228
cycle-07 2467 32827 352 22111 1883.6 1853.99 32768000 5808233
cycle-07 2650 30735 412 16442 1874.42 1853.13 34308096 5808227
cycle-07 2837 33198 414 17030 1934.62 1883.25 34897920 5808232
final 2599 31888 358 16220 1843.17 1822.34 32653312 5808230
final 2381 29630 325 16263 1790.66 1777.75 32555008 5808232
final 2456 31716 332 17324 1857.18 1823.2 32997376 5808225
final-1200
original 2165 52930 296 31890 3440.36 3397.09 42909696 11615814
original 2485 60566 350 34985 3729.44 3641.99 41877504 11615809
original 2515 58501 344 41049 3673.3 3623.42 42991616 11615816
final 2278 63106 309 53075 3545.57 3492.92 42614784 11615813
final 2277 57896 302 37111 3511.38 3478.06 40632320 11615812
final 2588 71455 346 42654 3762.78 3630.97 43368448 11615804
verified-600
original 2327 34188 312 14655 1757.51 1745.5 32669696 5808232
original 2226 31811 307 16034 1763.77 1751.58 32620544 5808231
original 2315 29539 314 15799 1742.34 1734.69 32374784 5808223
verified 2237 32355 315 15354 1765.78 1751.01 32653312 5808228
verified 2385 30089 321 16838 1813.7 1803.34 32456704 5808231
verified 2304 32325 316 18749 1832.13 1809.56 34340864 5808231
verified-1200
original 2395 53124 329 31590 3569.58 3545.73 39796736 11615811
original 2709 59361 432 33410 3879.43 3776.05 41762816 11615815
original 2496 54080 340 30755 3664.39 3624.27 39485440 11615816
verified 2511 58110 352 33086 3707.38 3633.08 42991616 11615817
verified 2497 59962 326 31067 3638.49 3573.06 39370752 11615825
verified 2554 57706 355 32928 3763.86 3673.06 42172416 11615825
```

Verification ended around 2026-12-04 14:46 EET.

## Source

- `benchmark/pressure.rb`, `spec/reliability_spec.rb`, `spec/artifacts_spec.rb`, `spec/browser_boundary_spec.rb`, `spec/review_spec.rb`, `spec/live_spec.rb`
- `docs/issues/20261204110000_standalone-extraction-and-pressure.md`
