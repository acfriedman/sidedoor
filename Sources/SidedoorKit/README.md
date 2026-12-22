# SidedoorKit

The one module an app links: opens the app's store to the command line, in debug builds on a simulator only.

## Overview

An app calls ``Sidedoor/open(_:writingWith:)`` once, after loading its stores. The call starts a server bound to this machine's loopback address and writes a session file, readable by the current user only, into the app's container. The server answers one request per connection, and only a request with the token from the session file. A device build leaves the server and everything behind the server out.

## Topics

### Essentials

- ``Sidedoor``
