# Sidedoor

Change a running iOS app's Core Data store from the command line, and watch the screens react.

Testing how a screen handles data usually means getting the data in first: tapping through forms, stubbing a
server, or rebuilding with new fixtures. Sidedoor skips those steps. A debug build on a simulator opens a side
door to its store, and one command puts data in as the app's own sync would:

```bash
sidedoor apply '{"delete": "Task", "where": "title == \"Milk\""}'
```

The save goes through the app's own container, so validation runs, contexts merge, and the screens update
without a relaunch. Sidedoor works from the app's model, so no entity needs code of its own.

## Set up an app

1. Add the package `https://github.com/acfriedman/sidedoor` to the app and link `SidedoorKit`. No release is
   tagged yet, so depend on the `main` branch.
2. After the stores load, open the door:

   ```swift
   import SidedoorKit

   #if DEBUG
       Sidedoor.open(container)  // an NSPersistentContainer
   #endif
   ```

3. Install the command into `~/.local/bin`:

   ```bash
   git clone https://github.com/acfriedman/sidedoor.git
   cd sidedoor
   make install
   ```

`open` does nothing in a release build or on a device, and a device build leaves the code out altogether.

An app with several stores opens each one. An app that builds contexts without a container opens the coordinator
and names the store:

```swift
Sidedoor.open(bookmarks)
Sidedoor.open(historyCoordinator, as: "History")
```

If the app's sync writes with a specially configured context, pass one, so changes get the same merge policy:

```swift
Sidedoor.open(container, writingWith: { container.makeSyncContext() })
```

## Use

```bash
export SIDEDOOR_APP=com.example.app
sidedoor describe
sidedoor describe Task
sidedoor fetch Task --where 'isDone == NO' --sort -dueAt --limit 5
sidedoor apply changes.json
```

`apply` takes JSON inline, from a file, or from standard input with `-`. All of the changes are saved together,
or none are:

```json
[
  {"insert": "List", "as": "food", "set": {"name": "Groceries"}},
  {"insert": "Task", "set": {"title": "Milk", "dueAt": "2026-01-31T09:00:00Z", "list": {"ref": "food"}}},
  {"update": "Task", "where": "title == 'Eggs'", "set": {"isDone": true}},
  {"delete": "Task", "where": "isDone == YES AND list == nil"}
]
```

- **Relationships** take `{"ref": name}` for an object inserted earlier in the same apply, `{"id": id}` for an
  ID that `fetch` printed, or `{"where": predicate}` for the one object that matches. A to-many relationship
  takes an array, which replaces what was there.
- **Dates** are ISO 8601, **binary data** is base64, and a **decimal** can be a string to keep every digit.
- **Mistakes are refused** with a reason: a misspelled key, a value of the wrong type, a missing required
  attribute, or a predicate that matches nothing.
- **`apply` answers once the app has merged the save and redrawn**, so a UI check can follow at once. Animations
  and work the app does off the main queue may still be running.

With several stores open, the entity decides which store a command goes to. `--store` picks one when two stores
have an entity of the same name. One `apply` changes one store.

`sidedoor help` lists every option.

## With an agent

Put a note like this one in the app's agent instructions:

```markdown
To test how a screen reacts to data, use `sidedoor` (run `sidedoor help` first) instead of creating the data
through the UI. The app must be running in the foreground of a simulator. SIDEDOOR_APP is com.example.app.
```

## Limits

- **The app's contexts have to merge.** Screens update only if the app sets
  `automaticallyMergesChangesFromParent` or merges saves itself. For a container, `describe` prints whether the
  view context merges by itself, as `viewContextMergesSaves`.
- **Changes are ordinary saves.** An app whose sync uses batch inserts takes another path to the screen,
  through persistent history, which an ordinary save doesn't exercise.
- **The app has to be in the foreground.** iOS suspends a background app, and the command gives up after
  10 seconds.
- **Transformable and composite attributes** print as a placeholder and can't be set.
- **Data enters below the network layer**, so test decoding, conflicts and retries with network stubs.

## Security

The server listens on 127.0.0.1 only. Each launch makes a new random token, kept in a file in the app's
container that only the current user can read, and a request without the token is refused.

## Development

Sidedoor needs Xcode 16 or later. The library supports iOS 15 and later, and the command macOS 14 and later.

Enable the commit hook once per clone:

```bash
git config core.hooksPath .githooks
```

The hook orders declarations with SwiftStepdown, formats with SwiftFormat, lints with SwiftLint and
SwiftLucid, and checks with SwiftWhy that the branch's story, at `.swiftwhy/changes/<branch>.md`, gives a
reason for every changed declaration. SwiftLint and SwiftFormat come from Homebrew; SwiftLucid,
SwiftStepdown and SwiftWhy are pinned in `BuildTools`. `make test` runs the tests, `make lint` runs the hook's
checks over every file, `make demo` builds the demo app, and `make device-check` checks that a device build
contains none of Sidedoor's code.

## License

Copyright 2026 Andrew C. Friedman. Licensed under the [MIT License](LICENSE).
