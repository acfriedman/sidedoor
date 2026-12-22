# SidedoorData

Carries out commands against a Core Data container, working from the container's own model, so any app's store can be read and changed without code for each entity.

## Overview

A ``Store`` wraps the container and answers each command. Reads and writes go through background contexts, as an app's sync does, so a change is validated, saved, and merged by the app's own setup. An apply makes every change in one context and saves once; when any change can't be made, nothing is saved and the refusal says which change and why. Bad input that makes Core Data raise an exception, such as a predicate naming a missing key, comes back as a refusal too, and the app keeps running.

## Topics

### Essentials

- ``Store``
