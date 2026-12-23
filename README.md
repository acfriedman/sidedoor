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

## Limit what can be written

Give `open` the objects that `apply` may write, the ones `apply` may not, or both, as predicates in the same
format the command takes:

```swift
Sidedoor.open(
    container,
    allowing: ["*": "projectID == 42", "Tag": "TRUEPREDICATE"],
    blocking: ["Invoice": "TRUEPREDICATE", "Task": "isLocked == YES"]
)
```

`"*"` covers every entity that `allowing` doesn't name, and `"TRUEPREDICATE"` covers every object of an entity.
Here an apply may write any tag, and anything else in project 42 except for invoices and locked tasks.

The app checks every apply just before the save. When any object falls outside the rules, the whole apply is
refused, with the object and the rule named:

- **A block beats a rule that allows.** With `blocking` alone, everything else can be written.
- **Without `"*"`, an entity that `allowing` doesn't name can't be written.** An empty `allowing` makes the store
  read-only. A rule covers subentities; in `allowing`, a subentity's own rule takes over.
- **An object has to match before the apply and after.** An apply can't edit an object until the object matches,
  or move an object out of the rule's reach. An inserted object has to match as inserted. A block applies to an
  object that matches at either time.
- **Side effects count.** Deleting a list that cascades to its tasks needs a rule that allows each task.
  Linking a task to a list writes only the task, unless the list keeps its tasks in order.
- **A clash over a unique value is refused**, even when the app's merge policy would overwrite the other object.
- **A rule that doesn't work allows nothing**, so a misspelled entity or key can't open the store up. An entity
  without a `projectID` can't be written in the example, unless the entity gets a rule of its own. A `"*"` in
  `blocking` works the same way but has no exceptions, so an entity without the key can't be written at all.

`describe` prints the rules. Without `allowing` or `blocking`, every write is allowed.

The rules bind the `sidedoor` command and nothing else. Fetches still read every object. The app's own code runs
as usual, including anything the app does on hearing of a save, such as uploading the change. Whoever can edit
the app's source or open the store's file directly can get around the rules. A rule that follows a relationship,
such as `list.name == 'Test'`, is only as strict as the rule for the entity at the other end.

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
through the UI. The app must be running in the foreground of a simulator. SIDEDOOR_APP is com.example.app. The app's rules
limit what `apply` may write, and `sidedoor describe` lists the rules. If an apply is refused, choose data the
rules allow; don't change the rules.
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
