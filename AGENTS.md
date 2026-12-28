# AGENTS.md: figg

Orientation for AI agents and new contributors. Read this before changing
architecture.

Here to install and configure figg on someone's Mac, not to change its
code? Follow [docs/agent-setup.md](docs/agent-setup.md) instead. Keep that
guide in step with the app: if you rename a setting, a Settings label, an
error message or a script it quotes, update it in the same change.

## What this is

A native macOS (SwiftUI) meeting notes app in the style of Granola. Pipeline:

```
Recorder (FiggAudio) → 10 s chunk files in meetings/<id>/pending/
  → TranscriptionQueue + ParakeetTranscriber (default) or WhisperKitTranscriber
    → live lines; on Stop, finalPass re-transcribes the whole recording
      and FluidSpeakerSeparator labels speakers (Me / Guest N / Them N)
  → transcriptLine rows (FiggStore)
  → Enhancer / NotesChat (FiggNotes) → LLMProvider (FiggLLM): BedrockProvider
    or OpenAICompatibleProvider, chosen by llm.provider
  → Formatters / AtlassianClient (FiggExport)
```

`app/Sources/Figg` is the app: `AppModel` owns the pipeline and all state;
views are thin.

## Layout

| Folder | What | Deployed as |
|---|---|---|
| `app/` | The macOS app: Swift package (`Package.swift`, `Sources/`, `Tests/`), `Resources/` and the build and release `scripts/` | DMG, by `.github/workflows/release-please.yml` |
| `api/` | figg's HTTP API: TypeScript Vercel functions, no runtime dependencies | Vercel project `figg-api` (root `api`) |
| `site/` | The website, with `README.md` and `docs/` rendered into `/docs` | Vercel project `figg` (root `site`) |
| `docs/` | Docs for all three | Published by `site/build.mjs` |
| `specs/` | Specs for the factory (issue 89): one folder per change with `spec.md`, `design.md`, `plan.md` (see `specs/README.md`) | Not deployed |
| `scripts/factory/` | Repo checks the factory runs before pushing and CI's `gates` job runs on every PR: private files, Conventional Commits, grep-able hard rules, private words (see `scripts/factory/README.md`) | Not deployed |

Swift commands take `--package-path app` from the repo root (or run them
in `app/`). The `app/scripts/` scripts find their own folder, so run them
from anywhere.

## Hard rules

1. **Audio never leaves the Mac.** Never send audio or audio-derived
   features to any network service. Only text goes to the model provider
   (Bedrock by default).
2. **No readable secrets on disk or in logs.** AWS creds come from the CLI at
   runtime and stay in memory. Atlassian email/token and model provider API
   keys go through `FiggExport/SecretStore.swift` only: a file encrypted to a
   Secure Enclave key that needs Touch ID, or the Keychain where that fails. Never log request
   headers or bodies.
3. **No sampling params to Claude.** Do not add `temperature`, `top_p` or
   `top_k` to `BedrockProvider.body`; current Claude models reject them.
   `OpenAICompatibleProvider.body` follows the same rule.
4. **Build the .app with `app/scripts/bundle.sh` (xcodebuild), not `swift build`.**
   Resource bundle lookup crashes otherwise. Sign with the "figg Local
   Signing" cert (`docs/local-signing.md`) or macOS drops the
   mic/system-audio permissions on every rebuild.
5. **Keep logic testable.** External things sit behind protocols:
   `Transcriber`, `LLMProvider`, `CredentialsProvider`, `HTTPClient`. Put
   logic in the library targets, not in views.
6. **Settings go in `FiggConfig`** (config.yaml), never UserDefaults, and
   never secrets. Add a field with a default, a lenient `decodeIfPresent`, a
   commented line in `yaml()`, and a round-trip test.

## Commands

```bash
swift build --package-path app
```

```bash
swift test --package-path app
```

```bash
app/scripts/bundle.sh && open app/build/Figg.app
```

`FIGG_LIVE=1 FIGG_PROFILE=<name> swift test --package-path app --filter LiveBedrockTests` makes
two real (tiny) Bedrock calls; needs working credentials for that profile
(for an SSO profile, `aws sso login --profile <name>`).

`FIGG_LIVE=1 FIGG_OPENROUTER_KEY=<key> swift test --package-path app --filter LiveOpenRouterTests`
makes one real call to OpenRouter's free router.

`cd site && npm install && npm run dev` builds the website into `site/dist`
and serves it on http://localhost:4173. The docs pages are the repo's own
Markdown: change the `.md` file, never the built HTML.

`swift run --package-path app figg-audio-probe` records 6 s and prints per-stream levels; all-zero
system audio means the System Audio Recording permission is missing.
Run it inside the app, with figg's own permissions, via
`open app/build/Figg.app --args --probe-audio` (report in /tmp/figg-probe.txt).
Do not quit or relaunch figg while the user may be recording.

`swift run --package-path app figg-audio-probe --mic-users` lists apps holding the mic right now
(what meeting detection sees).

`swift run --package-path app -c release figg-asr-bench --diarize` checks speaker separation on a
three-voice conversation (`BENCH_SPEAKERS=3` to give the count).

`swift run --package-path app -c release figg-asr-bench` compares Parakeet and Whisper on the
same audio (`BENCH_CHUNK=30`, `BENCH_ONLY=parakeet` to vary). Run it before
changing engines or chunking.

`swift run --package-path app -c release figg-asr-bench --dictation` times the
dictation path: the text step (`DictationText.prepare`, spoken punctuation
off and on) in microseconds, and Parakeet on short, medium and long spoken
utterances with the text step beside it, then how long the final pass waits
behind a live preview pass or behind waiting meeting chunks (predictions run
one at a time, see `SerialRunner`). Run it before and after any change
to what happens between letting go of the key and the text being typed
(`BENCH_TEXT_ONLY=1` skips the model).

Always read audio with `AudioChunk.readMono`, never a single
`AVAudioFile.read`.

`FIGG_WER=1 swift test --package-path app --filter wordErrorRate` runs the transcription accuracy
check against WAV/TXT pairs in `app/Tests/FiggTranscriptionTests/Fixtures/`
(none recorded yet; it needs the model download).

## Conventions

- Swift 6.3 toolchain in **Swift 5 language mode**. UI state is
  `@MainActor`; audio callbacks run on their own queues.
- Tests use Swift Testing (`import Testing`, `@Test`, `#expect`), in-memory
  `Store.inMemory()`, and fakes (`FakeLLM`, `FakeHTTP`, `FakeTranscriber`).
- Code style: small focused files, doc comments on types and non-obvious
  functions explaining *why*. No em-dashes in comments or docs.
- Commits: Conventional Commits. release-please builds the changelog and
  version from these subjects, so feat/fix wording is user-facing.
- This repository is public, and a branch is public as soon as it is
  pushed. Specs, PR text and comments stay about the product and the code
  (`specs/README.md`). Under `.claude/` only `settings.json`, `skills/` and
  `agents/` are committed; run `scripts/factory/check-private-files.sh`
  before pushing, and CI's `gates` job runs it on every PR.
  A line that really needs `UserDefaults` or a sampling parameter carries
  `factory-allow: userdefaults` (or `sampling`) and a reason.

## Factory

Work can be written as a spec and built by the factory (issue 89): spec,
design, build, fix, with a human merging the Spec PR (approval 1) and the
final PR into `main` (approval 2). How to drive it: `docs/factory.md`.

- Each stage is a skill in `.claude/skills/factory-*/SKILL.md`
  (`factory-spec`, `factory-design`, `factory-build`, `factory-fix`,
  `factory-triage`, `factory-status`), runnable from a fresh session; the
  design review is the `design-critic` agent in `.claude/agents/`.
- Names are fixed: spec `specs/NNNN-<slug>/`, Spec PR branch
  `factory/NNNN-<slug>`, integration branch `factory/NNNN`, item branches
  `factory/NNNN-pN`, and the `factory:*` labels in `docs/factory.md`.
- Agents never merge into `main` and never push to it.
- Never use figg meetings, transcripts or notes (the figg MCP tools, the
  local database, exports) as content for specs, examples or test data.
  Sample text is invented and neutral.
- In cloud sessions use `gh api` REST only (GraphQL is blocked there), and
  rely on CI's `test` job, since Swift only builds on macOS.

## Where to look

| Task | File |
|---|---|
| Recording, permissions | `app/Sources/FiggAudio/Recorder.swift`, `SystemAudioCapture.swift` |
| Speech-to-text, final pass | `app/Sources/FiggTranscription/` (`TranscriptionQueue.finalPass`) |
| Schema, search | `app/Sources/FiggStore/Store.swift` (migrations in `migrator`) |
| Prompts | `app/Sources/FiggNotes/Enhancer.swift`, `NotesChat.swift` |
| Bedrock, SigV4 | `app/Sources/FiggLLM/` |
| Other model providers (OpenRouter...) | `app/Sources/FiggLLM/OpenAICompatibleProvider.swift`, `FiggConfig.LLM` |
| Slack/Confluence/Jira | `app/Sources/FiggExport/` |
| Meeting lifecycle, crash recovery | `app/Sources/Figg/AppModel.swift` |
| Meeting auto-detect | `app/Sources/FiggAudio/MicUsage.swift`, `MeetingDetector.swift`, `app/Sources/Figg/MeetingWatcher.swift` |
| Dictation (hold fn, type into any app) | `app/Sources/FiggDictation/` (key rules, insertion routing, AX and keystroke typing; spoken punctuation and its word table in `SpokenPunctuation.swift`; the custom word list in `CustomWords.swift`, learning it from corrections in `CorrectionWatch.swift` and `CorrectionWatcher.swift`; holding Return until the text is in, `HeldKeys.swift` and `KeyHold.swift`), `app/Sources/Figg/Dictation.swift`, `DictationPill.swift`, `DictationHistoryView.swift`, `FiggAudio/DictationCapture.swift`, history in `FiggStore/Dictations.swift` |
| Floating recording widget | `app/Sources/Figg/RecordingWidget.swift` (panel, mouse, views), `app/Sources/FiggWidget/` (show/hide rule, placement) |
| Meeting app speaker names (Accessibility) | `app/Sources/FiggMeetingApps/`: `MeetingAppProfile` (one per app: `ZoomProfile`, `MeetProfile`, `TeamsProfile`, `SlackHuddleProfile`), `AXTreeCapture` (the only AX walk), `MeetingAppRegistry` (which app), `SpeakingRules`, `SpeakerTimeline`; fixtures in `app/Tests/FiggMeetingAppsTests/Fixtures/`; `SpeakerLabels.appNames`; spec `specs/0004-meeting-app-names/` |
| Skip the mic while muted in the meeting app | each profile's `selfMuted`, `SpeakerTimeline.muted` and `MuteTracker`, `MeetingAppWatch` (when the watcher starts, banner text), `FiggTranscription/MuteFilter.swift` |
| Calendar (titles, attendees, brief) | `app/Sources/FiggCalendar/`, `app/Sources/FiggNotes/Brief.swift` |
| Note templates, quick actions | `app/Sources/FiggNotes/Templates.swift`, `QuickActions.swift` |
| macOS permissions (Settings > Permissions, Fix, signer change) | `app/Sources/FiggPermissions/`, `app/Sources/Figg/PermissionsView.swift` (the only place figg asks) |
| Startup stages, stall watchdog, launch timeouts | `app/Sources/FiggStartup/`, `AppModel.finishLaunch`, `FiggApp.init` |
| Saved keys, Touch ID unlock | `app/Sources/FiggExport/SecretStore.swift` (which store, the move out of the Keychain), `SecretVault.swift` (file and encryption), `EnclaveVaultKeys.swift`; `AppSettings.unlockSecrets` (when figg asks) |
| Settings / config.yaml | `app/Sources/FiggConfig/FiggConfig.swift`, `app/Sources/Figg/AppSettings.swift` |
| In-app updates | `app/Sources/FiggUpdate/` (`UpdateVerifier` holds the release public keys; `ReleaseNotes.swift` picks, cuts and formats the notes), `app/Sources/Figg/UpdateManager.swift`, `app/Sources/Figg/ReleaseNotesView.swift` (the banner's "What's new" sheet), `app/scripts/publish-dmg-blob.mjs`, `app/scripts/changelog-notes.mjs` (the notes in `latest.json`), `docs/release-signing.md` |
| Bug reporter | `app/Sources/FiggFeedback/`, `app/Sources/Figg/BugReportView.swift`, `api/api/v1/bug-report.ts` |
| HTTP API (figg-api.vercel.app) | `api/` (see `api/README.md`) |
| Claude reading meetings (MCP server, Settings, Claude) | `app/Sources/FiggMCP/` (server), `app/Sources/figg-mcp/` (its executable, bundled in Figg.app), `app/Sources/FiggClaude/` (finding Claude and broken figg entries, the `.mcpb` extension, `MCPLauncher` (the fixed figg-mcp link Claude runs)), `app/Sources/Figg/ClaudeConnector.swift`, `ClaudeViews.swift`; see `docs/use-with-claude.md` |
| Colours, fonts, theme | `app/Sources/Figg/Theme.swift` |
| Website: landing page, docs pages | `site/index.html` (the 3D landing page), `site/build.mjs` (renders README and `docs/` Markdown into `/docs` pages; its `SOURCES` list decides what is published), `site/docs-template.html` (the frame around a docs page) |
| Loading states (fig newton loader) | `app/Sources/Figg/FigLoader.swift` (the views), `FigNewtonScene.swift` (the fig newton, the default), `FigScene.swift` (the spinning fig, set with `appearance.loader: fig`), `Loader3D.swift`, `app/Sources/FiggWidget/LoaderStyle.swift` and `NewtonMotion.swift` (timing) |

## Bug reports

"Report a Bug…" (menu bar menu or Help menu) needs no setup. It posts the
report to figg's API (`POST /v1/bug-report` in `api/`, the Vercel project
`figg-api`, `BugReportRelay.hostedEndpoint`), which holds a GitHub token server-side
and files the issue, so the reporter needs no GitHub account. The app never
holds a GitHub token. An optional reporter email is included and is public.
`feedback.bug_report_endpoint` in config.yaml (set by hand) names another
relay, or `browser` to skip the relay.

The browser path is the fallback: it is offered when the relay cannot be
reached, answers with a server error or rate limit, or is missing, and it
is what `browser` picks. It opens the report as a prefilled GitHub issue
that the reporter submits from their own account. A link cannot hold a
picture, so screenshots (added, dropped, or pasted with Command-V) are
copied to the clipboard to paste into the issue (`ScreenshotHandoff`). A
text too long for a link is cut; the whole report then goes on the
clipboard to paste over the form, and the screenshots follow in a second
paste. The issue templates in `.github/ISSUE_TEMPLATE/`
label the issue. The link names a template by its file name, so renaming a
template breaks the fallback in every installed copy. Renaming or deleting
the `figg-api` Vercel project, or moving `/v1/bug-report`, sends every
installed copy to the fallback.

Reports are public issues. They carry only user text, user-chosen
screenshots, app/OS/engine versions and the startup stage label (how
far this launch and the last one got); never audio, transcripts, notes,
meeting titles, calendar data or logs. The `Daily issue digest` workflow
(`.github/issue-digest/README.md`) posts a read-only triage summary of
`user-report` issues each day; it never edits code or issues.

## Known gaps

- Dictation never uses the clipboard: an AX write of the selected text in
  native apps (checked by reading the value back), typed Unicode key events
  in browsers, Electron apps and terminals (`InsertionRouter.keystrokeApps`).
  Tap the key for hands-free, Esc cancels. Used live only into the Claude
  desktop app (typed); native fields, browsers, Terminal and password
  fields have unit tests but no live check yet.
  Spoken punctuation ("comma", "new paragraph") is a word table with unit
  tests, checked against Parakeet on synthetic speech only
  (`figg-asr-bench --dictation`): no real voice yet, and a typed line break
  (Shift+Return; a space in terminals and one-line fields) has not been
  tried in any live app.
  The live preview transcribes at most the last 20 s in a pass and settles
  older audio piece by piece so the panel keeps every word
  (`DictationPreview.settlePoint`); words can be rough at those cuts until
  the final pass. Dictation's passes go ahead of waiting meeting chunks.
  The bench measures the older fixed 15 s tail on synthetic speech; neither
  has been measured in the app during a real meeting.
  The panel grows with the text (`DictationPanelLayout`, measured in
  `DictationPill.fit`), and four fixes are reasoned from the code, not yet
  seen live: key timing from the event's own time, the start sound's mute
  moving back to a pause when speech begins over it (`DictationCue.startMute`),
  another key no longer cancelling once words are heard, and an older
  dictation leaving the panel to a newer one.
  A stray lowercase letter glued to the front of typed text ("hDo you")
  was seen in the Claude desktop app; its cause is not known. Typing is now
  one character per key event (`KeystrokeChunks.unitsPerTypedEvent`) in
  case the app mishandled events holding 20; if Dictation History shows
  the letter too, it came from the transcript, not the typing.
  In Slack a typed space once became ". " and a later space went missing
  ("Engineering. absolutelyslayed.", issue 177): macOS's "Add period with
  double-space" read the app's text before it had caught up. A space now
  goes in the same key event as the character before it
  (`KeystrokeChunks.typedEvents`); that is reasoned from the screenshots,
  not yet seen live.
  Custom words (`dictation.words`) fix dictation only, not meeting
  transcripts. Learning them from corrections (`dictation.learn_words`)
  rereads the field through Accessibility for up to a minute and has unit
  tests on invented readings only: it has not been tried in any live app.
  It skips terminals, asks Electron apps for their Accessibility tree
  (`AXManualAccessibility`), and leaves Chromium browsers alone, so there it
  works only if something else has turned theirs on. A word macOS's
  dictionary knows is never learned.
  A dictation during a meeting recording is also heard by the meeting's mic
  and lands in its transcript as "Me". fn's own action (emoji, macOS
  dictation) still fires unless the user sets "Press 🌐 key to" to Do
  Nothing; figg does not change that setting.

  Return pressed after recording stops waits until the text is typed
  (`HeldKeys` for the rules, `KeyHold` for the event tap, issue 188), so a
  chat app no longer sends half a dictation. The rules have unit tests; the
  whole flow has been run live into a small web-view test window only, not
  yet Slack, the Claude app or a browser. Return pressed before the
  dictation key is let go is not held.

- Bedrock is verified live, but no real call has been recorded and enhanced
  end to end yet (see `docs/manual-test-checklist.md`).
- Mic picks up speaker audio when not on headphones. The final pass drops
  mic lines that echo a system-audio line, but live lines stay doubled until
  Stop, and the echo still reaches the mic diarizer.
- OpenRouter has unit tests only; no live call has been made yet, and free
  models vary a lot in note quality.
- Speaker labels are automatic and "Me" is assumed to be the most talkative
  person on the mic. With the calendar on, attendee names are prompt hints
  and a transcript context menu renames speakers by hand.
- Meeting app names (`transcription.meeting_app_names`, apps in
  `transcription.meeting_apps`, needs Accessibility): during a recording
  `MeetingAppRegistry` picks the app holding the mic that shows a meeting
  (Zoom desktop, Google Meet in a browser tab, new Teams, a Slack huddle),
  looking again after 3 s and every 10 s until one does, and its profile
  reads the window twice a second: names, mute state and the speaking cue.
  The timeline goes to `meetings/<id>/speakers.json`; after Stop a call
  voice takes the name shown for at least 60% of its talk time, and the
  call stream is separated into at most as many voices as people shown.
  Cues: Zoom's Speaker view big tile (seen on Zoom 7.1.9), Slack's
  active-speaker tile class, Meet's newest caption (captions must be on),
  none for Teams (only "one other person unmuted" and one-to-one calls).
  Meet, Teams and Slack are built from published markup and fixtures only;
  none has been checked on a real call yet, nor whether Teams on the Mac is
  WebKit or Chromium. A browser shows only its front tab, so a Meet tab in
  the background reads as a gap. People in the room with you are never
  visible to a meeting app: "People in the room" stays a manual count.
- With `transcription.skip_mic_when_muted` (on by default, same
  Accessibility permission, starts the watcher even with names off),
  mic lines at least half inside a stretch where the app showed you muted are
  left out, live and in the final pass; call audio is never dropped. On
  Zoom mute is read from the toolbar's audio button, with your own tile as
  a fallback, and the two disagreeing reads as unknown. The toolbar's real
  labels and position are guesses, and the feature has not been tried on
  a real call yet; a non-English Zoom or a changed label reads as unknown,
  so nothing is dropped. The audio itself is kept as before.
- `detection.auto_stop` (off by default) stops a recording 15 s after the end
  card appears. The only sign of an ended call is the app letting go of the
  mic (`MeetingDetector`), so an app that lets go on mute would look like
  one. The rules have unit tests; no real call has been tried yet.
- If System Audio Recording permission is missing, macOS delivers silence
  rather than an error; figg only warns after 30 s of exact silence.
- Live lines come from 10 s chunks and can be rough at the cuts; the final
  pass on Stop fixes them.
- Pause (`Recorder.pause`) stops capture; the final pass finds pauses from
  jumps in the chunk offsets (`RecordingRuns`), so it needs no record of its
  own. A pause under half a second is not split. Widget screenshots are
  saved in `meetings/<id>/screenshots/` and shown in the note and
  transcript; exports and the model never get them. Neither has been tried
  on a real call yet.
- The widget's screenshot button needs Screen Recording permission. Releases
  are signed with the stable "figg Release Signing" certificate so
  permissions should survive updates, but that has not been seen across a
  real update yet. Whether
  the pill stays out of screen shares on macOS 15 has not been checked on a
  real call.
- Report a Bug's Command-V paste and its browser handoff have unit tests
  and a scratch-window check of the key handling, but have not been tried
  in the running app or against GitHub's issue form in each browser. A
  report through the hosted API has not been sent from the running app,
  and `figg-api` is not deployed yet.
- The blank main window from #151 has not been reproduced. Launch now
  draws the window before the slow steps, warns when one hangs, and bug
  reports carry how far startup got (`startup-stage.txt` in the data
  folder). The database open still runs on the main thread.
- Saved keys unlock with Touch ID through a Secure Enclave key kept outside
  the Keychain (`EnclaveVaultKeys`), because macOS asks for the login
  password per Keychain item after every update of an app with no Apple team
  ID. The vault logic has unit tests with software keys. The real prompt,
  the one-time move out of the Keychain and unlocking after an update have
  not been tried on a Mac yet. A Developer ID would make the Keychain work
  without prompts.
- No Developer ID yet, so no notarized `.dmg` (releases are signed with a
  self-signed certificate; `docs/release-signing.md`).
- Updates are signed by the release job and the app refuses any other DMG
  (`docs/release-signing.md`), but the key is a GitHub Actions secret:
  whoever controls the repository's workflows on `main` can still sign.
  Copies of 0.7.0 or earlier install the first signed release unchecked.
  The signing step and the split release workflow have not run on a real
  release yet.
