# Contributing

Issues and pull requests are welcome in German or English. You do not need to write code to help:
sentences the app got wrong, with a rough idea of your dialect, are just as useful.

For code:

1. Build the app and run `swift test`, as described in the [README](README.md#build-it).
2. Put logic that does not need a Mac interface into `Sources/MundartCore` and test it there.
3. Every new text needs German and English in `Strings.swift`. Use Swiss spelling, with ss.

Never add speech models, recordings or dictated text to the repository.
Dictation must keep working offline, and the app must not log what people say.
