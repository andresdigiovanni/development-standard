load helper

@test "init works in an empty repository" {
  run "$DEVSTD" init --ci github
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -f .standard/STANDARD.md ] && [ ! -L .standard/STANDARD.md ]
  grep -q 'branches: \["main"\]' .github/workflows/standard.yml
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
  (cd ../source && echo 9.9.9 >.standard/VERSION && git init -q && git add . && git commit -qm "feat: a" && git tag v9.9.9)
  run .standard/bin/devstd update --from ../source
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  contains "from 0.0.1 to 9.9.9"
  grep -q max_file_size_mb=9 .standard/config
  [ ! -e .standard/lib/obsolete.sh ]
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
