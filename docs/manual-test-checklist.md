# Manual test checklist

Run before cutting a release. Unit tests cannot cover real audio hardware,
macOS permissions, or Bedrock.

## First run
- [ ] `open app/build/Figg.app` launches; sidebar offers "Download speech model"
- [ ] Download completes; the sidebar notice disappears
- [ ] `~/.config/figg/config.yaml` is created with comments
- [ ] Settings > AI: profile picker shows the profiles from config.yaml (default selected); models show Haiku 5.5
- [ ] Change a setting in the app: config.yaml updates
- [ ] Edit config.yaml by hand, switch back to figg: Settings shows the new value
- [ ] Break the YAML (e.g. `aws: [`): warning banner, defaults used, file not overwritten

## Launch
- [ ] Quit figg, move `~/Library/Application Support/figg` aside, launch: the sidebar and Record button show within a few seconds. Quit and move the folder back after
- [ ] With a data folder from an earlier version, launch: the sidebar (with its meetings) and Record button show within a few seconds
- [ ] Stored model provider and Atlassian keys are unchanged after launch (Settings shows them as saved, an enhance and a Jira export still work)
- [ ] Report a Bug's Context shows a `startup:` line, e.g. `this launch: ready; last launch: ready`
- [ ] `~/Library/Application Support/figg/startup-stage.txt` holds only a stage label, plus a stall line if a step hung

## Permissions
- [ ] `app/scripts/bundle.sh` ends with `signed with 'figg Local Signing'` (else permissions reset each build)
- [ ] `open app/build/Figg.app --args --probe-audio` with a sound playing: /tmp/figg-probe.txt shows non-zero system peak
- [ ] First Record prompts for Microphone, then System Audio Recording
- [ ] Deny Microphone: recording still starts with system audio, orange banner shown
- [ ] Re-enable in System Settings, restart figg, both streams work

## Recording (repeat per app)
| | Zoom | Teams | Meet in Chrome |
|---|---|---|---|
| Headphones: "Them" lines appear within ~15 s | [ ] | [ ] | [ ] |
| Headphones: your speech appears as "Me" | [ ] | [ ] | [ ] |
| Laptop speakers: note how much "Them" is duplicated as "Me" | [ ] | [ ] | [ ] |

- [ ] ⌃⌥⌘R starts and stops recording from another app
- [ ] Menu bar icon turns red while recording; "Copy consent message" copies text
- [ ] Notes typed during the meeting are still there after Stop

## Speaker separation
- [ ] In-person, 3 people, "People in the room: 3": transcript shows Me / Guest 1 / Guest 2 after Stop
- [ ] Call with 2+ remote people: lines show Them 1 / Them 2
- [ ] Solo call: plain Me / Them

## Meeting app speaker names
- [ ] First Zoom recording without Accessibility: one info banner with **Allow**; Allow shows macOS's prompt and opens Privacy & Security > Accessibility
- [ ] Settings shows "Accessibility: allowed" after granting it and coming back to figg
- [ ] Zoom call, Speaker view, 2+ remote people taking turns: after Stop their lines show their Zoom names, not Them 1 / Them 2
- [ ] Same call: `meetings/<id>/speakers.json` lists the participants and speaking spans
- [ ] Gallery view with two others unmuted: lines fall back to Them 1 / Them 2 (no wrong names)
- [ ] Zoom quits mid-call: recording carries on, earlier names stay
- [ ] "Skip my mic while I'm muted in the meeting app" on: mute in Zoom and talk in the room, unmute and talk, mute again and talk; after Stop only the unmuted speech is in the transcript as "Me", and the other side's lines are all there
- [ ] Same call: `meetings/<id>/speakers.json` has `muted` stretches matching when you were muted (the toolbar's mute label was read; with the meeting toolbar hidden too)
- [ ] Same call with "Name speakers from the meeting app" off: mute still skips the mic, and `speakers.json` has no names
- [ ] While recording any supported call, the strip shows who is on the call, with "(talking)" on the person the app shows speaking
- [ ] Google Meet in Chrome, captions on, 2+ others taking turns: after Stop their lines show their Meet names; with captions off and one other person, the one person is named
- [ ] Google Meet in Safari: same as Chrome; Meet in a background tab gives no names while hidden and the recording carries on
- [ ] Teams call with 2+ others, one of them unmuted at a time: their lines show their Teams names; you muted in Teams skips the mic
- [ ] Slack huddle with 2+ others: names on lines after Stop; muting in the huddle skips the mic
- [ ] Settings > Meeting apps with Meet unticked: a Meet call stays Them 1 / Them 2
- [ ] Quit figg, set `skip_mic_when_muted: true` in config.yaml by hand, relaunch: the toggle shows on; set it to `false`, bring figg to the front: the toggle shows off and a muted stretch is kept

## Meeting detection
- [ ] Join a Zoom/Teams/Meet call: "X is using your microphone" card appears within ~5 s, top-right, without taking focus
- [ ] "Not now": no second prompt during the same call
- [ ] Record from the card: recording starts, the meeting app stays in front (figg does not come forward) and the recording widget appears
- [ ] Record from the card; leave the call: "stopped using the microphone" card offers Stop
- [ ] Settings > "Stop recording when the meeting ends" on, record a call for over a minute, leave it: the card counts down from 15 s, then recording stops and the notes are written
- [ ] Same, but click Keep recording: it carries on. Same, but rejoin during the countdown: the card goes away and recording carries on. Same, but press ⌃⌥⌘R during the countdown: it stops once and the card goes away
- [ ] Same setting, mute yourself for 30 s in Zoom, Meet, Teams and a Slack huddle: no countdown (note any app that lets go of the mic on mute)
- [ ] Dictating with FluidVoice / Wispr Flow does not prompt

## Custom words
- [ ] In Slack, the Claude app and a GitHub comment, dictate two or three sentences, stop, and press Return straight away (Command+Return on GitHub): one whole message is sent, once
- [ ] The same, but press Esc after Return: nothing is typed or sent, and the keyboard works as normal
- [ ] Settings > Dictation: add a word figg hears wrong; dictate it: the panel and the typed text both show the new spelling
- [ ] In Notes, Slack and the Claude app, dictate a name figg gets wrong and retype it: within about 3 s the panel says "Got it" without taking focus, and the word is in Settings and config.yaml
- [ ] Undo in that panel removes it again, and correcting the same word again does not add it back
- [ ] Change a word to a different one, or a real word to another ("there" to "their"): nothing is learned
- [ ] Turn off "Learn a word when I correct it": corrections are ignored, the list still applies

## Recording widget
- [ ] Start recording, switch to another app: the pill appears on the right edge within a second, without taking focus
- [ ] Switch back to figg: the pill disappears; stop recording from another app (⌃⌥⌘R): it disappears
- [ ] Full-screen Zoom/Keynote and a second Space: the pill is there too
- [ ] Talk: the top half of the waveform moves; play sound on the Mac: the bottom half moves; silence: both flat
- [ ] Click the fig: figg comes forward on the recording meeting's note
- [ ] Click the camera: the pill hides and the ⌘⇧4 crosshair appears. Drag a region: the pill returns with a tick, ⌘V in another app pastes the picture, and the meeting's note shows a thumbnail with the time; the transcript shows a "Screenshot" marker at that time. Esc: the pill returns, nothing is saved
- [ ] Delete the meeting: its `screenshots/` folder goes with it
- [ ] First camera click without Screen Recording access: macOS asks, no crosshair; after allowing it, the next click captures other apps' windows (not just the wallpaper)
- [ ] Hover: Pause, Stop and Hide appear; right-click offers the same. Pause shows a pause sign in place of the waveform and Resume brings it back; Stop writes the notes; Hide keeps recording and the pill returns for the next recording

## Pause
- [ ] Pause from the toolbar: the strip says "Paused", the menu bar icon becomes a pause sign, macOS's mic indicator goes off. Talk for a while, then Resume and talk again
- [ ] Stop: nothing said while paused is in the transcript, no line spans the pause, and times after it match the clock
- [ ] Pause while Zoom is in a call, leave the call: no "stop recording?" prompt while paused
- [ ] Quit figg while paused and reopen: the meeting is recovered with both halves transcribed

## Opening tab
- [ ] A meeting with enhanced notes opens on Enhanced; one without opens on My notes; the recording meeting opens on My notes
- [ ] Settings > AI > Open meetings on: My notes: every meeting opens on My notes
- [ ] Drag the pill, quit and reopen figg, record again: it is where you left it (`recording.widget_position` in config.yaml)
- [ ] Settings > Recording: turn the widget off; no pill on the next switch away
- [ ] Share your screen in a call: note whether the other side sees the pill

## Enhance
- [ ] Stop: title appears, enhanced notes stream in
- [ ] Your lines are black, added lines grey
- [ ] Regenerate works; Edit + Save persists
- [ ] Click an action item's checkbox: it ticks and strikes through; switch meetings, quit and relaunch, it is still ticked; Copy as Markdown shows `[x]`
- [ ] With an SSO profile, expire the session (`aws sso logout --profile <name>`): Enhance shows "AWS session expired" with "Sign in to AWS", which opens the browser; Retry then works
- [ ] Wrong model ID in Settings gives a clear "rejected the model ID" message

## Other providers
- [ ] An existing config.yaml with a top-level `models:` block: after launch the file has `llm:` and the Bedrock entry keeps those model IDs
- [ ] Settings > AI: Provider picker lists AWS Bedrock and OpenRouter; picking OpenRouter swaps the AWS fields for Base URL and API key and shows the data warning
- [ ] OpenRouter with no key: Enhance shows "OpenRouter needs a valid API key" with Retry
- [ ] Paste a key (openrouter.ai/keys): Enhance streams notes from `openrouter/free`; the key is not in config.yaml
- [ ] Quit and relaunch: the key is still there; switching back to AWS Bedrock restores its own models
- [ ] Add a provider entry by hand in config.yaml: it appears in the picker when figg comes to the front

## Crash recovery
- [ ] Record 1 minute, `pkill -9 -f MacOS/Figg`, relaunch: banner "Recovered 1 unfinished meeting", transcript present, Enhance works

## Ask figg
- [ ] A question about a past meeting cites it; "Searched:" links open the meeting
- [ ] A question with no matching meeting says so instead of inventing an answer

## Share
- [ ] Copy for Slack pastes cleanly into Slack
- [ ] Publish to Confluence opens the new page (set space key first)
- [ ] Jira sheet lists action items; created keys shown; tickets look right
- [ ] Save as Markdown on a meeting with a transcript: the .md opens in a Markdown editor with the notes, then `## Transcript` with timestamped lines
- [ ] Save as Markdown into a read-only folder shows "Could not save the file: ..." and writes nothing

## Data
- [ ] `~/Library/Application Support/figg` is mode 700
- [ ] With "Keep audio" off, `meetings/<id>/pending` is empty after transcription

## Updates
- [ ] After a release, `curl https://3gwgc5ir6t6yxpzh.public.blob.vercel-storage.com/latest.json` names the new version and a dmg URL that downloads
- [ ] After a release, `latest.json` has a `signature` of 88 characters, and the `publish` job's log names a public key that is in `UpdateVerifier.releaseKeys`
- [ ] Signed update: from a figg that checks signatures (any release after 0.7.0), Update now installs the next release. From 0.7.0, Update now still installs it (0.7.0 ignores the signature)
- [ ] In-app update (needs figg 0.5.1 or later): run an older figg,
  Settings > Recording > Check for Updates, Update now, confirm figg
  relaunches as the new version and, with the local signing certificate,
  mic + system-audio permissions survive without re-approval.
- [ ] "Check for Updates…" in the menu bar menu and in the figg app menu shows a banner in the main window: "is available", "is up to date", or the error. Choosing it again replaces the result banner rather than adding another
- [ ] While the update downloads, a banner shows the 3D fig newton being extruded from its back with a percentage, then hopping beside "Installing the update"; Settings shows the same
- [ ] Release notes: run a figg a few releases behind a release whose `latest.json` has `notes`. The update banner shows a "What's new" button before "Update now"; it opens a sheet titled "What's new in figg v<offered>" listing every version after the installed one up to the offered one, newest first, and none older
- [ ] In the "What's new" sheet, hovering a link changes nothing and nothing opens until it is clicked; a click opens it in the default browser
- [ ] "Update now" in the "What's new" sheet closes the sheet and the banner and installs as the banner's own "Update now" does (while recording, it says the update will install after you stop); "Later" closes only the sheet
- [ ] With a figg far enough behind (or a long changelog) that the notes are cut, the sheet ends with "See the full changelog", which opens CHANGELOG.md on GitHub
- [ ] With the "What's new" sheet open, choose "Check for Updates…" once a newer release is out: the banner is replaced and the sheet closes, and the new banner's "What's new" shows the newer notes
- [ ] An offer from a `latest.json` without `notes` (a release published before notes were added) shows the banner exactly as before: no "What's new" button

## Report a Bug
- [ ] Help > Report a Bug… opens the window with a "Send Report" button, an optional email field and no setup
- [ ] Send Report with one screenshot: the window says "Report sent" with the issue number, and the issue on GitHub has the text, context and a link to the screenshot
- [ ] With Wi-Fi off, Send Report says it couldn't reach the server and offers "Continue on GitHub instead"
- [ ] With `feedback: bug_report_endpoint: browser` in config.yaml, the window shows "Continue on GitHub" and no email field; the checks below run in this mode
- [ ] Copy a screenshot (Shift-Control-Command-4), click in the description and press Command-V: the screenshot is added as a thumbnail and nothing is typed. With text on the clipboard, Command-V types the text
- [ ] Copy an image file in Finder and press Command-V: it is added. Copy a PDF: nothing is added
- [ ] With three screenshots attached, a fourth paste shows "Attach at most 3 screenshots." With two attached, pasting three copied image files adds one and shows the same line
- [ ] Switch to a Russian keyboard layout and press Command-V with a screenshot copied: it is added
- [ ] Continue on GitHub with no screenshots: the browser opens a new issue with the title, text and context filled in, and the window closes
- [ ] Continue on GitHub with one screenshot: the window shows "Finish on GitHub"; Command-V in the issue text attaches the screenshot. With two or three, the same paste attaches them all, and Show in Finder reveals the files
- [ ] After Done, Report a Bug… opens an empty form again, not "Finish on GitHub"
- [ ] Continue on GitHub with a description of about 5,000 characters: the issue holds the start of it and a note, and the window stays on "Finish on GitHub". Select all in the issue text and paste: the whole report replaces it, context included. With screenshots too, Copy Screenshots and a second paste under "Screenshots" attach them
- [ ] In Safari, right-click a picture and choose Copy Image, then press Command-V in the report: it is added as a screenshot, not typed as text
- [ ] Copy an image file from a folder figg has no access to and press Command-V: the window says the image could not be read, and no file name is typed
- [ ] A description with "C++" in its first line arrives on GitHub with both plus signs, in the title and the text
- [ ] Signed in to GitHub with an account that is not a collaborator on the repo, the link opens the form (not a "not found" page), and the submitted issue carries the `user-report`, `macos` and type labels
- [ ] Quit and reopen figg after a report with screenshots: the `figg-report-…` folder is gone from the temporary folder (`echo $TMPDIR`)

## Saved keys (Touch ID)
- [ ] Update from a version that kept keys in the Keychain, with an Atlassian login and an API key saved: macOS asks for each Keychain item one last time, then figg asks for Touch ID once. Settings shows the same values, and Keychain Access has no `dev.adamclark.figg` items left
- [ ] Deny one of those Keychain prompts: nothing is lost, and figg asks again at the next launch
- [ ] Quit and reopen: no prompt at launch. The first Enhance on an API-key provider asks for Touch ID once; titles, chat and Confluence after it do not ask
- [ ] With Bedrock as the provider and nothing shared to Atlassian, figg never asks
- [ ] Cancel the prompt: the request fails with "Your saved keys are locked", and trying again asks again
- [ ] Settings > AI with locked keys: the key field is disabled and Unlock saved keys fills it in
- [ ] Install the next version from inside the app: one Touch ID prompt, no password prompts, same keys
- [ ] Remove saved keys… (while locked) empties the fields, and a new key can be typed and survives a relaunch

## Loading states
- [ ] By default every loader below is the fig newton, and a default config.yaml has no `loader` line
- [ ] Add `loader: fig` under `appearance:` in config.yaml and switch back to figg: every loader is the low-poly fig turning on the spot, the same colours each time; change a setting in the app and the `loader` line is still in the file. Take the line out again for the items below
- [ ] With `loader: newton` in config.yaml (left from 0.6.0), the loaders are the fig newton, and the line goes the next time figg writes the file
- [ ] Stop a recording: the status chip shows a small hopping 3D fig newton with "Finishing transcript…", then "Writing notes…", and the Enhanced tab shows a large 3D fig newton over the same words, never "Enhance now"
- [ ] On a first run, the sidebar shows a small 3D fig newton beside "Loading speech model…"; sending a bug report through a relay shows one beside "Sending your report…"
- [ ] Before the first notes text arrives, the Enhanced tab shows a large 3D fig newton hopping over "Writing notes…", not "Enhance now"; every other hop shows the jam; while notes stream, a small one hops where Edit goes
- [ ] Ask figg, a quick action and the pre-meeting brief each show the 3D loader until text arrives
- [ ] Check the loaders in the fig and system themes, light and dark: the cookie is the same golden colour each time, has no box or background behind it, a loading chip is the same height as the chips beside it and its cookie stays inside the capsule at the top of the hop, and nothing moves when a loader appears, hops or goes
- [ ] A loader never blocks a click on what is under or beside it
- [ ] With Reduce Motion on (System Settings > Accessibility > Display), the newton stays still, and the update download still grows
