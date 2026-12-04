# Cross-stack demo and review tools

## Participants

- Requesting operator (display name unavailable).

## Decisions

- Compare public, noncommercial project tools with an upstream MIT code license, or CC BY materials if applicable. Compare only the documented open tool, not a paid or hosted commercial product. License evidence applies to the cited project code, not to all dependencies, fonts, or generated artifacts. No CC BY material is needed for these comparisons.
- Treat the application runtime, the test runner, and the reviewer as separate roles. The application can run in any stack. Interactive Story Player sessions need a Ruby driver that owns a Playwright page. Offline review needs labeled images and a Ruby assembly step, but the viewer does not need the application or its test runner.

## Effects

### Observations

- WebdriverIO and DevTools (JavaScript and Node.js): [WebdriverIO is hosted by the OpenJS Foundation](https://openjsf.org/projects); the [runner](https://raw.githubusercontent.com/webdriverio/webdriverio/main/LICENSE) and [DevTools](https://raw.githubusercontent.com/webdriverio/devtools/main/LICENSE) are MIT-licensed. In [debug mode](https://webdriver.io/docs/session/debug.md), a separate process can inspect and resume a worker paused on `browser.debug()` or a failed test. The [local trace viewer](https://webdriver.io/docs/devtools/trace-player.md) steps through captured actions and reconstructs their DOM states without resuming the test. Its action-derived result can miss a failed assertion that the trace did not record.
- Histoire (JavaScript and Vite): the [upstream README](https://raw.githubusercontent.com/histoire-dev/histoire/main/README.md) defines stories and variants for isolated component playgrounds. The [license is MIT](https://raw.githubusercontent.com/histoire-dev/histoire/main/LICENSE). Its [development comments](https://histoire.dev/guide/ui-comments) attach to a variant and can retain an element selector and screenshot in local files. A static Histoire build does not read those files. Story Player uses a test-driven application journey as its review unit.
- Wallaby (Elixir): the [upstream README](https://raw.githubusercontent.com/elixir-wallaby/wallaby/main/README.md) describes concurrent browser tests, explicit screenshots, and screenshots on failure. The [license is MIT](https://raw.githubusercontent.com/elixir-wallaby/wallaby/main/LICENSE.md). Wallaby owns the browser and assertions in this workflow. Its PNG files suit the offline assembly boundary; that does not make a Wallaby session a Playwright page that Story Player can pause.
- Terminalizer (JavaScript and Node.js): the [upstream README](https://raw.githubusercontent.com/faressoft/terminalizer/master/README.md) shows a local terminal recording saved as editable YAML, terminal playback with timing options, and GIF export. The [license is MIT](https://raw.githubusercontent.com/faressoft/terminalizer/master/LICENSE). The local CLI is in scope. Its frames capture terminal activity; Story Player's offline PNG frames show selected checkpoints and do not replay terminal activity.
- termshot (Rust, `momiji-rs/termshot`): the [upstream README](https://raw.githubusercontent.com/momiji-rs/termshot/main/README.md) describes rendering the final terminal screen from a PTY log or cast to PNG and exporting text or JSON. The [project license is MIT](https://raw.githubusercontent.com/momiji-rs/termshot/main/LICENSE); vendored fonts and code retain the separate terms listed in the README. A runner could render several selected terminal states and use the PNGs as Story Player checkpoints. This comparison does not imply a built-in cast importer.

### Analysis

- Keep three review actions distinct: continue a live test, seek within a finished recording, and add an observation to a checkpoint. Preserve the runner's verdict separately from whatever a viewer can infer from captured images or actions.
- Test and demo: use one named journey for an unattended regression test and a separate, opt-in live walkthrough. A reviewer can inspect intermediate states and add notes. Keep the unattended run as the regression gate because manual edits during a live run can change the verdict.
- Demo and defect evidence: keep named checkpoints and a run outcome for an acceptance review. Share the offline recording when reviewers cannot run the application. This records what the runner saw, not a reversible snapshot of the application's data or a full reproduction of the failure.
- Review and onboarding: use a playlist for representative tasks, such as a browser flow or a CLI workflow rendered to images. Use real browser steps when reviewers need to exercise controls and inspect accessible names. Use offline frames for ordered screenshots; they cannot establish keyboard or screen-reader behavior.
- Non-browser examples: archive a desktop application's before-and-after views or a command-line report rendered to images. A headless API test could generate a synthetic dashboard view for offline review, but that image would be evidence about the view, not evidence that the underlying API assertions passed.
- A component catalogue, a terminal emulator, and a production session recorder solve different problems. A component playground does not need an end-to-end journey. A full-screen terminal application needs terminal state, timing, and input rather than only PNG checkpoints. Do not expand Story Player into any of these without a specific consumer that needs the added contract.

### Local verification

- The installed `story-player run` forwarded a synthetic PNG through shell, Node.js, Elixir, and a compiled Rust executable. The documented offline assembler then copied the PNG into two named checkpoints for each case. The wrapper also preserved a child exit status of 23. This establishes process and file compatibility, not integration with ExUnit or Cargo test hooks.
- The documented Ruby Playwright script recorded two named checkpoints from Chromium against a local Node.js HTTP application. This fixture used no Rails or JavaScript test framework.

## Next

- Ask one consuming project to use the same test for an unattended result and a live acceptance review. Check that the selected checkpoints are useful in both runs and that restoring a checkpoint does not imply undoing application writes.
- Try offline assembly with a consuming team's existing screenshot-producing runner before defining a native SDK or an interchange format. Compare who owns the test outcome, the labels, and failure artifacts in that workflow.

## Source

- Primary license and feature sources are linked beside each observation. The upstream tools were compared through their published documentation, not installed or benchmarked.
- [Host integration guide](../host-integration.md) and [standalone extraction record](../issues/20261204110000_standalone-extraction-and-pressure.md).
- [RubyGems specification reference](https://guides.rubygems.org/specification-reference/) for deterministic metadata, file lists, executables, and license requirements.
