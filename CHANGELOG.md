# Changelog

## [0.25.0](https://github.com/adamclark64/figg/compare/v0.24.1...v0.25.0) (2026-12-28)


### Features

* **detection:** stop recording when the meeting ends ([#181](https://github.com/adamclark64/figg/issues/181)) ([42d540e](https://github.com/adamclark64/figg/commit/42d540eac75b5dfc8f8b4dbb86c9c434b2b86da1))
* **dictation:** custom words, learned when you correct what figg typed ([#183](https://github.com/adamclark64/figg/issues/183)) ([57fe4f3](https://github.com/adamclark64/figg/commit/57fe4f3dbdb48c07f1fad1bdb7223d5027e66655)), closes [#40](https://github.com/adamclark64/figg/issues/40)
* **settings:** unlock saved keys with Touch ID instead of the login password ([#182](https://github.com/adamclark64/figg/issues/182)) ([58dba76](https://github.com/adamclark64/figg/commit/58dba76ef1a02da4241bb599d55ad0c6b5dfbca7))

## [0.24.1](https://github.com/adamclark64/figg/compare/v0.24.0...v0.24.1) (2026-12-11)


### Bug Fixes

* **dictation:** stop slack turning a typed space into a period ([#178](https://github.com/adamclark64/figg/issues/178)) ([41e4768](https://github.com/adamclark64/figg/commit/41e47686b7b990f95b2a96d62db5a0a132dc56b8)), closes [#177](https://github.com/adamclark64/figg/issues/177)

## [0.24.0](https://github.com/adamclark64/figg/compare/v0.23.0...v0.24.0) (2026-12-07)


### Features

* **recording:** use the mac's mic when a bluetooth headset is connected ([#168](https://github.com/adamclark64/figg/issues/168)) ([39a32e9](https://github.com/adamclark64/figg/commit/39a32e992ca9f2ececbec96e6df6d805ab808374))


### Bug Fixes

* **claude:** keep figg connected when figg.app moves and flag broken figg entries ([#172](https://github.com/adamclark64/figg/issues/172)) ([cead0e4](https://github.com/adamclark64/figg/commit/cead0e4ec4abff1b5a7a1d486aa949eaa54211c4))
* **detection:** keep the meeting app in front when recording from the prompt ([#176](https://github.com/adamclark64/figg/issues/176)) ([66f3842](https://github.com/adamclark64/figg/commit/66f3842d280dccfb4c0e5da082b44c0bf3242b02)), closes [#169](https://github.com/adamclark64/figg/issues/169)
* **dictation:** keep quick taps, first words and long dictations ([#175](https://github.com/adamclark64/figg/issues/175)) ([37c71cb](https://github.com/adamclark64/figg/commit/37c71cbccd47a63c6b6173d09607a1a780893fc0))

## [0.23.0](https://github.com/adamclark64/figg/compare/v0.22.3...v0.23.0) (2026-11-28)


### Features

* **dictation:** leave out um, uh and repeated words ([#167](https://github.com/adamclark64/figg/issues/167)) ([0312f9e](https://github.com/adamclark64/figg/commit/0312f9e03d3692df335ac6c3734d6b8195515769)), closes [#166](https://github.com/adamclark64/figg/issues/166)
* **dictation:** type marks and line breaks when you say them ([#144](https://github.com/adamclark64/figg/issues/144)) ([a3f7ec2](https://github.com/adamclark64/figg/commit/a3f7ec2336d3cdff0f46f277db881865592cebfa))
* **mcp:** let claude read figg meetings through a local mcp server ([#165](https://github.com/adamclark64/figg/issues/165)) ([cc877b0](https://github.com/adamclark64/figg/commit/cc877b0d1524fb0569cb40294c71c940171c811c))

## [0.22.3](https://github.com/adamclark64/figg/compare/v0.22.2...v0.22.3) (2026-11-25)


### Bug Fixes

* **window:** cap the sidebar width so a bad restored layout cannot fill the window ([#161](https://github.com/adamclark64/figg/issues/161)) ([7feb504](https://github.com/adamclark64/figg/commit/7feb504276106e760fb3cdc869a071787b76c6e7))

## [0.22.2](https://github.com/adamclark64/figg/compare/v0.22.1...v0.22.2) (2026-11-25)


### Bug Fixes

* **startup:** draw the main window before slow startup steps and report where launch stalls ([#158](https://github.com/adamclark64/figg/issues/158)) ([487430c](https://github.com/adamclark64/figg/commit/487430c003e71327b247d5cfa257ccd2cf5df187))
* **startup:** show the main window before the rest of startup runs, with a banner for a stuck step ([#160](https://github.com/adamclark64/figg/issues/160)) ([43354bd](https://github.com/adamclark64/figg/commit/43354bd2eaa2c381f1cd657fe6e98bf797bf78cf))

## [0.22.1](https://github.com/adamclark64/figg/compare/v0.22.0...v0.22.1) (2026-11-24)


### Bug Fixes

* **permissions:** add calendars row and offer fix when allow does nothing ([#149](https://github.com/adamclark64/figg/issues/149)) ([151e77c](https://github.com/adamclark64/figg/commit/151e77c76b3616ccd3f9653fa4743d6039f42e4c))

## [0.22.0](https://github.com/adamclark64/figg/compare/v0.21.0...v0.22.0) (2026-11-23)


### Features

* **site:** add an office cat to the landing page room ([#146](https://github.com/adamclark64/figg/issues/146)) ([e13ee96](https://github.com/adamclark64/figg/commit/e13ee9680c6e4f74dabb823c4e7eace7364123da)), closes [#145](https://github.com/adamclark64/figg/issues/145)

## [0.21.0](https://github.com/adamclark64/figg/compare/v0.20.0...v0.21.0) (2026-11-23)


### Features

* **meeting-apps:** name speakers on google meet, teams and slack calls ([#140](https://github.com/adamclark64/figg/issues/140)) ([639549a](https://github.com/adamclark64/figg/commit/639549a6bea505539f0367d473cd21395228f20e))
* **transcript:** show where each speaker name came from ([#142](https://github.com/adamclark64/figg/issues/142)) ([#143](https://github.com/adamclark64/figg/issues/143)) ([755b34c](https://github.com/adamclark64/figg/commit/755b34cac315e0d50d179ef87003241d7b916887))

## [0.20.0](https://github.com/adamclark64/figg/compare/v0.19.2...v0.20.0) (2026-11-22)


### Features

* **transcription:** skip your mic while you are muted on Zoom ([#133](https://github.com/adamclark64/figg/issues/133)) ([fce6cd6](https://github.com/adamclark64/figg/commit/fce6cd620418c4fc55bd418bb1b59c3ec852607b))
* **update:** show what's new in an update before you install it ([#139](https://github.com/adamclark64/figg/issues/139)) ([7ee716e](https://github.com/adamclark64/figg/commit/7ee716e35a4ff212c58a12761811274860e4e4d1))

## [0.19.2](https://github.com/adamclark64/figg/compare/v0.19.1...v0.19.2) (2026-11-20)


### Bug Fixes

* **transcription:** run parakeet predictions one at a time ([#123](https://github.com/adamclark64/figg/issues/123)) ([94d9622](https://github.com/adamclark64/figg/commit/94d9622056a0a8853f21e98f06fe1b50328d8c4d))

## [0.19.1](https://github.com/adamclark64/figg/compare/v0.19.0...v0.19.1) (2026-11-20)


### Reverts

* **dictation:** pull ai cleanup to keep dictation fast ([#121](https://github.com/adamclark64/figg/issues/121)) ([c003fae](https://github.com/adamclark64/figg/commit/c003faeee9393eca5be91f5d061c7f6249bc36c9))

## [0.19.0](https://github.com/adamclark64/figg/compare/v0.18.0...v0.19.0) (2026-11-19)


### Features

* **export:** save a meeting as a Markdown file with its transcript ([#119](https://github.com/adamclark64/figg/issues/119)) ([3751338](https://github.com/adamclark64/figg/commit/37513385441b3ba063d80d855c4622e45d27a2f4))
* **factory:** add the factory skills and design-critic agent ([#109](https://github.com/adamclark64/figg/issues/109)) ([359134d](https://github.com/adamclark64/figg/commit/359134d1a40b1d67c48748a919ae4217bab67ffe))


### Bug Fixes

* **permissions:** one permissions screen that fixes stuck entries ([#68](https://github.com/adamclark64/figg/issues/68)) ([de3221a](https://github.com/adamclark64/figg/commit/de3221ac0af7f897f4b06d039424780fa2c8d71b))

## [0.18.0](https://github.com/adamclark64/figg/compare/v0.17.0...v0.18.0) (2026-11-19)


### Features

* **dictation:** add optional ai cleanup, use raw text and process again ([#104](https://github.com/adamclark64/figg/issues/104)) ([ac7f65d](https://github.com/adamclark64/figg/commit/ac7f65d25d37d569e4b33c1398f0bc78504889a9)), closes [#41](https://github.com/adamclark64/figg/issues/41)
* **dictation:** drop self-corrections and format spoken lists ([#105](https://github.com/adamclark64/figg/issues/105)) ([39f1a4a](https://github.com/adamclark64/figg/commit/39f1a4ab1f7b7b11355c6df638afaaf0c45bbf80)), closes [#94](https://github.com/adamclark64/figg/issues/94)
* **site:** add google analytics for traffic, downloads and scene play ([#66](https://github.com/adamclark64/figg/issues/66)) ([c0f5a1d](https://github.com/adamclark64/figg/commit/c0f5a1d3f804f56f15c8bc9018f933f18f8ecc51)), closes [#63](https://github.com/adamclark64/figg/issues/63)

## [0.17.0](https://github.com/adamclark64/figg/compare/v0.16.0...v0.17.0) (2026-11-18)


### Features

* **dictation:** spring the dictation box open from a pill ([#64](https://github.com/adamclark64/figg/issues/64)) ([a7a2f4f](https://github.com/adamclark64/figg/commit/a7a2f4f7b1823e56486f1bf6754211e7c90b2769))

## [0.16.0](https://github.com/adamclark64/figg/compare/v0.15.0...v0.16.0) (2026-11-18)


### Features

* **dictation:** fade the dictation box in and out ([#60](https://github.com/adamclark64/figg/issues/60)) ([4cbd747](https://github.com/adamclark64/figg/commit/4cbd747a2db77661c123750fee0cac7e2a529430))
* **menu-bar:** add Settings… to the menu bar menu ([6e20883](https://github.com/adamclark64/figg/commit/6e20883fdd5960359bff15f4cf705a6550694ecb))
* **notes:** write enhanced notes onto the page smoothly ([6e20883](https://github.com/adamclark64/figg/commit/6e20883fdd5960359bff15f4cf705a6550694ecb))
* **ui:** animate tab switches, banners and new transcript lines ([6e20883](https://github.com/adamclark64/figg/commit/6e20883fdd5960359bff15f4cf705a6550694ecb))


### Bug Fixes

* **dictation:** open Settings from the dictation pill's gear ([6e20883](https://github.com/adamclark64/figg/commit/6e20883fdd5960359bff15f4cf705a6550694ecb))
* **menu-bar:** close the menu bar menu after choosing an item ([6e20883](https://github.com/adamclark64/figg/commit/6e20883fdd5960359bff15f4cf705a6550694ecb))
* **settings:** wrap help text so the settings pane fits its window ([85d923a](https://github.com/adamclark64/figg/commit/85d923a341416eb805a51edb91353274d0eca920))
* **ui:** draw the Record and Ask figg buttons from the theme ([85d923a](https://github.com/adamclark64/figg/commit/85d923a341416eb805a51edb91353274d0eca920))

## [0.15.0](https://github.com/adamclark64/figg/compare/v0.14.0...v0.15.0) (2026-11-18)


### Features

* **dictation:** turn dictation on by default with right option and ⌃⌥⌘V ([#54](https://github.com/adamclark64/figg/issues/54)) ([ff849b5](https://github.com/adamclark64/figg/commit/ff849b5e6658331cebc05cb5f06a5e6c66c82deb))
* **dictation:** use softer start and stop sounds by default ([#55](https://github.com/adamclark64/figg/issues/55)) ([571ab84](https://github.com/adamclark64/figg/commit/571ab849cc1ccc72f6af14b53c7593e88cd56775))


### Bug Fixes

* **update:** keep macOS permissions across updates ([#56](https://github.com/adamclark64/figg/issues/56)) ([a5830e2](https://github.com/adamclark64/figg/commit/a5830e2cc2da2716423ea639fe956eed6ca7bffd))

## [0.14.0](https://github.com/adamclark64/figg/compare/v0.13.0...v0.14.0) (2026-11-18)


### Features

* **dictation:** add a shortcut that types the last dictation again ([#52](https://github.com/adamclark64/figg/issues/52)) ([988f6b0](https://github.com/adamclark64/figg/commit/988f6b08ecf4759dc0dad4430c3958e86b0ed2d1)), closes [#47](https://github.com/adamclark64/figg/issues/47)
* **dictation:** play a sound when listening starts, stops or cancels ([#51](https://github.com/adamclark64/figg/issues/51)) ([431a44a](https://github.com/adamclark64/figg/commit/431a44a1705f41f2742ab97a01cdc9f786e4a4e1)), closes [#43](https://github.com/adamclark64/figg/issues/43) [#49](https://github.com/adamclark64/figg/issues/49)

## [0.13.0](https://github.com/adamclark64/figg/compare/v0.12.0...v0.13.0) (2026-11-16)


### Features

* **dictation:** type into any app by holding or tapping a key ([#45](https://github.com/adamclark64/figg/issues/45)) ([322347e](https://github.com/adamclark64/figg/commit/322347e9e6ab385bb0a5529a1836630174931ad8))

## [0.12.0](https://github.com/adamclark64/figg/compare/v0.11.1...v0.12.0) (2026-11-15)


### Features

* **update:** add check for updates to the menu bar and app menus ([#38](https://github.com/adamclark64/figg/issues/38)) ([a852855](https://github.com/adamclark64/figg/commit/a852855d992c75fd28fbbdabc385c3a9670622fa))

## [0.11.1](https://github.com/adamclark64/figg/compare/v0.11.0...v0.11.1) (2026-11-15)


### Performance Improvements

* cut figg's energy use during and right after a call ([#36](https://github.com/adamclark64/figg/issues/36)) ([15a63d8](https://github.com/adamclark64/figg/commit/15a63d8b213682c6bb1c37c40e0eb8488cf84d07)), closes [#27](https://github.com/adamclark64/figg/issues/27)

## [0.11.0](https://github.com/adamclark64/figg/compare/v0.10.0...v0.11.0) (2026-11-15)


### Features

* **notes:** open meetings on the enhanced notes when they exist ([8638eea](https://github.com/adamclark64/figg/commit/8638eeae9e9ffe49e84ddbf81f252286e136ced4))
* **recording:** pause and resume a recording ([#35](https://github.com/adamclark64/figg/issues/35)) ([8638eea](https://github.com/adamclark64/figg/commit/8638eeae9e9ffe49e84ddbf81f252286e136ced4)), closes [#31](https://github.com/adamclark64/figg/issues/31) [#32](https://github.com/adamclark64/figg/issues/32) [#33](https://github.com/adamclark64/figg/issues/33)
* **update:** check for updates every few hours and after wake ([#29](https://github.com/adamclark64/figg/issues/29)) ([3d2030c](https://github.com/adamclark64/figg/commit/3d2030cab05115590aac84e1b5ec565d2c03f65d))
* **widget:** save widget screenshots into the meeting's notes ([8638eea](https://github.com/adamclark64/figg/commit/8638eeae9e9ffe49e84ddbf81f252286e136ced4))

## [0.10.0](https://github.com/adamclark64/figg/compare/v0.9.0...v0.10.0) (2026-11-14)


### Features

* **api:** send bug reports through figg's own API ([#23](https://github.com/adamclark64/figg/issues/23)) ([dbe438e](https://github.com/adamclark64/figg/commit/dbe438e90bb8af9cd60254447e97fbc66795e476))
* **site:** make the agent setup line a single link ([4d7f167](https://github.com/adamclark64/figg/commit/4d7f1679d3a807df271d3a036eacad9926c2a5a7))
* **site:** play the office music from a radio on the window sill ([#19](https://github.com/adamclark64/figg/issues/19)) ([5f72ee2](https://github.com/adamclark64/figg/commit/5f72ee28156f9ef10f2fff14a8812f4969c40de9))
* **transcription:** name speakers on zoom calls from zoom's window ([#28](https://github.com/adamclark64/figg/issues/28)) ([081120d](https://github.com/adamclark64/figg/commit/081120d98e40cf81ec3a5d828ba7d182debf7c41))

## [0.9.0](https://github.com/adamclark64/figg/compare/v0.8.0...v0.9.0) (2026-11-12)


### Features

* **site:** bring the office music back behind a speaker icon ([#15](https://github.com/adamclark64/figg/issues/15)) ([451fd92](https://github.com/adamclark64/figg/commit/451fd92499957c4ed6a155ce6e4b1416b2b03898))

## [0.8.0](https://github.com/adamclark64/figg/compare/v0.7.0...v0.8.0) (2026-11-12)


### Features

* **update:** only install updates signed with the release key ([#13](https://github.com/adamclark64/figg/issues/13)) ([ee778d4](https://github.com/adamclark64/figg/commit/ee778d4d1191b9c244c5da7717634a124beb1929))

## [0.7.0](https://github.com/adamclark64/figg/compare/v0.6.0...v0.7.0) (2026-11-12)


### Features

* **feedback:** report a bug with no setup, and paste screenshots ([#7](https://github.com/adamclark64/figg/issues/7)) ([453480d](https://github.com/adamclark64/figg/commit/453480ded1382a1f59ffe38a434c8fc38dd72388))
* first public release ([1a241ed](https://github.com/adamclark64/figg/commit/1a241ed04fab257013259bdaccb6a0a0364b50ca))


### Bug Fixes

* **export:** keep a stored secret when the keychain refuses a save ([#10](https://github.com/adamclark64/figg/issues/10)) ([7f3e6fd](https://github.com/adamclark64/figg/commit/7f3e6fd9574a801b7236b5a08980b7ee0b1dd9cf))
* **ui:** make the fig newton the default loader again ([#4](https://github.com/adamclark64/figg/issues/4)) ([73f570c](https://github.com/adamclark64/figg/commit/73f570c1964bc229153a81713ccb6e338cb80d03))

## 0.6.0


### Features

* **site:** add a 3d fig newton to the landing scene
* **ui:** make the spinning fig the loader everywhere

## 0.5.2


### Bug Fixes

* **ui:** keep the chip loader's hop inside the chip

## 0.5.1


### Bug Fixes

* **update:** check for updates on the download store

## 0.5.0


### Features

* **ui:** use the 3D fig newton on the status chips too

## 0.4.0


### Features

* **ui:** add a 3D fig newton loader to every loading state

## 0.3.0


### Features

* **ui:** add a floating recording widget with clipboard screenshots
* **ui:** make action item checkboxes checkable and saved

## 0.2.0


### Features

* **llm:** add OpenRouter and other OpenAI-compatible model providers


### Bug Fixes

* **site:** serve the dmg download from vercel blob

## 0.1.0


### Features

* show a live audio waveform while recording
* **site:** add 3D landing page


### Bug Fixes

* **transcription:** drop mic echoes of call audio in the final pass

## 0.0.1


### Features

* figg 0.0.1
