# Publishing and subscribing

What publishing and handling an event promise, and what they leave to the application.

## Overview

An application and a driver agree on two rules, one for publishing and one for handling. The
sections below state both, describe how the in-process publisher keeps them, and name what the
library leaves to the application.

### Two protocols

An application publishes through an ``EventPublisher`` and reacts with an ``EventHandler``. A
use case holds `any EventPublisher`, as it holds any other port, and a handler is a type the
application writes. Neither names a broker.

A driver stands behind both. It conforms to ``EventPublisher``, and it delivers the topic's
events to a handler. ``InProcessEventPublisher`` is the driver that ships here; a broker's
driver, such as swift-events-kafka or swift-events-valkey, is its own package and brings its own
subscriber. Because a use case sees only the protocol and a handler only its events, the same
module runs in a monolith and as a service of its own.

A publisher is bound to one topic when it is built. An ``Event`` is a key and a payload. It names
no topic, because its publisher is the topic, and no partition or offset, because where an event
sits is the driver's business.

### Publishing returns once the batch is taken

``EventPublisher/publish(_:)`` returns once every event is taken: a broker has acknowledged it,
or every handler in the same process has handled it. From then on the events reach every handler
without the caller's help.

Until it returns, the batch is the caller's. A caller that must not lose an event records it in
an outbox, in the same transaction as the change the event describes, publishes the rows, and
deletes them once this method returns. When it throws, some of the batch may have been taken,
and the caller publishes all of it again later.

The error is whatever kept an event from being taken: a broker client's own error, or in process
the error a handler threw. The library wraps none of them, because the caller does the same
thing with every one: it logs the error and keeps the batch.

Events with the same key are published in the order given. Events with different keys may be
published in any order and at the same time, which is what lets a driver send a batch in one
round trip. Give every event about one resource that resource's id as its key.

### Returning moves past an event, throwing hands it over again

When ``EventHandler/handle(_:)`` returns, the driver moves past the event. When it throws, the
same event is handed over again, so a handler is never moved past an event it has not finished.

Delivery is at least once. A batch published again arrives again. A subscriber that stops after
its handler returned, but before the driver recorded that, hands the same event over again when
it restarts. A handler must be safe to run twice: its write is keyed by the fact the event
records, or by an id the event carries.

A handler that throws forever holds its topic behind one event. An event no retry can make
acceptable, such as one that does not decode, is the handler's to recognise: log it and return.

### In process

``InProcessEventPublisher`` delivers by calling. It hands each event to every subscribed handler
in turn, on the caller's task, and returns once all have handled it. The caller's outbox is
therefore the only place an event waits: nothing is queued in memory, nothing runs in the
background, and stopping the process loses nothing.

A handler that throws fails the batch with its own error, and the batch stays with the caller.
A batch published while no handler is subscribed is not an error: there is nobody to hand it to,
it is dropped, and a handler subscribed later never sees it. Subscribe every handler before
anything publishes.

There is nothing to start or stop. A handler is live from the moment it is subscribed, so while
the process starts up or shuts down it can be handed an event when something it depends on is
not running. It throws, the batch fails, and the caller publishes it again.

The cost is that a handler that keeps throwing holds the topic for every handler, where a broker
would hold only that subscriber's own consumer group. In a monolith that is the same process
failing either way.

A test subscribes a handler that records what it is handed. The handler has run by the time
publishing returns, so the test asserts without waiting.

### What this library knows

It knows how to move bytes for one topic and when a driver may move past an event. It knows
nothing of what an event means, how it is encoded, or what a handler does with it. The outbox,
the relay that publishes it, and the decoding of a payload belong to the application.
