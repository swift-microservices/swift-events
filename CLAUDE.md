# Repository guidelines

This package is how every service and module in the organization publishes and handles events.
It is deliberately small. Read this before changing anything.

## What this package is

- One product, `Events`, of four types: `Event`, `EventPublisher`, `EventHandler` and
  `InProcessEventPublisher`.
- It has no dependencies, not Foundation and not swift-service-lifecycle, and stays that way: an
  application target that imports it compiles and links nothing else.
- `EventPublisher` is a protocol, so that a use case holds `any EventPublisher` with no generic
  parameter, as it holds `any Database<Scope>`. A driver conforms to it.
- `EventHandler` is the other protocol. The application writes handlers; a driver delivers a
  topic's events to one.
- There is no subscriber type and no transport protocol here. How a handler comes to be run is a
  driver's own business: `InProcessEventPublisher` takes it with `subscribe(_:)`, and a broker's
  driver ships its own subscriber.
- Drivers for brokers live in their own packages (`swift-events-kafka`, `swift-events-valkey`)
  and depend on this one by tag. Nothing broker-specific belongs here.
- A publisher is bound to one topic when it is built. An event is a key and a payload of bytes.
- The contract is two rules. Publishing returns once every event is taken, and throws
  otherwise. Returning from a handler moves past the event, and throwing hands it over again. A
  change to either rule is a change to the tests first.
- `InProcessEventPublisher` delivers by a direct call on the caller's task, to every subscribed
  handler in turn. It queues nothing, starts no task, and has nothing to run or shut down. A
  handler's error reaches the caller as it was thrown. A batch published while no handler is
  subscribed is dropped, not an error.
- There is no error type here. `publish` throws whatever kept an event from being taken, a
  broker client's error or a handler's, because the caller does the same with every error: it
  keeps the batch and publishes again.

## What does not belong here

- An error type of any kind: not one that wraps a driver's or a handler's error, not an error
  code, and not one for publishing with no handler subscribed.
- A dependency of any kind, swift-service-lifecycle included. A driver that needs a running
  loop is a `Service` in its own package.
- A transport protocol, a subscriber front type, or a type generic over either. They were tried
  and removed: use cases must not carry a generic parameter, and the layers added nothing.
- A topic, partition, offset or header on `Event`. Where an event sits is the driver's business.
- Payload encoding or typed events. The application encodes and decodes.
- An outbox or its relay. Those are the application's.
- Closure overloads beside `EventHandler`. A handler is a type.
- A queue or a background task in the in-process publisher. An event waits in the caller's
  outbox and nowhere else.

## Swift

- Swift 6.3, strict concurrency, `Sendable` everywhere it is meaningful.
- Tests use Swift Testing. They state what publishing and handling promise in one process: a
  batch reaches every handler in order before `publish` returns; a throwing handler fails the
  batch with its own error, and no later handler sees the event; a batch published again is
  handled again; a batch with no handler is dropped, and a handler sees only what is published
  after it subscribes. One test per promise: nothing that cannot fail, such as an empty batch or
  the conformance to `EventPublisher`, has one. Acknowledgement and redelivery through a broker
  are a driver's to prove, in the driver's package, against its real broker.
- Doc comments on every public declaration; the DocC catalog in `Sources/Events/Documentation.docc`
  is the long-form explanation and must build without warnings.
- Use the checked-in `.swift-format`, copied exactly from apple/swift-temporal-sdk at
  `508797b5468dbc532f77c317bf9df0cb3231f5c1`: four-space indentation, 150-column lines,
  and ordered imports. Format all tracked Swift files, including `Package.swift`, and run
  `swift-format lint --strict`. Public documentation remains a repository requirement even
  though this formatter does not enforce it.
- File headers use the compact license format in `.license_header_template`, which the
  soundness check enforces.

## Releases

- Every pull request carries exactly one label: `⚠️ semver/major`, `🆕 semver/minor`,
  `🔨 semver/patch`, or `semver/none`. The label check blocks merging without one.
- Releases are GitHub Releases, created by the Auto Release workflow: run it by hand on `main`
  and it computes the next version from the labels of the pull requests merged since the last
  release, tags it, and writes the notes from `.github/release.yml`. A major bump is refused
  there and is cut by hand.
- Consumers pin by tag, never by branch or path.
- Not released yet. The API breakage check in `.github/workflows/ci.yml` is off until 1.0.0.

## CI

The standard library CI from the swift-microservices-architect skill
([A library's CI workflows](https://github.com/swift-microservices/swift-microservices-architect-skill/blob/main/skills/swift-microservices-architect/references/delivery.md#a-librarys-ci-workflows)).
No exceptions.
