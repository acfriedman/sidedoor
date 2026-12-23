# Let an app limit what an apply may write

An agent's predicate can match more than the agent meant, and until now nothing stood between the match and the save. An app can now say which objects may be written, which may not, or both, and an apply that would write anything else is refused whole. Start with ``Rules/check(_:model:)``.

## The check

``Rules`` looks at what a save would write rather than at what the changes ask for, because a change reaches further than the object it names.

Changes ``Rules``, ``Write``, ``Rule``, ``[Rule]``, ``NSEntityDescription``, ``[NSManagedObject]``, ``NSManagedObject``.

### ``Rules/allowing``

Kept as text, so the overview can print each rule as the app wrote the rule.

### ``Rules/blocking``

Lets an app allow a lot and carve out the few things that must not change, instead of listing everything else.

### ``Rules/init(allowing:blocking:)``

Gives `nil` when an app passes neither, so such an app's applies skip the check and keep their merge policy.

### ``Rules/ready(_:)``

Some writes happen inside the save, out of the check's sight. A merge policy can settle a clash by overwriting another object, and a context can put off cascading until it saves. Both are turned off for the one save, and the error policy also refuses an object the app changed after the check.

### ``Rules/check(_:model:)``

Runs after every change, when one change may have undone or widened another. Every rule is parsed each time, so a misspelled entity stops the first apply and not just the one that needs the rule.

### ``Write/kind``

Decides which moments to check, since an insert has no before and a delete no after.

### ``Write/entity``

Rules go by entity, so objects are checked an entity at a time.

### ``Write/objects``

Checked together, which costs one fetch for each rule instead of one for each object.

### ``Write/context``

Leads to the store, for the values from before the apply.

### ``Write/check(allowing:)``

Checks before and after. With only the check after, an apply could change an object until the object fits; with only the check before, an apply could push an object out of the rule's reach.

### ``Write/check(blocking:)``

Runs every rule that covers the entity, not only the closest, so a narrower block can't lift a wider one.

### ``Write/before(_:matching:)``

Loads the stored objects into a new context, because the apply's context already holds the new values. Running the rule in SQLite instead let `team != 7` miss an object with no team, and a block that misses an object fails open.

### ``Write/after(_:matching:)``

Reads the pending values, which the store doesn't have yet.

### ``Rule/everything``

One rule for every entity suits a model where most entities carry the same key.

### ``Rule/name``

Finds the rule for an entity, and names the rule in a refusal.

### ``Rule/predicate``

Parsed once for each apply, then run on each object.

### ``Rule/parse(_:model:)``

Parses through the same guard as a command's predicate, since a mistake in a rule would otherwise end the app.

### ``Rule/matches(_:)``

A rule that can't run refuses the apply, and says that the rule is at fault rather than the change.

### ``Rule/covers(_:)``

Lets a block on a parent entity, or on everything, reach the entity.

### ``[Rule]/closest(to:)``

Lets one rule cover many entities, and lets any of the entities have a stricter or looser rule.

### ``NSEntityDescription/ruleNames``

Puts the order of closeness in one place, for both kinds of rule.

### ``[NSManagedObject]/firstLabel``

The context hands out sets, so without an order the same apply could name a different object each time.

### ``NSManagedObject/label``

Says "a new Task" for an insert, whose ID means nothing once the insert is refused.

### ``NSManagedObject/isWritten``

Core Data marks both ends of a link as updated, though the store keeps the link at one end. Counting both would force an app to allow writing every list just to add a task, which makes for looser rules.

## Stores carry the rules

``Store`` and ``Sidedoor`` take the rules where the app opens a store, so only the app's source can change them, and ``Overview`` shows them to the command line.

Changes ``Store``, ``Sidedoor``, ``Overview``.

### ``Store/rules``

`nil` means no limit, which keeps an app that gives no rules working as before.

### ``Store/init(_:as:allowing:blocking:writingWith:)``

Takes the rules, in both forms.

### ``Store/init(_:as:writingWith:)``

Replaced by the form with rules, which existing calls still fit.

### ``Store/apply(_:)``

Readies the context before the first change and checks just before the save, so a refusal rolls back like any other.

### ``Store/overview()``

Reports the rules, so an agent can read the limits before running into one.

### ``Sidedoor/open(_:as:allowing:blocking:writingWith:)``

Takes the rules, in both forms.

### ``Sidedoor/open(_:as:writingWith:)``

Replaced by the form with rules, which existing calls still fit.

### ``Overview/allowing``

Carries the rules to the command line.

### ``Overview/blocking``

Carries the blocks, apart from the other rules, since the two mean opposite things.

### ``Overview/init(name:entities:files:viewContextMergesSaves:allowing:blocking:)``

Takes the rules.

### ``Overview/init(name:entities:files:viewContextMergesSaves:)``

Replaced by the form with rules.

## Clashes in words

With rules, a clash over a unique value is always refused, and ``Refusal`` now says which value.

Changes ``Refusal``.

### ``Refusal/init(_:)``

Core Data describes the clash as "Cocoa error 133021", so the details have to come from the conflicts the error carries.

### ``Refusal/reason(_:)``

A second form words one clash, by entity and value.
