# Repository guidelines

This package is the event bus shared by every service in the organization. Read this before
changing anything.

## What this package is

- One product, `Events`: the bus, the `Event` and `EventHandler` protocols, middleware, and the
  `EventTransport` protocol with its built-in in-memory transport.
- Broker transports live in their own packages and depend on this one by tag. Nothing
  broker-specific belongs here.
- Every event travels in a CloudEvents 1.0 envelope. Envelopes are stored in brokers and read by
  other services, so a change to the envelope or its header mapping is a change to the wire
  format: it needs a migration story, not just a new release.
- The `EventTransport`, `EventMiddleware` and `EventSubscriber` protocols are implemented by other
  packages, so any change to them breaks those packages. Their async closure parameters spell
  `nonisolated(nonsending)` explicitly, so the requirement reads the same whatever the
  conformer's language mode. Keep that spelling: this package enables
  `NonisolatedNonsendingByDefault`, so nothing here fails without it, but conformers that
  don't enable the feature would.
- Payloads are JSON with sorted keys and RFC 3339 dates. Like the envelope, that's wire format.
- Public enums are avoided where cases may be added: `EventBusError.Code` is a struct with static
  members, so new codes are additive.

## What does not belong here

- Broker clients, connection configuration, or anything a transport package owns.
- Retries, outboxes, or sagas. A handler's failure is logged and its delivery acknowledged; only
  shutdown leaves a delivery unacknowledged.
- Logging configuration. The bus logs through swift-log's task-local `Logger.current`; the
  application binds it.

## Swift

- Swift 6.3, strict concurrency, `Sendable` everywhere it is meaningful.
- Structured concurrency only: `EventBus.run()` owns every task it starts, through task groups.
- Tests use Swift Testing, laid out like `Sources`, with shared fixtures in
  `Tests/EventsTests/Fixtures`. No test waits on a fixed delay to pass; use `Gate`, `Recorder`
  or `confirmation`.
- Doc comments on every public declaration; the DocC catalog in `Sources/Events/Documentation.docc`
  is the long-form explanation and must build without warnings.
- Use the checked-in `.swift-format`, copied exactly from apple/swift-temporal-sdk at
  `508797b5468dbc532f77c317bf9df0cb3231f5c1`: four-space indentation, 150-column lines,
  and ordered imports. Format all tracked Swift files, including `Package.swift`, and run
  `swift-format lint --strict`. Public documentation remains a repository requirement even
  though this formatter does not enforce it.
- File headers use the compact license format in `.license_header_template`, which the
  soundness check enforces.
- One type per file.

## Releases

- Every pull request carries exactly one label: `⚠️ semver/major`, `🆕 semver/minor`,
  `🔨 semver/patch`, or `semver/none`. The label check blocks merging without one.
- Releases are GitHub Releases, created by the Release workflow: run it by hand on `main` and it
  computes the next version from the labels of the pull requests merged since the last release,
  tags it, and writes the notes from `.github/release.yml`. A major bump, and the first release,
  are cut by hand.
- Before 1.0.0 the API breakage check is off; turn it on in `pull_request.yml` and `main.yml`
  with the 1.0.0 release.
- Consumers pin by tag, never by branch or path.

## CI

The standard library CI from the swift-microservices-architect skill
([A library's CI workflows](https://github.com/swift-microservices/ci#a-library)).
No exceptions.
