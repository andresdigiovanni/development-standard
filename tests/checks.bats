load helper

@test "secrets are blocked without printing them" {
  adopt
  secret="AKIA$(printf 'A%.0s' {1..16})"
  printf 'a\nkey=%s\n' "$secret" >"my file.txt" && git add .
  run git commit -m "feat: a"
  [ "$status" -ne 0 ]
  contains "my file.txt:2"
  [[ $output != *"$secret"* ]]
  printf 'key=%s # devstd:allow-secret\n' "$secret" >"my file.txt" && git add .
  run git commit -m "feat: a"
  [ "$status" -eq 0 ]
}

@test "conflict markers are blocked, but not Markdown headings" {
  adopt
  printf 'Title\n=======\n' >a.md && git add .
  run git commit -m "docs: a"
  [ "$status" -eq 0 ]
  printf '%s HEAD\na\n=======\nb\n%s x\n' '<<<<<<<' '>>>>>>>' >b.md && git add .
  run git commit -m "docs: b"
  [ "$status" -ne 0 ]
  contains "b.md:1"
  contains "b.md:5"
}

@test "large files give a warning" {
  adopt
  set_config max_file_size_mb 1
  head -c 2000000 /dev/zero >big && git add .
  run git commit -m "feat: big"
  [ "$status" -eq 0 ]
  contains "big is 1 MiB"
  run .standard/bin/devstd ci
  [ "$status" -eq 0 ]
  contains "big is 1 MiB"
}

@test "CI finds a secret that a later commit removes" {
  adopt
  echo "ghp_$(printf 'a%.0s' {1..36})" >s && git add . && git commit -qnm "feat: a"
  git rm -q s && git commit -qnm "fix: b"
  run .standard/bin/devstd ci
  [ "$status" -ne 0 ]
  contains "REPO-1"
}

@test "a failing make check blocks the commit" {
  adopt
  printf 'check:\n\t@exit 1\n' >check.mk
  sed 's/@echo ok/@exit 1/' Makefile >m && cat m >Makefile && rm m && git add .
  run git commit -m "feat: a"
  [ "$status" -ne 0 ]
  contains "make check failed"
}

@test "a failing make test fails CI but not the push, except in warn mode" {
  adopt
  touch broken && git add . && git commit -qm "feat: a"
  run git push
  [ "$status" -eq 0 ]
  [[ $output != *"make test"* ]]
  run .standard/bin/devstd ci
  [ "$status" -ne 0 ]
  contains "make test failed"
  set_config mode warn
  run .standard/bin/devstd ci
  [ "$status" -eq 0 ]
  contains "make test failed"
}

@test "CI fails if make test modifies tracked files, but not if they were already modified" {
  adopt
  echo dirty >>old.txt
  run .standard/bin/devstd ci
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  sed 's/@test ! -e broken/@echo more >>old.txt; touch new.txt/' Makefile >m && cat m >Makefile && rm m
  run .standard/bin/devstd ci
  [ "$status" -ne 0 ]
  contains "MAKE-4 make test must not"
  contains "    old.txt"
  [[ $output != *"make check must not"* ]]
}

@test "project tests do not inherit the Git variables of the hook" {
  adopt
  sed 's/@echo ok/@test -z "$$GIT_INDEX_FILE$$GIT_DIR"/' Makefile >m && cat m >Makefile && rm m && git add .
  run git commit -m "feat: a"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "only valid annotated tags can be pushed" {
  adopt
  for tag in 1.0.0 v1.0 v01.0.0 v1.0.0-foo.1 v1.0.0-rc.0; do
    git tag -a "$tag" -m x
    run git push origin "$tag"
    [ "$status" -ne 0 ] || { echo "accepted: $tag"; return 1; }
  done
  git tag v1.0.0
  run git push origin v1.0.0
  [ "$status" -ne 0 ]
  contains "not annotated"
  git tag -f -a v1.0.0 -m x
  run git push origin v1.0.0
  [ "$status" -eq 0 ]
}

@test "published tags cannot be moved or deleted" {
  adopt
  git tag -a v1.0.0 -m x && git push -q origin v1.0.0
  commit "feat: a"
  git tag -f -a v1.0.0 -m x
  run git push -f origin v1.0.0
  [ "$status" -ne 0 ]
  run git push origin :v1.0.0
  [ "$status" -ne 0 ]
  contains "must not be deleted"
}

@test "tags that predate adoption are exempt" {
  adopt
  git tag old-tag HEAD~1
  run git push origin old-tag
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  run .standard/bin/devstd ci
  [ "$status" -eq 0 ]
}

@test "CI checks only the commits after the base" {
  adopt
  git commit -q --allow-empty -nm "feat: a" && git push -q
  git commit -q --allow-empty --no-verify -m "bad"
  base=$(git rev-parse HEAD)
  commit "fix: b"
  run .standard/bin/devstd ci --base "$base"
  [ "$status" -eq 0 ]
  run .standard/bin/devstd ci --base 0000000000000000000000000000000000000000
  [ "$status" -ne 0 ]
}

@test "CI checks the pull request title" {
  adopt
  DEVSTD_PR_TITLE="Update things" run .standard/bin/devstd ci
  [ "$status" -ne 0 ]
  contains "pull request title"
}

@test "CI refuses a shallow clone" {
  adopt
  commit "feat: a" && git push -q
  git clone -q --depth 1 "file://$BATS_TEST_TMPDIR/remote.git" ../shallow
  cd ../shallow
  run .standard/bin/devstd ci
  [ "$status" -ne 0 ]
  contains "shallow clone"
}
