# fileformats

Pure-Dart libraries for reading file formats used in education, one package per format, for developers who need to work with such files in their own software.

## Description

Each package handles exactly one file format: it turns the bytes of a file into an in-memory model and rejects anything it does not fully understand. The packages do no file I/O and have no dependencies on each other.

## License

This project is licensed under the MIT License, see [LICENSE.md](LICENSE.md). Each package carries its own copy.

## Packages

- [packet_tracer](packages/packet_tracer/README.md): reads and writes the XML inside Cisco Packet Tracer `.pkt` files, interprets it as a topology and matches the devices of two files.

# Developer Guide

## Prerequisites

Dart SDK 3.14 or later (pub workspaces) and [melos](https://melos.invertase.dev/).

## Build and Test

Install the dependencies once at the root, then run the scripts through melos:

```sh
dart pub get
dart run melos format    # dart format --set-exit-if-changed .
dart run melos analyze   # dart analyze in every package
dart run melos test      # dart test in every package
```

## Repository Structure

- `packages/<format>/`: one package per file format, with its own README, CHANGELOG, LICENSE, GLOSSARY.md and `docs/adr/`.
- `docs/adr/`: decisions for the whole repository.
- `GLOSSARY-MAP.md`: index of the package glossaries.

## Further Documentation

- [Decisions](docs/adr/)
- [Glossary map](GLOSSARY-MAP.md)
