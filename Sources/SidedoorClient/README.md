# SidedoorClient

Finds a running app and asks the app to read or change its store.

## Overview

``Simulator`` finds an app's container through `simctl`, and a ``Client`` reads the session file there and sends commands. ``ChangeFile`` reads the JSON an apply takes. Each throws ``Client/Failure``, worded with what to do next, since the reader is often an agent deciding its next step.

## Topics

### Asking

- ``Client``
- ``Client/Failure``
- ``Simulator``

### Reading changes

- ``ChangeFile``
