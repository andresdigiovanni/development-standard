# Changelog

## v0.7.0 - 2026-12-26

### Features

- detect app.json and version files that a release misses (6be82da)
- add devstd add-ci to add the CI after installing (d2b2fff)

### Fixes

- say where to install dependencies in the Bitbucket template (77236a8)

## v0.6.0 - 2026-12-26

### Features

- remind in doctor that server protection is not checked (a1c73b4)

## v0.5.0 - 2026-12-26

### Features

- warn about unhandled versions, changelogs and releases (302cb00)
- show what changed in devstd update (edc1801)

### Fixes

- enforce MAKE-4 in CI and keep whole breaking change notes (70d86e4)
  If `make check` or `make test` modify tracked files in your project, its CI
  will fail after updating: make them leave those files unchanged.

## v0.4.0 - 2026-12-26

### Features

- name the GitHub workflow ci.yml (08fd4ca)

## v0.3.0 - 2026-12-26

### Features

- run the tests only in CI, not before a push (9e74993)

## v0.2.0 - 2026-12-25

### Features

- set up a repository with a single command (c131cde)

## v0.1.0 - 2026-12-25

### Features

- add the development standard and its tool (bf76c1c)

### Fixes

- resolve warnings from older ShellCheck versions (d0339fe)
