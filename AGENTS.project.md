# AGENTS.project.md

# Tick Project Guide for Agents

## Task-specific reference

Read the matching sections of [the agent reference](docs/AGENT_REFERENCE.md)
before work in that area. Relocated contracts remain mandatory. Dated acceptance
is historical evidence, not a new validation queue or release authorization.

| Work | Reference sections |
| --- | --- |
| Product scope or prior acceptance | Current product phase; Current closeout |
| Navigation, models, timers, persistence, CloudKit, widgets, Watch, location or voice memos | Architecture snapshot |
| Device delivery, versions, build or release checks | Version display convention; Build/run notes; Future release validation reference |

The shared Apple target guide in `AGENTS.md` owns current local compilers and
destinations; historical command examples do not override it.

## Product intent
Tick is a lightweight timekeeping app for people who want a quick record of how long spaces actually take.

The first product goal is effortless capture: starting and stopping time should be immediate, while titles, notes, and missed time can be added later through lightweight manual entry.

Success for the current phase means the app can create spaces, capture up to two active timer sessions in different Spaces, add manual time, summarize recorded time, and preserve local data between launches.

For product language only, the app is space-centric: users measure time for a Space. The internal model type is still `TickProject`.

## Concurrency rules
- Keep UI-observed state on `TickViewModel`.
- Keep file IO inside `TickDataStore`.
- Keep Core Location delegate work inside `AutoTickLocationService`.
- Keep pure value models and summary helpers `nonisolated` so Codable and calculations can run outside the main actor.
- Do not add broad `@MainActor` annotations to persistence or model types to silence warnings.

## Auto Ticks privacy rules
- Auto Ticks is opt-in.
- Do not request location permission before the user opens Auto Ticks or tries to use current location.
- Do not monitor locations until at least one rule exists and is enabled.
- Explain location use in plain language before permission prompts.
- Denied or restricted location permission must leave the app usable and must not crash.
- Do not store route history, visit history, or raw location samples beyond saved rule coordinates.

## Accessibility requirements
Accessibility is part of every user-facing change.

Current implementation includes:
- semantic buttons, pickers, forms, lists, and tab labels
- accessibility labels/hints for timer actions, space selection, manual entry, space creation, active elapsed time, session rows, session editing, and Auto Tick rule creation
- visible "Manual" and "Auto" badges with spoken source descriptions
- Dynamic Type-friendly SwiftUI text styles for major labels and timer readouts

Reference checks for a future submission (not outstanding current closeout tasks):
- VoiceOver reading order across all four tabs
- large Dynamic Type behavior in Today cards and manual-entry form
- light/dark contrast for material-backed timer and session rows

## Behavior invariants
- Starting a timer must not require a form.
- At most two active timer sessions may exist at a time, one per Space. Paused sessions occupy a slot.
- A manual session uses `manualDuration` as its source of truth.
- Timing corrections are drafts until Save; active or paused Ticks must be stopped first. End/duration edits preserve recorded pause time, source conversions stay completed, and stale timing edits are rejected.
- A timer session duration is derived from `startedAt` and `endedAt`.
- A running session uses `Date.now - startedAt` only for display; elapsed time is not stored continuously.
- Local data should survive app relaunches.
- iCloud sync must preserve the same space/session/Auto Tick snapshot across iPhone and iPad when both devices use the same Apple ID and have iCloud enabled.
- CloudKit uses `TickCloudMerge` and optimistic record-version saves. Preserve offline edits, deletion tombstones, terminal Stop, and account separation.
- Widget Start must not create a duplicate active session in a Space or exceed two active sessions.
- Widget Stop must target the Tick shown in its snapshot; with two active Ticks, widgets open Today to choose rather than stopping ambiguously.
- Widget snapshots store dates and totals, not constantly changing elapsed time.
- Lock Screen widgets use the same snapshot as Home Screen widgets and derive compact elapsed text from `activeStartedAt`.
- Lock Screen accessory rectangular may show Start/Stop buttons where WidgetKit supports App Intent buttons; compact families should still be readable as tap-to-open widgets when direct actions are unavailable.
- Auto Tick arrival must not create a duplicate active session.
- Auto Tick departure must stop only the active Auto Tick session associated with that rule.
- Auto Tick departure must not stop timer-created or manual sessions.
- Deleting an Auto Tick rule must remove its monitored geofence without deleting existing sessions.
- Deleting a session must not delete its project or Auto Tick rules; active sessions must be stopped before they can be deleted.
- Deleting a Tick from a Space requires confirmation. Cancel leaves the Tick and its recorded time unchanged.
- Archiving a space removes it from active capture lists without deleting its sessions, Auto Tick rules, or voice memos.
- Voice memo recording is space-scoped and unavailable for archived spaces.

## UX rules
- Use plain, playful Tick language: Start Tick, Stop Tick, Add Time, Today's Ticks.
- Keep capture lightweight before adding detail-heavy flows.
- Prefer Apple-native controls over custom controls.
- Keep archived spaces visible enough to restore or review their history, while keeping active capture focused on unarchived spaces.

## Coding conventions
- Stay Apple-native. Do not add third-party dependencies.
- Keep SwiftUI views declarative and small.
- Keep business rules in view models, services, or pure helpers.
- Add tests for non-trivial duration, summary, or persistence behavior.

## Output expectations per patch
Provide:
- Summary of change
- Files modified
- Any migration considerations
- Commit message suggestion
- Accessibility notes for user-facing work: added, verified, missing, or not applicable

## ProjectPilot integration

`Package.swift` exports selected `Tick/WidgetSupport` sources as `TickCore` for
ProjectPilot's Mac client. The iOS targets still compile the same files directly.
Keep the portable sources free of UIKit and app-global UI state. `TickTimerMutation`
provides Mac/widget Start/Stop and the app's paused Stop date calculation. Its
`TickCoreTests` run with `swift test -Xswiftc -warnings-as-errors`.

The Mac controls use the existing container and wire format. They preserve fields
outside their editing scope, including Auto Tick rules. Review paired changes in
both repositories. No data reset or KVS rollback is part of this integration.
Physical widget Stop propagation was unresolved at historical checkpoint `4e84aa9`.
Don's October 18 confirmation closes the current follow-up; builds and unit tests
alone must still not be presented as independent physical-device proof.

## CI reliability and local validation

- For ordinary changes, start with the narrowest relevant build, unit test or UI check. Expand for shared behavior, persistence, startup or release risk. Documentation and local tool-selection helper changes need scoped structural/contract checks; they do not require an application rebuild solely to repeat CI.
- Use `bash Scripts/local-check.sh <command> [args...]` for local checks. It selects the fixed local Xcode 27.0 (27A266a), rejects conflicting compiler selections, and never installs or switches global tools. Use the shared Apple target helper for concrete destinations. Hosted CI baselines remain separate.
- GitHub keeps Xcode 26.6 and Simulator 26.5. Its strict `ci.sh` may reject the local Xcode 27 compiler; this is a documented baseline difference. Do not switch local compilers or create a fresh simulator automatically. Historical matched-CI reproduction must be explicitly requested and scoped separately; keep existing hosted checks intact.
- Run the complete affected suites when changing build/test workflow behavior, test harnesses or shared fixtures, or when reproducing a hosted failure. Full local CI is not a blanket prerequisite for every edit. Keep GitHub CI enabled and all existing suites/assertions; a focused pass is not a full-suite pass.
- Check installed tools and equivalent capabilities before proposing a download. Do not install or switch global tools merely to obtain exact CI parity for an unrelated change. Report local compiler/runtime/browser/OS differences and checks not run; only observed GitHub results establish hosted CI success.
- Keep clean build-for-testing, unit tests, UI smoke tests, and the full UI suite visible as distinct phases. The same built artifacts are used for test phases; preserve warnings as errors and test assertions.
- Pushes to `main` and pull requests run one fast gate: build, unit tests, TickCore tests, and the representative UI smoke suite. The full UI suite runs only on manual dispatch so ordinary changes do not build and test the same app twice.
- Named UI fixtures may establish preconditions for one behavior under test. They must be DEBUG-only, deterministic, validated by unit tests, and require both reset and cloud-isolation launch arguments. Keep at least one true UI path for each core creation/persistence journey; do not replace the behavior under test with fixture data.
- Changes to UI/harness/CI build/test behavior require the full relevant suite, including deletion confirmation and cancel behavior. A focused test or unit-only pass does not establish full CI success.
- Date fixtures must use an explicit calendar/timezone consistently. UI helpers must replace text deterministically and verify the value, wait for observable readiness, and isolate cloud/Keychain dependencies when those services are not the subject of the test.
- Treat zero-step account/payment/spending-limit failures as unavailable execution evidence. Diagnose the job annotation before changing application code. Keep deployment failures separate from build/test failures.
- Prose-only pushes skip expensive CI; optional pull-request checks still run. New pushes cancel superseded runs of this workflow on the same ref. Never disable CI or weaken assertions to make a run green.
