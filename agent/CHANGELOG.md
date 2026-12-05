# Changelog

## [0.2.3](https://github.com/Zetesis-Labs/Sebastian/compare/agent-v0.2.2...agent-v0.2.3) (2026-12-05)


### Bug Fixes

* **agent:** give Whisper the wake word as a hint on the clip again ([d710b46](https://github.com/Zetesis-Labs/Sebastian/commit/d710b46ae47752b63726827876ef8cf6678e702a))

## [0.2.2](https://github.com/Zetesis-Labs/Sebastian/compare/agent-v0.2.1...agent-v0.2.2) (2026-12-01)


### Bug Fixes

* **agent:** on the wake clip, cut what does not carry the wake word ([af59973](https://github.com/Zetesis-Labs/Sebastian/commit/af5997343bfff157e61a524d79d7e0e6ca0092ad))

## [0.2.1](https://github.com/Zetesis-Labs/Sebastian/compare/agent-v0.2.0...agent-v0.2.1) (2026-12-01)


### Bug Fixes

* **agent:** verify the wake word on the wake clip ([4fa5890](https://github.com/Zetesis-Labs/Sebastian/commit/4fa58909502c77206721247be9453921a33cae0b))

## [0.2.0](https://github.com/Zetesis-Labs/Sebastian/compare/agent-v0.1.13...agent-v0.2.0) (2026-11-06)


### ⚠ BREAKING CHANGES

* **agent:** drop the control plane and the token server

### Features

* **agent:** drop the control plane and the token server ([3f376e7](https://github.com/Zetesis-Labs/Sebastian/commit/3f376e709a23997cab5616ceb01a05eee25dc411))
* **agent:** stop the music by voice ([cbe7e81](https://github.com/Zetesis-Labs/Sebastian/commit/cbe7e81aab09c0af0e98df9b09113f9d2eb33d13))


### Documentation

* move the September snapshots and the July explorations to docs/history ([f41acb0](https://github.com/Zetesis-Labs/Sebastian/commit/f41acb0a6aa50080710336ecccc753b88a21de03))
* the recordings catalogue is gone ([43dfd32](https://github.com/Zetesis-Labs/Sebastian/commit/43dfd32f48ba209a8f2fb453326c03f646a2512e))

## [0.1.13](https://github.com/Zetesis-Labs/Sebastian/compare/agent-v0.1.12...agent-v0.1.13) (2026-11-04)


### Features

* **agent:** announcements in the profile's voice, after a chime ([2d37e8f](https://github.com/Zetesis-Labs/Sebastian/commit/2d37e8f06ae75c6280b7daa0a745381474072616))

## [0.1.12](https://github.com/Zetesis-Labs/Sebastian/compare/agent-v0.1.11...agent-v0.1.12) (2026-11-03)


### Features

* **agent:** add Phonic as a realtime provider ([a66a06b](https://github.com/Zetesis-Labs/Sebastian/commit/a66a06b657270efadb6742cdeb49ba8928faf90a))
* **agent:** talk through the speaker's agent profile ([2e21371](https://github.com/Zetesis-Labs/Sebastian/commit/2e21371f9917c89ae57608c991a4af0d58790855))


### Bug Fixes

* **agent:** keep the audio Phonic's plugin drops before it is ready ([fe979e1](https://github.com/Zetesis-Labs/Sebastian/commit/fe979e17c7008786588bae738ceeddf9321c2692))
* **agent:** treat consecutive user transcripts as one turn ([12ff179](https://github.com/Zetesis-Labs/Sebastian/commit/12ff179a0b0a5b10a471ceea9e82049048c3d55f))

## [0.1.11](https://github.com/Zetesis-Labs/Sebastian/compare/agent-v0.1.10...agent-v0.1.11) (2026-09-25)


### Bug Fixes

* **agent:** accept any request that talks about recording, not only exact phrases ([#62](https://github.com/Zetesis-Labs/Sebastian/issues/62)) ([62293b0](https://github.com/Zetesis-Labs/Sebastian/commit/62293b0e4ff0de71d15e45f1c74168ce4b4b1866))

## [0.1.10](https://github.com/Zetesis-Labs/Sebastian/compare/agent-v0.1.9...agent-v0.1.10) (2026-09-25)


### Bug Fixes

* **agent:** start a recording by voice only when the user asked for it ([#60](https://github.com/Zetesis-Labs/Sebastian/issues/60)) ([39a28ff](https://github.com/Zetesis-Labs/Sebastian/commit/39a28ff28b517034b17f8248d04ba966da347e9c))

## [0.1.9](https://github.com/Zetesis-Labs/Sebastian/compare/agent-v0.1.8...agent-v0.1.9) (2026-09-22)


### Features

* **agent,server:** meeting recordings block C — the agent captures and delivers (RM-12/15/23) ([b992b1f](https://github.com/Zetesis-Labs/Sebastian/commit/b992b1f4ec479eabe3d7028eae2d6962bc75cc16))
* **dashboard,server:** meeting recordings block E — the control room (RM-14/22/23/24/31/40..47) ([3ec5a7b](https://github.com/Zetesis-Labs/Sebastian/commit/3ec5a7b63566e7bbadb05c87f641f33a458a108a))
* **firmware,agent,server:** meeting recordings block F — start and stop by voice (RM-04/05/21) ([d5369d3](https://github.com/Zetesis-Labs/Sebastian/commit/d5369d3ad330723db8806fd09d25ae5a5b549eeb))


### Bug Fixes

* **agent:** the speaker's identity comes from the dispatch metadata, not a fixed esp32-respeaker (RF-12) ([63790f1](https://github.com/Zetesis-Labs/Sebastian/commit/63790f1fa78433616c335b574f1f2250f8349dc6))
* **agent:** transcribe the wake word in Spanish and fail open on non-Latin output ([a972fd3](https://github.com/Zetesis-Labs/Sebastian/commit/a972fd37469037789622c9715e60251d3871d165))
* **firmware,agent:** arm talk-over only when the device declares full duplex ([c4a7ab4](https://github.com/Zetesis-Labs/Sebastian/commit/c4a7ab4d6f630f4bc50714c4ee01b84f1baf6187))


### Documentation

* actualiza la documentación de flota y reuniones ([3417fae](https://github.com/Zetesis-Labs/Sebastian/commit/3417faed895512a17e348b3e435fb10ffd77d7a8))

## [0.1.8](https://github.com/Zetesis-Labs/Sebastian/compare/agent-v0.1.7...agent-v0.1.8) (2026-07-14)


### Features

* **agent:** wake-verify busca "Okay Nabu" en vez de "Sebastián" ([9800936](https://github.com/Zetesis-Labs/Sebastian/commit/98009366959d32fa7721a296b16fc8fb30c26b33))
* wake word "Sebastián" → "Okay Nabu" ([2424a0f](https://github.com/Zetesis-Labs/Sebastian/commit/2424a0f2b4e796a49cb53edf12198117082c1e0f))

## [0.1.7](https://github.com/Zetesis-Labs/Sebastian/compare/agent-v0.1.6...agent-v0.1.7) (2026-07-13)


### Bug Fixes

* **agent:** gatillo del wake-verify robusto — actuar antes de grabar, ventana 8s ([eb18108](https://github.com/Zetesis-Labs/Sebastian/commit/eb18108abdd92de416634cfe2376edb605afe356))
* **agent:** wake-verify con gatillo real — fantasmas de minutos a ~3s ([230085e](https://github.com/Zetesis-Labs/Sebastian/commit/230085eea8dee0b653464deef752c3ddbf461192))

## [0.1.6](https://github.com/Zetesis-Labs/Sebastian/compare/agent-v0.1.5...agent-v0.1.6) (2026-07-13)


### Bug Fixes

* **agent:** el reloj de idle no corre hasta que el device entra en la room ([c962d74](https://github.com/Zetesis-Labs/Sebastian/commit/c962d749f015103b94cbd129507f9cb024608e10))
* **agent:** gracia de join — el idle no cuenta mientras el device pelea por conectar ([2e7fb0d](https://github.com/Zetesis-Labs/Sebastian/commit/2e7fb0dd9f1f4fc0dc91fad4d0cbe991a77efd44))

## [0.1.5](https://github.com/Zetesis-Labs/Sebastian/compare/agent-v0.1.4...agent-v0.1.5) (2026-07-13)


### Features

* **agent:** endpointing por inactividad con cierre device-initiated ([dfb5c75](https://github.com/Zetesis-Labs/Sebastian/commit/dfb5c7551513bc5e80313ac46344416f9d51ce25))
* **agent:** full-duplex talk-over interruptions + immediate device flush ([7787cf3](https://github.com/Zetesis-Labs/Sebastian/commit/7787cf38ce530364dfe7ee1d56f695f4fde2800e))
* **agent:** record the model-input audio per session (_model.wav) ([233be86](https://github.com/Zetesis-Labs/Sebastian/commit/233be86e4b17b4510c3fe602db9295118d6ce91e))
* **agent:** verificación en dos etapas del wake word sobre el pre-roll ([9a7fb3e](https://github.com/Zetesis-Labs/Sebastian/commit/9a7fb3efaaa6bf28452ea31bd819a382495970a6))
* endpointing server-side — el agente decide el fin de la conversación ([6a61a26](https://github.com/Zetesis-Labs/Sebastian/commit/6a61a2684a3a5c81b5298bd05319163564db825c))
* wake word split — recall en placa, precisión en servidor ([3ffa8a4](https://github.com/Zetesis-Labs/Sebastian/commit/3ffa8a426f66c76535b09e7570be4d7cfaec00a8))


### Bug Fixes

* mic micro-cuts — device capture fixes + model-input recording ([ffc0818](https://github.com/Zetesis-Labs/Sebastian/commit/ffc0818a5f46855cf2844f080f99ca134beaf9fa))


### Documentation

* **roadmap:** re-priorización 2026-07-11 (foco altavoz puro) ([9f4621b](https://github.com/Zetesis-Labs/Sebastian/commit/9f4621be3de4b6e06f29287dd031714c2ab15a98))

## [0.1.4](https://github.com/Zetesis-Labs/Sebastian/compare/agent-v0.1.3...agent-v0.1.4) (2026-07-10)


### Features

* **agent:** logs OTLP en token-server y control-plane + paridad de logs en dev ([516e2d4](https://github.com/Zetesis-Labs/Sebastian/commit/516e2d469f70bf81976a0921822917a31e4dee93))
* **agent:** paridad de logs dev↔prod (OTLP en token/control + promtail LiveKit) ([871f888](https://github.com/Zetesis-Labs/Sebastian/commit/871f8882e23e4d624b12e15ab555835e86a74072))

## [0.1.3](https://github.com/Zetesis-Labs/Sebastian/compare/agent-v0.1.2...agent-v0.1.3) (2026-07-09)


### Features

* **agent:** control-plane announce scaffolding (per-session delivery) ([485413f](https://github.com/Zetesis-Labs/Sebastian/commit/485413f4cbcd68394d7747565eabc3aa18e31eff))

## [0.1.2](https://github.com/Zetesis-Labs/Sebastian/compare/agent-v0.1.1...agent-v0.1.2) (2026-07-09)


### Bug Fixes

* cut 0.1.2, superseding the interrupted 0.1.1 release ([b9487f4](https://github.com/Zetesis-Labs/Sebastian/commit/b9487f481520f212e88323d442facf931788a8a3))

## [0.1.1](https://github.com/Zetesis-Labs/Sebastian/compare/agent-v0.1.0...agent-v0.1.1) (2026-07-09)


### Features

* **agent:** configurable realtime provider + Gemini auto-detect language ([55b869f](https://github.com/Zetesis-Labs/Sebastian/commit/55b869fd8a9472faa96a3de8c03e6c6ddb7501da))
* **agent:** multilingual instructions, stop≠farewell, phantom-session signal ([2644538](https://github.com/Zetesis-Labs/Sebastian/commit/2644538fe3a9222f218952d11aab0256c1e04751))
* **agent:** two-sided session recordings (mic + agent voice) ([#9](https://github.com/Zetesis-Labs/Sebastian/issues/9)) ([823cfd5](https://github.com/Zetesis-Labs/Sebastian/commit/823cfd5ea15c78045431716e60536f87f192ed5c))
* operating modes in the web installer + runtime device config ([55a974e](https://github.com/Zetesis-Labs/Sebastian/commit/55a974e7e69ebc9455a6eac30a47e2c3ffadb6b4))


### Bug Fixes

* **agent:** bound the audio queue + retain fire-and-forget tasks (audit [#12](https://github.com/Zetesis-Labs/Sebastian/issues/12), [#2](https://github.com/Zetesis-Labs/Sebastian/issues/2).15) ([58bd7c4](https://github.com/Zetesis-Labs/Sebastian/commit/58bd7c4e428a9c0651d353712631e89ea7c4fad0))
* **agent:** dispatch at most one agent per room ([c05279b](https://github.com/Zetesis-Labs/Sebastian/commit/c05279b4906dd71f8ed6dfb4da9e4ff9fc05dd12))
* **agent:** instant barge-in — no warmup window, interrupt signal, stop≠farewell ([dd6f27a](https://github.com/Zetesis-Labs/Sebastian/commit/dd6f27a58afe95efb8247d7a123811f42aa0ef5c))
* **agent:** nudge race causing zombie thinking + BVC silently dead on self-host ([b12a05c](https://github.com/Zetesis-Labs/Sebastian/commit/b12a05c387fe8b18921e69d44af4142557f7e663))
* **agent:** token server self-heals zombie agent-only rooms ([293b6fb](https://github.com/Zetesis-Labs/Sebastian/commit/293b6fb54bfb173bcea9264e818c6f340a326874))


### Documentation

* Translate all Spanish documentation to English ([84e94d8](https://github.com/Zetesis-Labs/Sebastian/commit/84e94d8a89d2cbe81c266b1ad6d603278500f16d))
* Translate Spanish documentation to English ([0db5a0e](https://github.com/Zetesis-Labs/Sebastian/commit/0db5a0ef09fc13e05713767822c693ae29262f9f))
