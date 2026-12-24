# Tick task-specific agent reference

Read the relevant sections when required by [repository guidance](../AGENTS.md)
and [project guidance](../AGENTS.project.md). These sections were relocated from
those files during the December 24, 2026 harness maintenance pass; their rule
bodies are preserved, with relative Markdown links adjusted for this location.
Plain file paths are relative to the repository root unless stated otherwise.

Current scope, safety requirements and owner direction in the guidance files
still control. A dated receipt or prior approval is evidence only and never
authorizes a new action. Verify current code and live state before new claims.

## Current product phase
As of October 27, 2026, Don confirms the Watch screen-clearance sprint is complete after accepting build 41 on his Watch. Prior acceptance and delete-confirmation follow-ups remain closed on owner confirmation. Do not infer additional tests, battery measurements, accessibility observations, or a release from that confirmation; new requests and reported regressions are follow-up work.

Current scope:
- space capture with local JSON persistence plus CloudKit synchronization
- Today, Spaces, Auto Ticks, and Summaries tabs
- duration-only manual time entry
- session detail review and title/notes/space editing, plus date/start/end/duration/source corrections for stopped Ticks
- space detail review with space-scoped session lists, session deletion, archive/restore actions, and voice memos
- Auto Ticks foundation with opt-in Core Location permission, current-location rule creation, rule edit/delete, and region-monitoring service boundary
- WidgetKit foundation with Home Screen and Lock Screen widgets plus App Intent-powered Start/Stop actions where supported
- Apple Watch capture: select an existing Space, Start/Pause/Resume/Stop with the shared CloudKit snapshot
- daily, weekly, monthly, yearly, and lifetime summaries
- space report drill-down from Summaries, adjustable inclusive dates, recorded-description totals, daily sessions, and native text sharing with optional notes
- JSON persistence in the Tick App Group container with CloudKit sync between the iPhone/iPad app and widget actions

Explicitly out of scope for this phase:
- custom authentication, Live Activities, billing, file exports, map search, route capture, location history, and transcription

## Architecture snapshot
App entry and navigation:
- `TickApp` opens `ContentView`.
- `ContentView` owns a root `TickViewModel` and presents a `TabView` with Today, Spaces, Auto Ticks, and Summaries.

Core models:
- `TickProject`: project identity, name, creation date, archive flag.
- `TimeSession`: project link, optional timer dates, optional manual duration, title, notes, source, and creation date.
- `AutoTickRule`: project link, location coordinate, radius, enabled state, and arrival/departure behavior.
- `VoiceMemo`: space link, audio file name, duration, title, and created/updated dates.
- `SessionEntrySource`: distinguishes timer-created, manual, and Auto Tick sessions.

State and operations:
- `TickViewModel` is main-actor isolated because it owns SwiftUI-observed state.
- Project/session mutations live on the view model, not inside SwiftUI view bodies.
- Auto Tick rule mutations and arrival/departure decisions live on the view model.
- Auto Tick rule updates/deletes must persist through `TickDataStore` and refresh monitored regions.
- `TickSummaryCalculator` handles daily, weekly, monthly, yearly, and lifetime duration aggregation.
- `TickSpaceReport` builds read-only space reports and share text. Reports count full session durations by recorded date, matching summary attribution; they do not split overnight sessions. Date ranges include both selected calendar dates.
- Widget App Intents use `TickWidgetActionStore` for small shared-data mutations.
- Voice memo recording, playback, metadata, and audio-file persistence are coordinated through the view model and voice memo stores.

Persistence:
- `TickDataStore` is an actor-backed JSON store.
- The store reads/writes off the main actor and uses atomic writes.
- Saved file path: App Group `group.dn.tick` / Tick / tick-data.json, with one-time migration from the old Application Support path.
- `TickCloudSyncStore` synchronizes the full snapshot with the private CloudKit
  `TickSnapshotV1` / `snapshot-v1` record in `iCloud.dn.tick`.
- The snapshot and its server acknowledgment form an atomic durable outbox.
  `TickCloudMerge` performs a three-way merge, preserves deletion tombstones,
  makes Stop terminal and resolves simultaneous starts to at most two active sessions in different Spaces.
- Legacy iCloud KVS snapshots are imported one way when binding the account.
  `TickICloudSyncStore` remains for compatibility/testing; the default app no longer
  publishes timer snapshots to KVS. Do not restore the old timestamp-only policy.
- Widget actions use the same CloudKit store and local App Group cache.
- The Watch uses `TickCloudClientStore` from TickCore, with a separate atomic
  Application Support cache and acknowledgment per CloudKit environment. It
  shares the same transport, merge rules, and timer mutations with other clients.
- WatchConnectivity carries replaceable refresh hints only; CloudKit remains
  authoritative. Never execute timer commands on both transport paths.
- Watch elapsed time uses native date-based Text rendering. Do not add repeating
  background work, workouts, extended runtime sessions, or continuous polling.
  Sync on foreground entry, actions, and system-delivered change notifications;
  only pending edits get three bounded retries while the app is active.
- Widget snapshots are stored separately as `tick-widget-snapshot.json` in the same App Group container.
- Keep widget shared storage small. Widgets should render from `TickWidgetSnapshot`, not from broad SwiftUI view-model state.
- Voice memo metadata is stored separately from the main Tick snapshot, with audio files in the App Group container and iCloud document storage when available.

Location architecture:
- `AutoTickLocationService` is the only type that owns `CLLocationManager`.
- SwiftUI views must not talk to `CLLocationManager` directly.
- Auto Ticks uses current location only to create a rule and region monitoring for enabled saved rules where permission allows.
- Do not add continuous GPS polling unless a future feature explicitly requires it and documents the battery/privacy tradeoff.

## Version display convention

- Show a read-only Version row in system Settings under Apps > Ticks, formatted `version (build)`.
- The build generates `Settings.bundle/Root.plist` from the processed app Info.plist; no first launch or UserDefaults value is required.
- Keep app, widget, and Watch versions aligned in `Tick.xcodeproj/project.pbxproj`, and increment the build number for each changed build delivered to devices. Install the same artifact on iPhone and iPad.
- Verify the built app, widget, and Settings row agree before delivery.

## Build/run notes
- Project: `Tick.xcodeproj`
- Scheme: `Tick`
- Target platform: iOS Simulator
- Watch scheme: `TickWatch`, watchOS 26 or later; see `docs/WATCH_APP.md`
- CI uses Xcode 26.6 and an explicitly selected iOS Simulator 26.5 runtime. Build, unit, UI smoke, and full UI phases use the same `Scripts/ci.sh` command locally and on GitHub.
- Build warnings should be treated as failures.

## Future release validation reference

The current scope is owner-confirmed complete. Use these procedures when a future release is requested; they are not a remaining acceptance queue.

- Run a signed build on Don iPhone before release checks that depend on system services.
- Verify Auto Tick permission prompts, current-location rule creation, and region arrival/departure behavior on device.
- Verify Home Screen and Lock Screen widget Start/Stop actions against the shared App Group store.
- Verify voice memo record/play/rename/delete with relaunch persistence.
- Verify CloudKit sync between iPhone and iPad for spaces, sessions, Auto Tick rules, and widget-started sessions.
- Re-check VoiceOver reading order, large Dynamic Type, and light/dark contrast before submission.

## Current closeout

- The Watch screen-clearance sprint is closed at Don's request on October 27, 2026; build 41 is installed and visually accepted on his Watch.
- The signed Watch build passed without warnings on Xcode 26.6, and both Watch UI tests passed on Xcode 27/watchOS 27. Full local or hosted CI success is not claimed. See `docs/WATCH_APP.md` for the dated evidence and validation limits.
- Additional validation or UI coverage belongs to separately requested future work.
