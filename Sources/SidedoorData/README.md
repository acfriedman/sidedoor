# SidedoorData

Carries out commands against an app's Core Data stores, working from each store's own model, so any app's store can be read and changed without code for each entity.

## Overview

A ``Store`` wraps a container or a coordinator and answers each command, and ``Stores`` holds all of an app's stores and sends each command to the one that has the command's entities. Reads and writes go through background contexts, as an app's sync does, so a change is validated, saved, and merged by the app's own setup. An apply makes every change in one context and saves once; when any change can't be made, nothing is saved and the refusal says which change and why. Bad input that makes Core Data raise an exception, such as a predicate naming a missing key, comes back as a refusal too, and the app keeps running.

## Topics

### Essentials

- ``Store``
- ``Stores``
