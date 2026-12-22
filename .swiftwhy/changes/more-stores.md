# Reach every store an app has, with or without a container

An app often keeps several Core Data stores, and some apps build contexts on a coordinator without handing out a container. Until now a second `open` overwrote the first one's session, and a coordinator couldn't be opened at all. Start with ``Stores/store(for:among:)``, which decides which store a command means, then ``Door/open(_:)``.

## SidedoorData

A ``Store`` now stands on a coordinator, the one thing every Core Data app has, and a new ``Stores`` holds all of them and picks one for each command.

Changes ``Store``, ``NSPersistentStoreCoordinator``, ``Stores``, ``Command``, ``MainQueue``, ``Wait``, ``Refusal``.

### ``Store``

Its summary says coordinator, since a container is now only one way to get one.

### ``Store/name``

Several stores need names to tell them apart.

### ``Store/coordinator``

Takes the container's place, because contexts, models and store files all hang off the coordinator.

### ``Store/viewContext``

Kept only to report whether the view context merges, and `nil` when the app gave a coordinator.

### ``Store/init(_:as:writingWith:)``

Takes a name, and has a second form for a coordinator.

### ``Store/answer(_:)``

Wraps the one overview in an array, since the reply now covers every store.

### ``Store/fetch(_:)``

Reads through a context made on the coordinator.

### ``Store/apply(_:)``

Waits for the whole main queue to settle instead of one turn of the container's view context. An app that merges saves in its own code queues the merge there too, often through several hops, and a slow first redraw could come after the answer.

### ``Store/overview()``

Adds the store's name, and says nothing about merging when there is no view context to ask.

### ``Store/detail(_:)``

Reads the model from the coordinator.

### ``Store/entityNames``

Lets ``Stores`` find the store that has an entity.

### ``Store/container``

Removed, in favor of the coordinator.

### ``Store/init(_:writingWith:)``

Replaced by the form that also takes a name.

### ``NSPersistentStoreCoordinator/newContext()``

Does what a container's `newBackgroundContext()` does, for a coordinator alone.

### ``Stores/named``

Keyed by name, so opening a name again replaces the store, as an app does when it rebuilds its stores.

### ``Stores/init()``

An app's collection starts empty and grows as the app opens stores.

### ``Stores/add(_:)``

The one way a store gets in.

### ``Stores/answer(_:in:)``

Decides which store a command goes to, so the command line rarely has to say.

### ``Stores/candidates(_:)``

Refuses a store name that doesn't exist, listing those that do.

### ``Stores/overviews(of:)``

Lists every store in one answer, so an agent learns the whole app in one call.

### ``Stores/store(for:among:)``

Entity names rarely repeat across an app's stores, so the entity picks the store. A repeat, or an apply that spans stores, is refused with what to do instead of guessed at.

### ``Stores/list(_:)``

Refusals list names in one fixed order.

### ``MainQueue/settle()``

Waits for the run loop to stay asleep for a moment, which covers any number of hops and the redraw itself. One announcement that the loop is about to sleep isn't enough, since the loop makes one with blocks still queued. A limit of one second keeps an app that never rests from holding up the answer.

### ``MainQueue/soon()``

The start of the wait and each put-off share one length.

### ``Wait/cleanUp``

Whichever ending comes first has to stop the timer and the observer.

### ``Wait/continuation``

A continuation may be resumed only once, so ending the wait clears the property.

### ``Wait/init(_:)``

Holds the waiter until one of the two endings arrives.

### ``Wait/end()``

Lets the idle and the limit both end the wait safely.

### ``Refusal/init(_:)``

A save that broke several rules was refused with only "Multiple validation errors occurred" in two real apps, though the same code named every property in tests. Foundation and Core Data each export an `NSDetailedErrorsKey`, with different values, and which one an app gets depends on the order it links them. The value itself doesn't.

### ``Command/entities``

Tells ``Stores`` what a command is about.

## SidedoorKit

A ``Door`` owns the server, so however many stores an app opens, the command line finds one session file.

Changes ``Door``, ``Server``, ``Sidedoor``.

### ``Door/stores``

The stores opened so far, read afresh for each request, so a store opened late is reachable at once.

### ``Door/server``

One server for every store.

### ``Door/file``

Passed in, so tests can use a file of their own.

### ``Door/init(session:)``

Creates the door without listening, since an app that opens no store needs no server.

### ``Door/open(_:)``

Adds the store and starts the server the first time, even when two stores open at the same moment.

### ``Door/shut()``

Lets a test stop the server it started.

### ``Door/answer(_:)``

Hands each request to the stores open now.

### ``Server/answer``

Takes the whole request, which now also names a store.

### ``Server/init(answering:)``

Takes the whole request, which now also names a store.

### ``Server/serve(_:)``

Passes the whole request on.

### ``Sidedoor``

Its summary says stores.

### ``Sidedoor/open(_:as:writingWith:)``

Takes a name, has a second form for a coordinator, and can be called once for each store.

### ``Sidedoor/door``

The app's one door, shared by every call to `open`.

### ``Sidedoor/open(_:)``

Holds what both public forms share.

### ``Sidedoor/open(_:writingWith:)``

Replaced by the form that also takes a name. Code that calls `open(container)` still compiles.

## SidedoorWire

Requests can name a store, and an overview covers all of them.

Changes ``Overview``, ``Request``, ``Command``, ``Reply``.

### ``Overview``

Describes one store among several.

### ``Overview/name``

What to pass to `--store`.

### ``Overview/files``

Renamed from `stores`, which would now be confused with the list of stores.

### ``Overview/viewContextMergesSaves``

Optional, since only the app knows how contexts made from a coordinator merge.

### ``Overview/init(name:entities:files:viewContextMergesSaves:)``

Takes the name and the renamed files.

### ``Overview/stores``

Renamed to `files`.

### ``Overview/init(entities:stores:viewContextMergesSaves:)``

Replaced by the form that takes a name.

### ``Request/store``

Carries `--store` to the app, which knows the stores.

### ``Request/init(token:command:store:expires:)``

Takes the store's name.

### ``Request/init(token:command:expires:)``

Replaced by the form that takes a store's name.

### ``Command/overview``

Its doc says every store.

### ``Reply/overview``

Holds one overview for each store.

## SidedoorClient

Changes ``Client``.

### ``Client/ask(_:in:)``

Passes the store's name along with the command.

### ``Client/ask(_:)``

Replaced by the form that takes a store's name.

## sidedoor

Adds `--store`, for the rare entity that several stores have.

Changes ``Arguments``.

### ``Arguments/store``

Holds `--store`.

### ``Arguments/init(_:environment:)``

Reads `--store`.

### ``top-level code``

The help lists `--store` and says that `describe` covers every store.

### ``run(_:)``

Sends the store's name, and prints every store's overview.
