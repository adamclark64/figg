# figg

A Granola-style meeting notes app for macOS. figg records your meeting (your mic
and the other people on the call), transcribes it **on your Mac**, and turns
your rough notes plus the transcript into clean notes with Claude on AWS
Bedrock, or another model provider you choose. Audio never leaves the
computer; only text goes to the model provider.

- Start and stop recording from the toolbar, the menu bar, or with **⌃⌥⌘R** in any app; **Pause** (⌃⌥⌘P in figg) to step away without ending the meeting: nothing is recorded until you resume
- **Meeting detection**: when a meeting app (Zoom, Teams, Meet in a browser, or any other) starts using your mic, figg offers to record, and offers to stop when it lets go (or stops by itself after a short countdown: turn on "Stop recording when the meeting ends" in Settings)
- **Recording widget**: while you are in the meeting app, a small floating pill shows that figg is listening (live levels for you and the call); click the fig to jump back to the note, click the camera for a ⌘⇧4-style screenshot that is saved in the meeting's notes at the moment you took it (and copied to the clipboard), drag it anywhere
- Live transcript labelled **Me** / **Them**, re-checked against the whole recording when you stop (Nvidia Parakeet by default, Whisper optional)
- **Speaker separation**: several people in the room become Me / Guest 1 / Guest 2, several on the call become Them 1 / Them 2 (set "People in the room" while recording for best results)
- **Enhance** writes Summary / Notes / Action items; your own lines stay black, figg's additions are grey. Meetings open on the enhanced notes once they exist (`notes.default_tab: mine` to always open on your own)
- **Dictation**: hold Right Option (or fn) in any app, speak and let go, or tap it to talk hands-free and tap again to finish; figg types what you said at the cursor. Say "comma", "question mark", "new line" or "new paragraph" and you get the mark or the break, not the words (turn it off in Settings > Dictation). When figg mishears a name, fix the word where it was typed and figg remembers it, or add it yourself in Settings > Dictation or from Dictation History. Esc cancels. A quiet sound marks when figg starts and stops listening; pick each sound, or none, and the volume in Settings > Dictation. Transcribed on your Mac, and your clipboard is never touched. Every dictation is kept in Dictation History (menu bar) so you can copy one that landed in the wrong place, and ⌃⌥⌘V (change it in Settings > Dictation) types the last one again wherever the cursor is. On by default; figg asks for Accessibility permission the first time
- **Ask figg**: chat across all past meetings
- **Share**: copy as Markdown or Slack, publish to Confluence, create Jira tickets from action items

Setting figg up with a coding agent (Claude Code, Codex, Cursor...)? Point it
at [docs/agent-setup.md](docs/agent-setup.md): install, permissions, model
provider and a smoke test, each step with a check the agent can run.

## Requirements

- Apple Silicon Mac, macOS 14.4 or later
- A model provider: AWS Bedrock (the default; needs the AWS CLI, `brew install awscli`, and a profile that can call Bedrock), or an OpenRouter API key
- Xcode 16+ to build (tested with Xcode 26.4, Swift 6.3)

## AWS access

figg reads AWS profiles from `~/.aws/config`. List the profiles you want
under `aws.profiles` and pick one in Settings > AI. Any profile the AWS CLI
can get credentials for works, with access keys or SSO. An SSO profile needs
a login first:

```bash
aws sso login --profile <name>
```

The profile needs permission for `bedrock:InvokeModelWithResponseStream` on
the configured Claude models. Bedrock usage is billed to your AWS account.
To see which model IDs your account offers:

```bash
aws bedrock list-inference-profiles --profile <name> --region us-east-1 --query "inferenceProfileSummaries[?contains(inferenceProfileId,'claude')].inferenceProfileId"
```

## Other model providers (OpenRouter, free models)

Bedrock is the default, but figg can use any OpenAI-compatible chat API. To
run on OpenRouter's free models: create a key at openrouter.ai/keys, then in
Settings > AI pick **OpenRouter** and paste the key (it is stored
encrypted and unlocked with Touch ID). The default model, `openrouter/free`, lets OpenRouter pick a free
model; any ID from openrouter.ai/models works, and free ones end in `:free`.

Free models may log or train on the text they are sent (your notes,
transcript and questions), and their note quality varies. Audio never leaves
your Mac with any provider.

To add another service, add an entry under `llm.providers` in config.yaml:

```yaml
llm:
  provider: "groq"
  providers:
    - id: "groq"
      name: "Groq"
      kind: "openai"
      base_url: "https://api.groq.com/openai/v1"
      models:
        notes: "<model id>"
        fast: "<model id>"
```

Keep the existing entries in the list if you still want them, then type the
key for the new one in Settings > AI.

## Settings: config.yaml

Settings live in `~/.config/figg/config.yaml`. figg creates it on first launch
with comments explaining each key. Edit it by hand or in figg > Settings; figg
reloads it when the app comes to the front. Example, to use Sonnet for better
notes:

```yaml
llm:
  providers:
    - id: "bedrock"
      models:
        notes: "us.anthropic.claude-sonnet-5-5"
    - id: "openrouter"
```

Your Atlassian email and API token are not in this file; they go in Settings >
Sharing and are stored encrypted, unlocked with Touch ID. Model provider API
keys are the same: typed in Settings > AI, kept in the same encrypted file.

## Check Bedrock access

```bash
FIGG_LIVE=1 swift test --package-path app --filter LiveBedrockTests
```

This sends two tiny prompts (Haiku and Sonnet) through figg's own Bedrock
client using the `default` profile (set `FIGG_PROFILE` to use another).

## Build and run

```bash
app/scripts/bundle.sh
```

```bash
open app/build/Figg.app
```

The first time you record, macOS asks for **Microphone** and **System Audio
Recording** access. figg uses Nvidia Parakeet for speech-to-text; if FluidVoice
is installed the model is already on disk, otherwise figg downloads it once
(~0.5 GB). Set `transcription.engine: "whisper"` in config.yaml to use Whisper.
Build your own copy with the local signing certificate
([docs/local-signing.md](docs/local-signing.md)) so permissions survive rebuilds.

The repository holds three projects: the macOS app in `app/`, figg's
HTTP API in `api/` (see [api/README.md](api/README.md)) and the website
in `site/`. The commands here run from the repository root.

Development loop:

```bash
swift build --package-path app
```

```bash
swift test --package-path app
```

## Release a .dmg

Releases are automated with
[release-please](https://github.com/googleapis/release-please): every push to
main updates a "Release PR" that collects Conventional Commits into
`CHANGELOG.md` and bumps the version. Merging that PR tags `vX.Y.Z`, creates
the GitHub Release, and CI
([.github/workflows/release-please.yml](.github/workflows/release-please.yml))
builds and attaches `figg-X.Y.Z.dmg`. It then signs the DMG for the in-app
updater, which refuses anything not signed with the release key
([docs/release-signing.md](docs/release-signing.md)).

The app is signed with figg's own self-signed release certificate, so macOS
keeps its permissions from one release to the next. There is no Apple
Developer ID yet, so it is not notarized: right-click > Open on first launch.
When a Developer ID exists, put it in the secrets listed in the workflow
header and the same pipeline signs and notarizes. [app/scripts/release.sh](app/scripts/release.sh) does the signed build
locally; [app/scripts/dmg.sh](app/scripts/dmg.sh) is the shared packaging step.

## Docs

- [Manual test checklist](docs/manual-test-checklist.md)
- [Agent setup guide](docs/agent-setup.md): for a coding agent installing and configuring figg on someone's Mac
- [AGENTS.md](AGENTS.md): orientation for AI agents and new contributors changing the code

## Use your meetings in Claude

Settings, Claude connects Claude Desktop or Claude Code in one click, so
Claude can list, search and read your meetings, notes and transcripts on
this Mac (read-only, never audio). Whatever Claude reads goes to Anthropic
like anything you paste into a chat. See [docs/use-with-claude.md](docs/use-with-claude.md).

## Where data lives

`~/.config/figg/config.yaml` holds settings. `~/Library/Application Support/figg/` holds `figg.sqlite` (meetings, notes,
transcripts), `meetings/<id>/pending/` (audio not yet transcribed) and
`models/` (speech model). The Atlassian email, API token and model provider
API keys are in `secrets.vault`, encrypted with a key that never leaves your
Mac's Secure Enclave. figg asks for Touch ID (or your login password on a Mac
without it) once per launch, the first time it needs one of them. The file only
opens on the Mac that made it, so on a new Mac you enter the keys again. On a
Mac where that is not possible, they stay in the Keychain under
`dev.adamclark.figg`.

## License

[MIT](LICENSE).
