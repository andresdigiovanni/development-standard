load helper

release() { .standard/bin/devstd release --yes "$@"; }
preview() { .standard/bin/devstd release --dry-run "$@" 2>&1 | sed -n 's/^New version:  //p'; }
tag() { git tag -a "$1" -m "$1"; }

@test "the first release is 0.1.0 and is pushed" {
  adopt
  commit "feat(api): add search" "docs: explain"
  run release
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(git log -1 --format=%s origin/main)" = "chore(release): v0.1.0" ]
  [ "$(git cat-file -t v0.1.0)" = tag ]
  git ls-remote --tags origin | grep -q refs/tags/v0.1.0
  grep -q "^## v0.1.0 - $(date +%Y-)" CHANGELOG.md
  grep -q '^- \*\*api:\*\* add search (' CHANGELOG.md
  git tag -l --format='%(contents)' v0.1.0 | grep -q '^### Features'
}

@test "versions are calculated from the commits" {
  adopt
  tag v1.2.3
  commit "docs: a"
  run release
  [ "$status" -ne 0 ]
  contains "nothing to release"
  commit "fix: a";                 [ "$(preview)" = v1.2.4 ]
  commit "feat: a";                [ "$(preview)" = v1.3.0 ]
  commit "fix: b";                 [ "$(preview)" = v1.3.0 ]
  commit "chore!: a";              [ "$(preview)" = v2.0.0 ]
}

@test "a footer marks a breaking change, which is a minor in 0.x" {
  adopt
  tag v0.4.1
  commit "fix: a"$'\n\n'"BREAKING CHANGE: new format"
  [ "$(preview)" = v0.5.0 ]
  [ "$(preview --as 1.0.0)" = v1.0.0 ]
  run release --as 0.3.0
  [ "$status" -ne 0 ]
  release
  grep -q "new format" CHANGELOG.md
}

@test "a breaking change note keeps all its lines, up to the next footer" {
  adopt
  tag v1.0.0
  commit "feat!: a"$'\n\n'"BREAKING CHANGE: rename the file"$'\n'"and the setting."$'\n\n'"Then run setup."$'\n\n'"Refs: 123"
  release
  [ "$(sed -n '/^- a (/,$p' CHANGELOG.md | tail -n +2)" = "  rename the file
  and the setting.

  Then run setup." ] || { cat CHANGELOG.md; return 1; }
  [ "$(git tag -l --format='%(contents)' v2.0.0 | grep -c 'Then run setup')" -eq 1 ]
}

@test "release warns about commits that were not pushed" {
  adopt
  commit "feat: a" "fix: b"
  run release
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  contains "RELEASE-8 2 commit(s) are not in origin"
  commit "feat: c" && git push -q
  run release
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ $output != *RELEASE-8* ]]
}

@test "release warns about an Unreleased section, but keeps it" {
  adopt
  printf '# Changelog\n\n## [Unreleased]\n\n- mine\n' >CHANGELOG.md
  git add . && git commit -qm "feat: a"
  run release
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  contains "Unreleased section"
  grep -q '^- mine' CHANGELOG.md
}

@test "versions are compared as numbers and old tags may lack the v" {
  adopt
  git tag 1.9.0 HEAD~1 && git tag 1.10.0 HEAD~1
  commit "fix: a"
  [ "$(preview)" = v1.10.1 ]
}

@test "new entries go above older ones and below the introduction" {
  adopt
  printf '# Changelog\n\nIntro.\n\n## [1.0.0] - 2020-01-01\n\n- Old\n' >CHANGELOG.md
  git add . && git commit -qm "docs: history"
  tag v1.0.0
  commit "feat: a" && release
  commit "feat: b" && release
  [ "$(grep -E '^(Intro|##? )' CHANGELOG.md | cut -c1-9)" = "# Changel
Intro.
## v1.2.0
## v1.1.0
## [1.0.0" ]
}

@test "prereleases only create a tag and count upwards" {
  adopt
  tag v1.2.0
  commit "feat: a"
  before=$(git rev-parse HEAD)
  run release --pre rc
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(git rev-parse HEAD)" = "$before" ]
  git ls-remote --tags origin | grep -q refs/tags/v1.3.0-rc.1
  run release --pre rc
  [ "$status" -ne 0 ]
  contains "already tagged"
  commit "fix: b"
  release --pre rc
  git rev-parse v1.3.0-rc.2
  commit "fix: c"
  run release --pre beta
  [ "$status" -ne 0 ]
  release
  git rev-parse v1.3.0
  grep -q -- "- a (" CHANGELOG.md
  grep -q -- "- c (" CHANGELOG.md
}

@test "make release passes its options" {
  adopt
  commit "feat: a"
  run make -s release PRE=beta < <(echo y)
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  git rev-parse v0.1.0-beta.1
  run make -s release TO=1.0.0 < <(echo y)
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  git rev-parse v1.0.0
}

@test "nothing changes without confirmation" {
  adopt
  commit "feat: a"
  before=$(git rev-parse HEAD)
  run make -s release </dev/null
  [ "$status" -ne 0 ]
  [ "$(git rev-parse HEAD)" = "$before" ]
  [ -z "$(git status --porcelain)$(git tag)" ]
}

@test "a release needs a clean tree, passing tests and the main branch" {
  adopt
  commit "feat: a"
  touch dirty
  run release
  contains "commit or stash"
  rm dirty
  git switch -qc other
  run release
  contains "switch to main"
  touch broken && git add . && git commit -qm "feat: broken"
  git switch -q main && git merge -q other
  run release
  contains "make test failed"
  [ -z "$(git tag)" ]
}

@test "pr mode prepares a branch, and publish tags after a squash merge" {
  adopt --release-mode pr
  commit "feat: a" && git push -q
  run release
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(git branch --show-current)" = main ]
  [ -z "$(git tag)" ]
  git ls-remote --heads origin | grep -q release/v0.1.0
  run make -s publish
  [ "$status" -ne 0 ]
  contains "no release is prepared"

  # Squash merge with another change on top of it.
  git merge -q --squash release/v0.1.0 && git commit -qm "chore(release): v0.1.0 (#1)"
  released=$(git rev-parse HEAD)
  commit "feat: later" && git push -q
  run .standard/bin/devstd publish --yes
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(git rev-parse 'v0.1.0^{commit}')" = "$released" ]
  run .standard/bin/devstd publish --yes
  contains "already published"
  [ "$(preview)" = v0.2.0 ]
}

@test "publish also works after a merge commit" {
  adopt --release-mode pr
  commit "feat: a" && git push -q
  release
  git merge -q --no-ff -m "Merge release" release/v0.1.0 && git push -q
  run .standard/bin/devstd publish --yes
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(git rev-parse 'v0.1.0^{commit}')" = "$(git rev-parse HEAD)" ]
}

@test "a rejected push leaves no tag, and publish can retry" {
  adopt
  commit "feat: a"
  printf '#!/bin/sh\nexit 1\n' >../remote.git/hooks/pre-receive
  chmod +x ../remote.git/hooks/pre-receive
  run release
  [ "$status" -ne 0 ]
  contains "release_mode=pr"
  [ -z "$(git tag)" ]
  rm ../remote.git/hooks/pre-receive
  run release
  contains "run make publish first"
  run .standard/bin/devstd publish --yes
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  git ls-remote --tags origin | grep -q refs/tags/v0.1.0
}

@test "version_command updates the project files" {
  adopt
  set_config version_command 'echo "$DEVSTD_VERSION" >version.txt'
  git add . && git commit -qm "feat: a"
  release
  [ "$(git show v0.1.0:version.txt)" = 0.1.0 ]
}

@test "release asks when version_command misses a file" {
  adopt
  printf '{\n  "version": "0.0.0"\n}\n' >package.json
  printf '{\n  "expo": {\n    "version": "0.0.0"\n  }\n}\n' >app.json
  printf 'version = "0.0.0"\n' >Cargo.toml
  update='for f in package.json Cargo.toml; do sed "s/[0-9.]*[.][0-9.]*/$DEVSTD_VERSION/" $f >t; cat t >$f; rm t; done'
  set_config version_command "$update"
  git add . && git commit -qm "feat: a"
  before=$(git rev-parse HEAD)
  run .standard/bin/devstd release <<<y
  [ "$status" -ne 0 ]
  contains "    app.json"
  [[ $output != *"    package.json"* && $output != *"    Cargo.toml"* ]] || { echo "$output"; return 1; }
  [ "$(git rev-parse HEAD)" = "$before" ] && [ -z "$(git tag)" ]

  git restore .
  run release
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  contains VERSION-7
  set_config version_command true
  git commit -qam "fix: b"
  run release
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ $output != *VERSION-7* ]]
}

@test "a project without a remote can release" {
  adopt
  git remote remove origin
  commit "feat: a"
  run release
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  git rev-parse v0.1.0
}
