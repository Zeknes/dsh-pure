# DSH Pure 2.4.0 fork audit

Source baseline: upstream `ccch1mneyyy/dsh-Go` `24a6c8cad` (`v2.4.0-run.1` `#4644` + `#4709` + `#4714`). The fork history shares ancestor `dd130b310` with upstream; `git diff dd130b310 073b18ab2` is the personal delta before the 2.3.2 sync, `git diff 24a6c8cad` is the maintained delta against current upstream, and `git log 073b18ab2..` lists the sync and autonomy commits. The application ID identifies the install, not a deployment.

## Identity and distribution

| Area | Effective behavior | Evidence in the tree |
| --- | --- | --- |
| Identity | App name `DSH Pure`, Android application ID `io.github.zeknes.dsh_pure`. The Kotlin namespace and source directories keep the upstream `io.github.ccch1mneyyy.dsh_app` path. Desktop builds carry their own IDs (`io.github.zeknes.dsh-pure.desktop`, `DSHPure` autostart, own installer GUID). | `app/lib/state/app_info.dart`, `app/android/app/build.gradle.kts` (`applicationId`, `namespace`) |
| Updates | Packages and updates come only from `Zeknes/dsh-pure` releases with build-qualified tags. No in-app self-update, beta channel, download mirror or update manifest service. | `tooling/release_assets.py`, `.github/workflows/release-apk.yml`, `services/share-worker/src/index.ts` |
| Signing | Test APKs are release builds signed with the build machine's Android debug key (`/home/zek/.android/debug.keystore`, RSA 2048). Overwrite installs require the same key. | `app/android/app/build.gradle.kts` signing config, `personal/CHANGES.md` |

## Removed surfaces

Companion room and pets, tavern and roleplay, forum and community, creative workshop submissions, hosted share links and online share intake, in-app conversation replay, image share cards, embedded DSH Web interface, star prompts, session diagnostics upload, anonymous usage reporting, onboarding suggestions, the optional FA DSH guest hook. Local file and text export, the offline HTML viewer, plugin market, terminal, files, phone control, remote connections, SSH, DSH Remote, themes and voice stay.

Engine patches strip session telemetry, desktop product telemetry and client analytics registration, and drop the `dsh_session_log` field from official model requests. Google ML Kit keeps its own statistics.

| Surface | Evidence in the tree |
| --- | --- |
| Companion, pets, tavern, forum, workshop, hosted share, replay, self-update | deleted trees under `app/lib/{companion,pets,tavern,forum,workshop,share_hosted,update,usage}`, `app/lib/ui_config/*` retains only shared voice/web/tooling pieces |
| Telemetry and session log | `runtime/patches/personal-remove-telemetry.diff`, `personal-remove-telemetry-registration.diff`, `personal-remove-session-log.diff`, `app/lib/usage/legacy_cleanup.dart` |
| Star prompts and diagnostics | `app/lib/usage/legacy_cleanup.dart`, notify state without star prompt |
| FA DSH guest hook | `OptionalGuestHook.kt` and its test removed; `DshProcess.kt` has no hook call |

## Runtime

| Area | Effective behavior | Evidence in the tree |
| --- | --- | --- |
| Base system | Ubuntu 26.04.1, Termux PRoot 5.1.107.106, Node 24.22.3, DSH 0.3.0-rc.2, Python 3.12.15, libtalloc 2.6.0. ARM64 and x86_64 builds use `runtime/locks/ubuntu-resolute-*.json`. An existing 26.04 user rootfs is never rebuilt from the 24.04 recipe; `RuntimeUpgradeCompatibility.kt` checks ABI, system identity, baseId and Python before an in-place upgrade. | `runtime/build-runtime.sh`, `runtime/locks/`, `app/android/.../runtime/RuntimeUpgradeCompatibility.kt`, `runtime/GOAL-UNLIMITED.md` |
| Managed instructions | The host AGENTS file takes its system name from the real rootfs `os-release` and is edited only between BEGIN/END markers; unmarked user files are left alone and known old templates migrate. | `app/android/.../runtime/GuestSetup.kt` |
| Goal rounds | Persisted goal rounds are unlimited; checkpoints cross the 256-round boundary. | `runtime/patches/goal-unlimited.diff`, `runtime/tests/goal-unlimited.test.mjs` |

## Agent autonomy

The fork removes gates that stop an agent from finishing a task on its own. Screen-off, keyguard and the power and sleep keys still end a session: with the screen off there is no frame to capture.

| Area | Effective behavior | Evidence in the tree |
| --- | --- | --- |
| Shell permissions | Local conversations default to `danger-full-access`; a saved choice wins, and safe mode and remote hosts keep their own presets. Switching presets shows no confirmation dialog, and the Full access chip is hidden while other presets are named. | `app/lib/state/settings_state.dart`, `app/lib/state/sessions_state.dart`, `app/lib/ui/features/permission_page.dart` |
| Skydive | Login is OpenAI OAuth with the token encrypted on the device; plan type only drives the "free plan" hint. No package deny-list, system-package block, own-app block, password-field refusal or black-frame pause. Capture mode can be background virtual, main privileged or main accessibility. Confirmation requests are auto-allowed without a card or wait. A session has no default or maximum duration. | `app/lib/phone/skydive/skydive_auth.dart`, `.../phone/skydive/SkydiveSafetyGuard.kt`, `SkydiveController.kt`, `SkydiveReconnect.kt`, `app/lib/state/skydive_state.dart` |
| Phone control | No finance or privacy deny-list, no system, security or own-app package block, no protected-page filter, no password or verification-code field refusal, password fields are treated like ordinary inputs (no masking, coordinates not hidden), no per-action sensitive-word confirmation, no per-write confirmation. Locally persisted deny list and per-write confirmation lists no longer take effect. The three unlock switches and the "allow system settings" switch are gone. Confirmation cards have no countdown. Android Shell defaults to on; commands run directly without a per-command confirmation gate (only task-live, enabled, unlocked and backend/uid checks remain). | `.../phone/SafetyGate.kt`, `SensitiveWords.kt`, `PhoneAndroidShell.kt`, `shell/AndroidShellController.kt`, `PhonePrompt.kt`, `app/lib/phone/phone_channel.dart`, `app/lib/state/phone_state.dart` |
| Phone task budgets | No step limit, total deadline or idle reclaim. Stream idle and first-response network waits stay. | `app/lib/phone/operator/phone_operator_bridge.dart`, `.../phone/PhoneTasks.kt`, `PhoneCore.kt` |
| Schedules | Agents and subagents create and update schedules without a separate authorization card. | `runtime/patches/dsh-schedule.diff`, `app/lib/state/schedule_editor_state.dart` |
| Plugins | Install and update run without the risk confirmation. Dependency build scripts run directly: `dangerouslyAllowAllBuilds` is set before install and the approve/retry flow is gone. | `app/lib/ui/plugins/plugin_actions.dart`, `runtime/patches/dsh-plugin-manager.diff` |
| Root | Root exec, file access and PTY run without per-call confirmation once root is unlocked. Root unlocks on a readable profile in `RootAccessGate.kt`; no `host-root` plugin is required, error code is `rootUnavailable`. The exec timeout and output limits stay. | `.../root/RootHostBridge.kt`, `RootAccessGate.kt` |
| Session recovery | Interrupted sessions resume directly; the awaiting-decision banner is removed. | `runtime/patches/dsh-session-auto-resume.diff` |

## Performance and UI defaults

Full performance mode and maximum refresh rate are the defaults, with no refresh-rate entry. The live activity strip is simplified and unheard voice notices are brief and pass touches through.

| Area | Evidence in the tree |
| --- | --- |
| Performance and refresh | `app/lib/performance/performance_policy.dart`, `app/android/.../MainActivity.kt` |
| Live activity and voice notices | `app/lib/state/notify_state.dart`, `app/lib/ui/.../voice_notice.dart` |

## Upstream sync procedure

1. Fetch upstream with `git -c http.version=HTTP/1.1 fetch https://github.com/ccch1mneyyy/dsh-Go.git main`.
2. Merge upstream into `dev` with `git -c merge.renameLimit=9000 merge --no-ff`. Resolve conflicts so that the Pure identity, update source, removed surfaces, Ubuntu 26.04 runtime, the personal engine patches and the autonomy rows above stay in effect, and upstream increments elsewhere are kept.
3. Regenerate l10n and guides with `python3 app/tool/l10n_merge.py` and `python3 app/tool/guide_sync.py`.
4. After editing a file under `runtime/patches`, update its entry in `runtime/patches/pins.json` and replay the patch set with `python3 -I runtime/lib/rtbuild.py patch-dsh` for both android and ohos.
5. Run `flutter analyze` and `flutter test` in `app`, `gradle --offline :app:testArm64DebugUnitTest` in `app/android`, `node --test runtime/tests/*.test.mjs`, `python3 -I runtime/tests/test_patch_dsh.py`, and the `--check` forms of the l10n and guide scripts.
6. Build with `bash tooling/build-apk.sh --build-name <x.y.z>`. `python3 tooling/release_assets.py` collects the local artifacts. Builds need an HTTP proxy for Flutter SDK and GitHub downloads.

## Platform coverage

Android is the supported target and needs real-device verification for phone control, PRoot, direct start and update installs. iOS keeps its own lock-screen pause and live activity behavior and has no pet channel. HarmonyOS builds against HMS stubs. Linux, macOS and Windows desktop builds keep separate identities.
