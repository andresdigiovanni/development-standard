load helper

@test "init works in an empty repository" {
  run "$DEVSTD" init --ci github
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -f .standard/STANDARD.md ] && [ ! -L .standard/STANDARD.md ]
  grep -q 'branches: \["main"\]' .github/workflows/ci.yml
  run make check
  [ "$status" -ne 0 ]
  contains "Define the check target"
}

@test "dry-run changes nothing" {
  run "$DEVSTD" init --dry-run --ci github
  [ "$status" -eq 0 ]
  contains "would create Makefile"
  [ -z "$(git status --porcelain)" ]
}

@test "init keeps existing files and targets" {
  echo mine >AGENTS.md
  echo "# History" >CHANGELOG.md
  printf 'all:\n\t@echo all\ncheck test:\n\t@echo mine\nsetup:\n\t@echo my setup\nrelease:\n\t@echo my release' >Makefile
  run "$DEVSTD" init
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  contains "already defines 'release'"
  [ "$(cat AGENTS.md)" = mine ]
  [ "$(cat CHANGELOG.md)" = "# History" ]
  [ "$(make -s)" = all ]
  [ "$(make -s test)" = mine ]
  [ "$(make -s release 2>&1)" = "my release" ]
  run make -s setup
  contains "Git hooks installed"
  contains "my setup"
}

@test "init keeps an existing CI workflow and explains how to integrate it" {
  mkdir -p .github/workflows
  echo "name: Mine" >.github/workflows/ci.yml
  run "$DEVSTD" init --ci github
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  contains "add this command to it: .standard/bin/devstd ci"
  [ "$(cat .github/workflows/ci.yml)" = "name: Mine" ]
}

@test "add-ci adds the CI file that init could not choose" {
  adopt --main trunk
  run .standard/bin/devstd doctor
  contains "devstd add-ci"
  run .standard/bin/devstd add-ci
  [ "$status" -ne 0 ]
  contains "add-ci github"
  git remote set-url origin git@bitbucket.org:me/project.git
  run .standard/bin/devstd add-ci
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q '"trunk":' bitbucket-pipelines.yml
  run .standard/bin/devstd add-ci github
  [ "$status" -eq 0 ]
  grep -q 'branches: \["trunk"\]' .github/workflows/ci.yml
  run .standard/bin/devstd add-ci gitlab
  [ "$status" -ne 0 ]
}

@test "init warns when it cannot choose the CI" {
  run "$DEVSTD" init
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  contains "warning: no CI file added"
  contains "4. Add the CI"
  rm -rf .standard
  run "$DEVSTD" init --ci none
  [[ $output != *"warning: no CI"* && $output != *"4. Add"* ]]
}

@test "init warns about earlier ways to release" {
  mkdir -p .github/workflows
  printf '# git push\nrun: gh release create "$TAG" --verify-tag\n' >.github/workflows/publish.yml
  printf 'run: git push origin main\n' >.github/workflows/release.yml
  printf '# Changelog\n\n## [Unreleased]\n\n### Added\n\n- a\n\n## [1.0.0]\n' >CHANGELOG.md
  printf '{\n  "version": "1.0.0"\n}\n' >package.json
  run "$DEVSTD" init --dry-run
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  contains "conflicts with make release: .github/workflows/release.yml"
  [[ $output != *publish.yml* ]]
  contains "Unreleased section"
  contains "    package.json"
}

@test "init does not warn in a project without earlier releases" {
  printf '# Changelog\n\n## [Unreleased]\n\n### Added\n\n## [1.0.0]\n\n- a\n' >CHANGELOG.md
  echo '{"private": true}' >package.json
  run "$DEVSTD" init --ci github
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ $output != *warning:* && $output != *VERSION-7* ]] || { echo "$output"; return 1; }
}

@test "doctor reports version files that no command updates" {
  adopt --ci github
  mkdir crate && printf '[package]\nversion = "1.0.0"\n' >crate/Cargo.toml
  run .standard/bin/devstd doctor
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  contains VERSION-7
  contains "    crate/Cargo.toml"
  set_config version_command true
  run .standard/bin/devstd doctor
  [[ $output != *VERSION-7* ]]
}

@test "init runs once" {
  adopt
  run "$DEVSTD" init
  [ "$status" -ne 0 ]
  contains "already installed"
}

@test "setup keeps existing hooks and explains how to integrate them" {
  "$DEVSTD" init 2>/dev/null
  mkdir -p .git/hooks
  echo '#!/bin/sh' >.git/hooks/pre-push
  run make -s setup
  [ "$status" -ne 0 ]
  contains "pre-push: .standard/bin/devstd hook pre-push"
  [ "$(cat .git/hooks/pre-push)" = '#!/bin/sh' ]
}

@test "setup respects core.hooksPath" {
  "$DEVSTD" init 2>/dev/null
  git config core.hooksPath .husky
  run make -s setup
  [ "$status" -ne 0 ]
  [ ! -e .husky ]
}

@test "doctor reports compliance" {
  adopt --ci github
  run .standard/bin/devstd doctor
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  contains "ENFORCE-5"
  rm -r .github CHANGELOG.md
  run .standard/bin/devstd doctor
  [ "$status" -ne 0 ]
  contains ENFORCE-2
  contains CHANGELOG-1
}

@test "update replaces the tool and keeps the settings" {
  adopt
  set_config max_file_size_mb 9
  echo 0.0.1 >.standard/VERSION
  touch .standard/lib/obsolete.sh
  git add . && git commit -qm "chore: settings"
  # A copy of the source, because the real one may have no commits or tags.
  mkdir ../source && cp -RP "$SOURCE_ROOT/.standard" "$SOURCE_ROOT/STANDARD.md" ../source/
  (cd ../source && echo 9.9.9 >.standard/VERSION && git init -q && git add . && git commit -qm "feat: a" && git tag -a v9.9.9 -m x)
  run .standard/bin/devstd update --from ../source
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  contains "from 0.0.1 to 9.9.9"
  [[ $output != *refs/tags* ]] || { echo "$output"; return 1; }
  grep -q max_file_size_mb=9 .standard/config
  [ ! -e .standard/lib/obsolete.sh ]
}

@test "update shows the new changelog entries and settings" {
  adopt
  echo 0.9.0 >.standard/VERSION
  sed -e '/^max_file_size_mb=/d' -e 's/^# Files larger.*/# Old comment./' .standard/config >c && cat c >.standard/config && rm c
  set_config version_command "echo mine"
  git add . && git commit -qm "chore: settings"
  mkdir ../source && cp -RP "$SOURCE_ROOT/.standard" "$SOURCE_ROOT/STANDARD.md" ../source/
  (
    cd ../source && echo 0.11.0 >.standard/VERSION
    printf '# Changelog\n\n## v0.11.0 - 2026-01-03\n\n### Breaking changes\n\n- eleven\n  Rename it.\n\n## v0.10.0 - 2026-01-02\n\n- ten\n\n## v0.9.0 - 2026-01-01\n\n- nine\n' >CHANGELOG.md
    git init -q && git add . && git commit -qm "feat: a" && git tag -a v0.11.0 -m x
  )
  run .standard/bin/devstd update --from ../source
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  contains "  Rename it."
  contains "- ten"
  [[ $output != *"- nine"* ]]
  contains "follow their notes"
  contains "  max_file_size_mb="
  contains "  # Files larger than"
  [[ $output != *"  version_command="* ]]

  git add . && git commit -qm "build: update"
  run .standard/bin/devstd update --from ../source
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ $output != *"- eleven"* ]]
}

@test "uninstall restores the Makefile and removes the hooks" {
  adopt
  run .standard/bin/devstd uninstall --yes
  [ "$status" -eq 0 ]
  [ ! -e .standard ] && [ ! -e .git/hooks/pre-commit ]
  [ "$(make -s check)" = ok ]
  ! grep -q development-standard Makefile
}

@test "hooks do nothing on branches without the standard" {
  adopt
  git switch -q --detach HEAD~1
  run git commit --allow-empty -m "whatever"
  [ "$status" -eq 0 ]
}

@test "init installs the hooks, and existing ones do not stop it" {
  mkdir -p .git/hooks
  echo '#!/bin/sh' >.git/hooks/pre-push
  run "$DEVSTD" init
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -x .git/hooks/commit-msg ]
  [ "$(cat .git/hooks/pre-push)" = '#!/bin/sh' ]
  contains "pre-push: .standard/bin/devstd hook pre-push"
}

@test "install.sh sets up only the repository, from the latest release" {
  mkdir ../source ../tmp && cp -RP "$SOURCE_ROOT/.standard" "$SOURCE_ROOT/STANDARD.md" ../source/
  (
    cd ../source && git init -q
    for version in 1.9.0 1.10.0; do
      echo "$version" >.standard/VERSION
      git add . && git commit -qm "feat: $version" && git tag -a "v$version" -m x
    done
    echo unreleased >.standard/VERSION && git commit -qam "feat: next"
  )
  export DEVSTD_SOURCE="$BATS_TEST_TMPDIR/source" TMPDIR="$BATS_TEST_TMPDIR/tmp"
  run bash -s -- --dry-run <"$SOURCE_ROOT/install.sh"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -z "$(git status --porcelain)" ] && [ ! -e .git/hooks/commit-msg ]
  [[ $output != *refs/tags* ]] || { echo "$output"; return 1; }

  run bash -s -- --mode warn <"$SOURCE_ROOT/install.sh"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat .standard/VERSION)" = 1.10.0 ]
  grep -q '^mode=warn' .standard/config
  grep -q "^source=$DEVSTD_SOURCE" .standard/config
  [ -x .git/hooks/commit-msg ]
  [ -z "$(ls -A "$TMPDIR")" ]
}

@test "install.sh needs a repository" {
  mkdir ../plain && cd ../plain
  run bash "$SOURCE_ROOT/install.sh"
  [ "$status" -ne 0 ]
  contains "inside a Git repository"
}
