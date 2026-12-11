# Release checklist

Canonical repository: [hilmimuktitama/herdr-jira-peek](https://github.com/hilmimuktitama/herdr-jira-peek).
Plugin ID: `jira-peek`.

The repository became public on 2026-09-07. Version `0.2.0` was published on
2026-09-08 as the first versioned release; `0.1.0` was the development baseline.
The latest release is `0.5.0`, published on 2026-12-11. This project has no
publish automation.

## Before making the repository public

- [x] Record maintainer confirmation of authority to publish, including
  employer, contributor, and third-party permissions.
- [x] Include the MIT license, contribution terms, security policy, and Code of
  Conduct. GitHub private vulnerability reporting is enabled. The maintainer
  approved publishing [hilmimukti@gmail.com](mailto:hilmimukti@gmail.com) for
  conduct reports and as an alternative security-reporting contact.
- [x] Document local pane capture, retained issue keys, cache behavior, and
  interrupted-process cleanup limits in [SECURITY.md](SECURITY.md).
- [x] Add upstream setup, permission, privacy, and terms references in
  [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- [x] Review the tree and Git history selected for publication for secrets,
  private tenant details, issue content, and generated state. The documentation
  cleanup was published as `5cebf44`; scan scope is recorded below.
- [x] Set the GitHub description and the `herdr-plugin`, `jira`, and `terminal`
  topics; verified on 2026-09-07 while the repository remained private.
- [x] Make the repository public and remove the private-access note from README.
  Anonymous GitHub API access confirmed public visibility and the expected
  `main` commit; the anonymously fetched root manifest matched the checkout.
  Installation itself was not rerun.
- [ ] Confirm marketplace discovery after publication. Herdr indexes public
  repositories with the `herdr-plugin` topic and a valid manifest on the default
  branch; listing is automatic and is not an endorsement. See the
  [marketplace documentation](https://herdr.dev/docs/marketplace/).
  Eligibility is confirmed: the repository is public, has the topic and root
  manifest, and is neither a fork nor archived. It was absent from the published
  index generated at `2026-09-07T13:31:08.853Z`; listing awaits a later refresh.

## Maintainer follow-up

- [ ] Confirm the applicable dependency terms and organizational permissions
  for the intended distribution; the recorded authority to publish and upstream
  links are not an independent verification of each agreement.
- [ ] Confirm the reporting inbox receives private security and conduct reports;
  delivery has not been independently tested.

## Version 0.5.0 release validation — 2026-12-11

- [x] Build the Rust bridge from a clean source archive and verify the stripped
  release binary. Pass the manifest, documentation, and TUI upgrade checks.
- [x] Pass Clippy, Rust tests, ShellCheck, and the full offline runtime suite,
  including both real-fzf layouts. Replay the ordered-list and Unicode prefix
  failures in Tear and confirm both pass with the fixes.
- [x] Scan the candidate tree and release history with Gitleaks 8.30.1. The
  scans found no leaks.
- [x] Verify Linux and macOS CI on
  `247d6c75d60023ae6db48b1a0259ff9e58494a35` in
  [run 48772446003](https://github.com/hilmimuktitama/herdr-jira-peek/actions/runs/48772446003).
  Confirm Herdr 0.9.1 installs that GitHub revision into an isolated directory
  and builds `jira-peek-tui 0.5.0`.
- [x] Publish [v0.5.0](https://github.com/hilmimuktitama/herdr-jira-peek/releases/tag/v0.5.0)
  from that commit and pin the README install command to its full SHA.

## Version 0.4.3 release validation — 2026-09-26

- [x] Review the optional native decoration worker, owner and terminal identity
  checks, lease cleanup, picker status, native patch, and publication contents.
  Fix lost status notifications during fzf startup or failed socket posts; the
  regression test rejects a temporary copy with the lost-update bug restored.
  Correct obsolete graphics documentation and include the upstream patch license.
- [x] Pass the full local offline runtime suite with no skips, including both
  real fzf/less/Expect layouts, multi-pane behavior, and authentication lifecycle.
  Pass ShellCheck 0.11.0, shell/Python syntax, manifest checks, local documentation
  links, and `git diff --check`. Socket and PTY tests required local access outside
  the sandbox. No live Jira account or existing Herdr session was used.
- [x] Pass eight socket tests, twelve worker tests, two subprocess/socket
  integration tests, the highlight UI checks, and the isolated native ANSI
  rendering regression. Five native Rust renderer tests passed using the existing
  patched test build; the manual benchmark was not rerun. Confirm the patch applies
  to the clean pinned upstream revision. Earlier native verification is recorded
  separately in [native/VERIFICATION.md](native/VERIFICATION.md).
- [x] Review and scan the prospective public tree, staged changes, and release
  commit with Gitleaks 8.30.1; no leaks found. No screenshots, binaries, or runtime
  state were added.
- [x] Verify Linux and macOS CI on release commit
  `53239981368a52f3c01f27e56161201c8c194abc`; both jobs passed on their first
  attempt in [run 36236365759](https://github.com/hilmimuktitama/herdr-jira-peek/actions/runs/36236365759).
- [x] Publish [v0.4.3](https://github.com/hilmimuktitama/herdr-jira-peek/releases/tag/v0.4.3)
  from that commit and pin README installation to its full SHA with `--ref`.
  The subsequent documentation commit records publication; it changes no runtime code.

Source highlighting is off by default and requires Python 3.9+ plus the separate
Herdr 0.9.1 native patch. Updating only the plugin does not upgrade the running
Herdr server. Existing configuration remains compatible; close and reopen Peek
after updating. Source-pane flicker during split creation remains a host-level
limitation outside this patch.

## Version 0.4.2 release validation — 2026-09-25

- [x] Independently review the agent-pane scan path, Herdr compatibility, and
  regression coverage. Strengthen visible-source assertions and qualify the
  documentation to panes Herdr recognizes as agents.
- [x] Pass the full local offline runtime suite, including real fzf/less/Expect
  terminal tests, plus shell syntax, manifest validation, ShellCheck 0.11.0,
  and `git diff --check`. No live Jira account was accessed.
- [x] Review the public diff and scan the prospective tree, staged changes,
  and release commit with Gitleaks 8.30.1; no leaks found. No screenshots or
  runtime data files were added.
- [x] Verify Linux and macOS CI on release commit
  `4bf4b69f56ff1c0a40cc3198f7b187d3f3de08cf` in
  [run 36095382206](https://github.com/hilmimuktitama/herdr-jira-peek/actions/runs/36095382206).
  Linux passed first try. The first macOS attempt failed after the affected
  scan tests passed, while initializing an unrelated cached-URL check; its
  rerun passed the full suite and ShellCheck on the same commit.
- [x] Publish [v0.4.2](https://github.com/hilmimuktitama/herdr-jira-peek/releases/tag/v0.4.2)
  from that commit and pin README installation to its full SHA with `--ref`.
  The subsequent documentation commit records publication; it changes no runtime code.

The passive scan prevents recent-history reads from moving Herdr-recognized
agent panes. Older keys may need to be brought into view before rescanning.
Herdr may still repaint the source terminal while creating the viewer split.

## Version 0.4.1 release validation — 2026-09-23

- [x] Independently review preview reflow, bounded Unicode rendering, opening
  feedback cleanup, source-pane isolation, test assertions, and documentation.
  Strengthen filter and scroll preservation checks found during final review.
- [x] Pass all 221 local runtime checks with no skips, including real fzf/less/
  Expect tests for both layouts. Verify that temporary test copies with an
  injected query reset or scroll reset fail at the corresponding assertion.
  Automated checks use fictional data and do not access a live Jira account.
- [x] Pass shell syntax, manifest validation, ShellCheck 0.11.0, and local
  documentation link checks.
- [x] Review the public diff and scan the prospective tree and release commit
  with Gitleaks 8.30.1; no leaks found. No screenshots or runtime data files
  were added.
- [x] Verify Linux and macOS CI on release commit
  `431e6d093e19214e9b2a6e9524778890a89e0e8f`: both jobs passed on their first run in
  [run 35789616306](https://github.com/hilmimuktitama/herdr-jira-peek/actions/runs/35789616306).
- [x] Publish [v0.4.1](https://github.com/hilmimuktitama/herdr-jira-peek/releases/tag/v0.4.1)
  from that commit and pin README installation to its full SHA with `--ref`.
  The subsequent documentation commit records publication; it changes no runtime code.

Initial source-terminal flicker during split creation remains unresolved.
The startup redraw workaround for initial clipping remains in place. Existing
configuration stays compatible; close and reopen viewers after updating.

## Version 0.4.0 release validation — 2026-09-23

- [x] Review configurable picker, preview, and reader fields, typed custom
  values, labels, terminal-native styling, and the offline save/cancel flow.
  Independent reviews covered runtime, configuration, and documentation.
- [x] Document AI-assisted configuration, preservation of connection settings,
  and the need to avoid concurrent edits by other configuration writers.
- [x] Pass local shell syntax, manifest validation, ShellCheck 0.11.0, and the
  full runtime suite, including real fzf/less/Expect tests for both layouts.
  Coverage includes both backends, request projections, cache compatibility,
  comment suppression, stale viewers, and customizer cancellation and changes
  to the configuration during editing. No live Jira account was accessed.
- [x] Review the prospective public tree and release commit with Gitleaks 8.30.1;
  no leaks found.
  Visually review the four changed or new screenshots, all produced from the
  isolated fictional fixtures. All nine PNGs have only image chunks, with no
  embedded metadata or trailing data.
- [x] Verify Linux and macOS CI on release commit
  `b494dab4876b95f21b089ed7c04e8e7890edadb1`: both jobs passed on their first
  attempt in [run 35766489529](https://github.com/hilmimuktitama/herdr-jira-peek/actions/runs/35766489529).
- [x] Publish [v0.4.0](https://github.com/hilmimuktitama/herdr-jira-peek/releases/tag/v0.4.0)
  from that commit and pin README installation to its full SHA with `--ref`.
  The subsequent documentation commit records publication; it changes no runtime code.

Existing configurations retain their default fields. Close and reopen viewers
after updating or changing configuration. The historical intermittent macOS
PTY timing limitation remains undiagnosed; passing tests do not establish a fix.

## Version 0.3.0 release validation — 2026-09-19

- [x] Retain TWG as the compatible default and add explicit Jira Cloud REST
  authentication through a private external netrc file, with shared viewer
  behavior and no automatic backend fallback.
- [x] Review setup cancellation/failure, backend and account switching,
  credential rotation, stale workers, cache clearing, and observed auth rejection.
  Use fictional fixtures only; no live Jira account was accessed.
- [x] Pass local shell syntax, manifest contract, ShellCheck 0.11.0, and the full
  runtime suite with real fzf/less/Expect coverage for both picker layouts.
  Final review fixes for configs without a terminal newline and missing REST
  summaries also passed their targeted setup and rendering parity regressions.
- [x] Review the prospective public tree and release commit with Gitleaks
  8.30.1. No leaks were found, and no screenshots or runtime data were added.
- [x] Verify Linux and macOS CI on release commit
  `fe7be99d133a3497a46d9ae5d0ca61969e58581f`: both jobs passed in
  [run 35436323467](https://github.com/hilmimuktitama/herdr-jira-peek/actions/runs/35436323467).
  The first macOS attempt timed out at `rescan-resize-while-gated` in the
  bottom-layout PTY test. The failed job passed on one retry of the same commit.
- [x] Publish [v0.3.0](https://github.com/hilmimuktitama/herdr-jira-peek/releases/tag/v0.3.0)
  from that commit and pin README installation to its full SHA with `--ref`.
  The subsequent documentation commit records publication; it changes no runtime code.

Close existing viewers before updating or changing authentication. Existing TWG
configuration remains compatible. With a positive cache TTL, remote revocation
is detected on a subsequent request; clear the cache for immediate local removal.
The historical intermittent macOS PTY timing limitation remains undiagnosed;
this release's passing run does not establish a fix.

## Version 0.2.5 release validation — 2026-09-13

- [x] Clear the whole filter with Ctrl-U from any cursor position, keep an empty
  picker open, and prioritize the clear shortcut in narrow panes. Document
  filter editing in F1 Help and retain PgUp/PgDn preview scrolling.
- [x] Stop filtered issue navigation at both boundaries. Verify clearing,
  replacement queries, and navigation in real fzf PTYs for both layouts.
- [x] Synchronize new plugin pane geometry without moving the split divider.
  Offline rendered-frame checks reproduced the clipped filter on Herdr 0.9.0
  and confirmed the fix across repeated openings and short panes. Herdr 0.8.2
  compatibility checks also passed. No existing user panes were used.
- [x] Pass local shell syntax, manifest contract, ShellCheck 0.11.0, and the full
  runtime suite with real fzf/less/Expect PTY coverage. The final fixture uses
  unique replacement queries to avoid ambiguous prefix matches.
- [x] Review the release diff for private data. Gitleaks 8.30.1 found no leaks
  in the prospective release tree and release commit. No screenshots or runtime
  data were added; regression fixtures contain fictional issue data only.
- [x] Verify Linux and macOS CI on release commit
  `a51df695ca57917ea1bb7802c613de64b7394a4b`: both jobs passed in
  [run 34764643748](https://github.com/hilmimuktitama/herdr-jira-peek/actions/runs/34764643748).
- [x] Publish [v0.2.5](https://github.com/hilmimuktitama/herdr-jira-peek/releases/tag/v0.2.5)
  from that commit and pin README installation to its full SHA with `--ref`.
  The subsequent documentation commit records publication; it changes no runtime code.

Cmd-A query selection and the previously reported source-terminal opening
flicker remain outside this patch. Existing configuration remains compatible;
close and reopen viewers after updating.

## Version 0.2.4 release validation — 2026-09-10

- [x] Run live-picker rescans in a dedicated worker, preserve scans across
  resizing, ignore repeated requests while busy, and retain the intentional
  opening notification. Keep unchanged snapshots from restarting previews.
- [x] Validate scrollback keys in one pass. A local fictional sample with 4,002
  key occurrences took about 12.1 seconds before the change and 0.12 seconds
  after it. These are scan-helper measurements, not live Jira timings.
- [x] Pass local shell syntax, manifest contract, ShellCheck 0.11.0, and the
  complete runtime suite with real fzf/less/Expect PTY coverage on retry.
  One local macOS rapid-resize check timed out; its cause remains undiagnosed,
  and the passing retry does not establish a fix.
- [x] Review the release diff for private data. Gitleaks 8.30.1 found no leaks
  in the prospective tree or release commit. No screenshots or runtime data
  were added; regression fixtures contain fictional issue data only.
- [x] Verify Linux and macOS CI on release commit
  `caef80029507a15096357cf258f4c64917e107b6`: both jobs passed in
  [run 34454111594](https://github.com/hilmimuktitama/herdr-jira-peek/actions/runs/34454111594).
- [x] Publish [v0.2.4](https://github.com/hilmimuktitama/herdr-jira-peek/releases/tag/v0.2.4)
  from that commit and pin README installation to its full SHA with `--ref`.
  The subsequent documentation commit records publication; it changes no runtime code.

The source-terminal flicker reported when opening a Herdr split remains
unresolved. This release does not claim a fix, and no live Jira account or
existing user Herdr pane was used for validation.

## Version 0.2.3 release validation — 2026-09-08

- [x] Keep the picker responsive during continuous pane resizing and restore
  the preview when space returns. Real terminal tests cover both layouts,
  shrinking to 1×1, a burst of 180 resizes, and Esc in a small pane during a scan.
- [x] Default to bottom alignment, with the newest issue and filter near the
  source terminal's current output. Preserve the original layout through
  `PICKER_LAYOUT='top'`; validate both choices in runtime and doctor.
- [x] Pass local shell syntax, manifest contract, ShellCheck 0.11.0, and the
  complete runtime suite, including real fzf/less/Expect PTY coverage.
- [x] Review the publication diff and new screenshots for private data.
  Gitleaks 8.30.1 found no leaks in the prospective release tree. All eight PNGs
  contain only image chunks, with no extra metadata or trailing data. The three
  new screenshots use isolated fictional fixtures and were visually reviewed.
- [x] Verify Linux and macOS CI on release commit
  `3b103d3226bffad78ebefae2767a232dc414a04a`: both jobs passed in
  [run 34236555328](https://github.com/hilmimuktitama/herdr-jira-peek/actions/runs/34236555328).
- [x] Publish [v0.2.3](https://github.com/hilmimuktitama/herdr-jira-peek/releases/tag/v0.2.3)
  from that commit and pin README installation to its full SHA with `--ref`.
  The subsequent documentation commit records publication; it changes no runtime code.

## Version 0.2.2 release validation — 2026-09-08

- [x] Remove full runtime initialization and cache sweeps from navigation and
  shortcut callbacks; use the native fzf counter and POSIX callback shell.
- [x] Initialize cached previews once and sweep expired cache files in one
  pass, preserving nested files, symlinks, and zero-TTL behavior.
- [x] Add expiring browser/clipboard feedback, promote Ctrl-G Rescan in the
  quick guide, and start short issues at the top of the full-screen reader.
- [x] Pass local shell syntax, manifest contract, ShellCheck 0.11.0, and the
  complete runtime suite, including real fzf/less/Expect PTY coverage.
- [x] Measure synthetic 100-ticket helper medians of about 13 ms for selection
  (previously 400 ms) and 122 ms for cached previews (previously 801 ms).
  The terminal arrow/filter burst improved from 947 ms to about 200–270 ms.
  These are local fixture measurements, not live Jira or concurrent-agent tests.
- [x] Verify Linux and macOS CI on release commit
  `ffc3e13517bf3e9d9ebbd451c4abbcf89c8f03f7`: both jobs passed in
  [run 34231248783](https://github.com/hilmimuktitama/herdr-jira-peek/actions/runs/34231248783).
- [x] Publish [v0.2.2](https://github.com/hilmimuktitama/herdr-jira-peek/releases/tag/v0.2.2)
  from that commit and pin README installation to its full SHA with `--ref`.
  The subsequent documentation commit records publication; it changes no runtime code.

## Version 0.2.1 release validation — 2026-09-08

- [x] Keep all detected keys searchable while limiting automatic metadata
  loading, with regression coverage for an older key in a 105-key pane.
- [x] Add quiet opening feedback and immediate rescan progress, with real
  terminal coverage for responsive help, rapid rescans, and cancellation.
- [x] Pass local shell syntax, manifest contract, ShellCheck 0.11.0, and the
  complete runtime suite, including real fzf/less/Expect PTY coverage.
- [x] Verify Linux and macOS CI on release commit
  `eed721c57ee6330b4ee84086bc631c39e5f462fb`: both jobs passed in
  [run 34222136518](https://github.com/hilmimuktitama/herdr-jira-peek/actions/runs/34222136518).
- [x] Publish [v0.2.1](https://github.com/hilmimuktitama/herdr-jira-peek/releases/tag/v0.2.1)
  from that commit and pin README installation to its full SHA with `--ref`.
  The subsequent documentation commit records publication; it changes no runtime code.

Regression fixtures use simulated Jira and Herdr services and fictional issue
content. Existing configuration remains compatible; close and reopen viewers
after updating. The historical intermittent macOS PTY paging timeout recorded
below remains an undiagnosed limitation.

## Version 0.2.0 release validation — 2026-09-08

- [x] Set the manifest version and changelog to `0.2.0`, including independent
  viewers per source terminal, source-scoped selection, and upgrade handling.
- [x] Pass local shell syntax, manifest contract, and ShellCheck 0.11.0 checks.
- [x] Pass the full runtime suite, including real fzf/less/Expect PTY coverage
  and the new multi-pane lifecycle, ownership, movement, failure, concurrency,
  and legacy-upgrade regressions. Expect required execution outside the local
  sandbox to create its PTY; the sandboxed attempt could not run that check.
- [x] Explicitly retain the historical intermittent macOS PTY paging timeout
  as an undiagnosed limitation. This run passed; it does not establish a fix.
- [x] Verify Linux and macOS CI on release commit
  `952fd6eba081810d79268bed5ec5fa46f32d2a1d`: both jobs passed in
  [run 34179987128](https://github.com/hilmimuktitama/herdr-jira-peek/actions/runs/34179987128).
- [x] Publish [v0.2.0](https://github.com/hilmimuktitama/herdr-jira-peek/releases/tag/v0.2.0)
  from that commit and pin README installation to its full SHA with `--ref`.
  The subsequent documentation commit records publication; it changes no runtime code.

No live Jira site or existing user Herdr panes were used for this release's
validation. Lifecycle tests use simulated Herdr responses and fictional keys.

## Review evidence — 2026-09-07

- Prepublication baseline CI: both `shell (ubuntu-latest)` and `shell (macos-latest)`
  passed for `829e3c01c2a5d8c85c66212e262f9bca2c6b5d34` in
  [run 34082990613](https://github.com/hilmimuktitama/herdr-jira-peek/actions/runs/34082990613).
  This is evidence for that commit, not for later edits.
- Gitleaks 8.30.1 found no leaks in the publication working files or Git history
  through `5cebf44` (seven commits, using `--all --reflog`). Manual review of historical
  filenames and URL hosts found no confirmed private configuration or real
  Jira tenant URLs. Scanner results are supporting evidence, not a guarantee.
- All five screenshots were visually reviewed: they use fictional issue data
  and example identities. The reader uses `jira.example.test`. PNG inspection
  found only image chunks, with no extra metadata or trailing data. Relative
  Markdown file targets resolved.
- Public-release documentation was reviewed against the source and official
  dependency documentation. Functional testing was excluded from this review.

## Historical validation — 2026-09-07

- The earlier preparation record reports passing local runtime, PTY, privacy,
  cross-session, shell syntax, static manifest, and ShellCheck 0.11.0 checks.
  Both CI platforms passed for `552fd2a` in
  [run 34079614103](https://github.com/hilmimuktitama/herdr-jira-peek/actions/runs/34079614103).
- The macOS PTY paging check intermittently timed out. The run for `bce0234`
  passed on retry, and five local PTY runs passed; the cause remained unresolved.
  See [run 34080079774](https://github.com/hilmimuktitama/herdr-jira-peek/actions/runs/34080079774).
  Later successful runs do not establish that the cause was fixed.
- The maintainer confirmed that the installed plugin was tested and works.
  No private site details, issue data, or configuration were collected for that
  record.

Future live smoke checks should use an independent Jira site and permitted
test account. Follow the documented requirements, exercise setup, doctor,
peek, toggle, and refresh with an allowed key, and remove test state afterward.
