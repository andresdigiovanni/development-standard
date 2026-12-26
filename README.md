# development-standard

[![development-standard](https://img.shields.io/badge/dynamic/regex?url=https%3A%2F%2Fraw.githubusercontent.com%2Fandresdigiovanni%2Fdevelopment-standard%2Fmain%2F.standard%2FVERSION&search=(.%2B)&replace=v%241&label=development-standard&color=brightgreen)](https://github.com/andresdigiovanni/development-standard)

Install a development standard in any Git repository, whatever its language or
CI provider: conventional commits, semantic versions, a generated changelog and
the same `make` targets in every project.

The rules are in [STANDARD.md](STANDARD.md). `devstd` is the tool that installs
and checks them.

## Requirements

Linux or macOS, with Bash 3.2 or later, Git 2.23 or later and GNU Make.

## Install

Run this inside the repository that you want to set up, new or existing:

```sh
curl -fsSL https://raw.githubusercontent.com/andresdigiovanni/development-standard/main/install.sh | bash
```

It only changes that repository: nothing is installed on your computer. To see
what it would do first, or to pass other options:

```sh
curl -fsSL https://raw.githubusercontent.com/andresdigiovanni/development-standard/main/install.sh | bash -s -- --dry-run
```

It never overwrites your files. It adds the tool in `.standard/`, the `make`
targets, a changelog, a CI workflow and the Git hooks. Commit the new files, so
that CI and everyone who clones the project use the same version. After cloning,
they have to run `make setup` once, because Git does not copy hooks.

Your project has to define two targets. Until it does, they fail:

```make
check:   # fast: formatting and linting
	npm run lint
test:
	npm test
```

## Daily use

| Command | Purpose |
|---|---|
| `make commit` | Write a commit message step by step |
| `make release` | Release the next version |
| `make release PRE=rc` | Tag a prerelease: `alpha`, `beta` or `rc` |
| `make release TO=1.0.0` | Release a specific version |
| `make publish` | Tag a release that was merged through a pull request |
| `.standard/bin/devstd doctor` | See which rules the project follows |
| `.standard/bin/devstd add-ci` | Add the CI file, if the installer did not |
| `.standard/bin/devstd update` | Update the tool |
| `.standard/bin/devstd uninstall` | Remove the tool |

| Hook | Checks |
|---|---|
| `pre-commit` | `make check`, secrets, conflict markers and large files |
| `commit-msg` | Conventional commit message |
| `pre-push` | Version tags |

The hooks do not run `make test`, which can be slow: CI always does. To also run
it on every commit, set `test_on_commit=true`.

`pre-commit` runs `make check` on the files in your folder, not on what is
staged. If you stage only part of your changes, it can pass thanks to the rest.
CI checks what was really committed.

The secret check only knows common key formats, so it does not replace a
dedicated scanner.

## Releases

`make release` calculates the version from the commits, runs the checks, opens
the changelog entry in your editor and asks before it pushes anything.

- With `release_mode=direct`, it pushes the commit and the tag to the main
  branch.
- With `release_mode=pr`, for protected branches, it pushes `release/vX.Y.Z`.
  Merge it through a pull request and run `make publish`.

Set `version_command` to update files such as `package.json` or the `app.json` of
Expo. If one of them does not get the new version, `make release` tells you and
asks before it commits. Prereleases only create a tag, so they do not run it.

`make release` runs the checks on your computer and warns if there are commits
that were never pushed, but it does not ask your provider for the result of CI.
Look at it before you release.

### Publish from the tag

To build and publish something with each release, add a workflow that starts when
the tag is pushed. It must not create tags or push commits, because
`make release` already does. The tag message contains the release notes. On
GitHub, for example, in `.github/workflows/release.yml`:

```yaml
name: Release

on:
  push:
    tags: ["v*"]

permissions:
  contents: read

jobs:
  build:
    strategy:
      matrix:
        os: [ubuntu-latest, macos-latest]
    runs-on: ${{ matrix.os }}
    steps:
      - uses: actions/checkout@v7
      # Install here whatever your targets need.
      - run: make test
      - run: make build
      # Artifacts lose the executable bit: pack programs in a .tar.gz.
      - uses: actions/upload-artifact@v7
        with:
          name: dist-${{ matrix.os }}
          path: dist/
          if-no-files-found: error

  release:
    needs: build
    runs-on: ubuntu-latest
    permissions:
      contents: write
    steps:
      - uses: actions/checkout@v7
      - uses: actions/download-artifact@v8
        with:
          path: dist
          merge-multiple: true
      - name: Create the GitHub release
        env:
          GH_TOKEN: ${{ github.token }}
          TAG: ${{ github.ref_name }}
        run: |
          # Before v6.0.2, actions/checkout loses the message of the tag.
          git fetch --force --depth 1 origin "refs/tags/$TAG:refs/tags/$TAG"
          git tag --list --format='%(contents:body)' "$TAG" >notes.md
          case $TAG in *-*) prerelease=true ;; *) prerelease=false ;; esac
          gh release create "$TAG" dist/* --verify-tag --title "$TAG" --notes-file notes.md --prerelease="$prerelease"
```

Adapt `build` to your project: this example expects `make build` to leave in
`dist/` files with a different name on each system. If you publish no files,
remove that job, the download step and `dist/*`.

- Only the job that creates the release can write to the repository. `build` runs
  code from your dependencies, so it should not have that permission. The same
  goes for signing keys and `id-token: write`: keep them out of `build`.
- Test on every system that you publish for, before the release is created.
- The workflow only starts with a tag, so try it with `make release PRE=rc` before
  the first stable release. It is a real prerelease: its tag must not be moved or
  deleted. It does not run `version_command`, so your files keep the earlier
  version.

## Settings

They are in `.standard/config`, with a comment on each one. To migrate a project
gradually, install with `--mode warn`, which reports without blocking.

## Update

`.standard/bin/devstd update` replaces the tool with its latest release and
changes nothing else. It shows the changelog since your version, with the manual
steps of any breaking change, and the settings and comments that your
`.standard/config` lacks.

## CI

The installer adds `.github/workflows/ci.yml` or `bitbucket-pipelines.yml`,
according to your remote. If the file already exists, it is not changed: add
`.standard/bin/devstd ci` to it, with the full history (`fetch-depth: 0` on
GitHub).

Use `--ci github`, `--ci bitbucket` or `--ci none` to choose. If the project had
no remote when you installed the tool, add the file later with
`.standard/bin/devstd add-ci`. With any other provider, fetch the full history
and run:

```sh
.standard/bin/devstd ci --base <target branch or commit>
```

`devstd ci` runs `make check` and `make test`. Add your own checks to those
targets, not as separate steps of the workflow: otherwise they can pass on your
computer and fail in CI.

### Protect the repository

Anyone can skip the hooks with `--no-verify`, so set these rules in your
provider:

- Main branch: block force pushes and deletion, and require CI to pass.
- Tags `v*`: block updates and deletion, but allow their creation.

If the main branch requires pull requests or CI, `make release` cannot push to
it: set `release_mode=pr`.

## Badge

It shows the version of the standard that the project follows, read from
`.standard/VERSION`. Replace `OWNER`, `REPO` and, if needed, `main`. The
repository has to be public:

```md
[![development-standard](https://img.shields.io/badge/dynamic/regex?url=https%3A%2F%2Fraw.githubusercontent.com%2FOWNER%2FREPO%2Fmain%2F.standard%2FVERSION&search=(.%2B)&replace=v%241&label=development-standard&color=brightgreen)](https://github.com/andresdigiovanni/development-standard)
```

## Development

The source of the tool is `.standard/`, so this project uses the version that it
contains.

```sh
make setup
make check
make test
make test-bash3   # Bash 3.2 in Docker
make ci           # the checks of CI on Linux, with Bash 3.2 too
```

`make check` and `make test` use ShellCheck and Bats, or Docker and npx if they
are not installed.

## License

[MIT](LICENSE)
