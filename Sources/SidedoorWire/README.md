# SidedoorWire

The messages the command line and a running app exchange, and the connection that carries them, so both sides share one definition.

## Overview

A ``Session`` is the file an app writes to say how to reach the app. The command line opens a ``Line`` to that port and sends a ``Request`` holding a ``Command``; the app sends back one ``Reply``. A ``Change`` is one step of an apply, and reads strictly, so a misspelled key is refused instead of ignored. Attribute values travel as ``JSONValue``, since only the app's model knows their types.

## Topics

### Reaching an app

- ``Session``
- ``Line``
- ``Line/Failure``

### Asking

- ``Request``
- ``Command``
- ``Query``
- ``Change``
- ``Change/Kind``
- ``Change/Target``
- ``JSONValue``

### Answering

- ``Reply``
- ``Overview``
- ``Overview/Entity``
- ``EntityDetail``
- ``EntityDetail/Attribute``
- ``EntityDetail/Relationship``
- ``Page``
- ``Page/Object``
- ``Applied``
