load helper

try() { git commit --allow-empty -m "$1"; }

@test "valid messages are accepted" {
  adopt
  for message in "feat: a" "fix(api): b" "chore!: c" "refactor(a/b)!: d" "feat: añade búsqueda"; do
    run try "$message"
    [ "$status" -eq 0 ] || { echo "$message: $output"; return 1; }
  done
}

@test "invalid messages are rejected" {
  adopt
  for message in "a change" "Feat: a" "feature: a" "feat:a" "feat():  a" "feat: a." "#12 a" "Merge things"; do
    run try "$message"
    [ "$status" -ne 0 ] || { echo "accepted: $message"; return 1; }
  done
  contains "Expected: <type>"
}

@test "a body needs a blank line before it" {
  adopt
  run try "feat: a"$'\n'"body"
  [ "$status" -ne 0 ]
  run try "feat: a"$'\n\n'"body"
  [ "$status" -eq 0 ]
}

@test "a long first line only gives a warning" {
  adopt
  run try "feat: $(printf 'a%.0s' {1..80})"
  [ "$status" -eq 0 ]
  contains "72 recommended"
}

@test "comments and the verbose diff are not part of the message" {
  adopt
  echo x >x && git add x
  GIT_EDITOR='f() { { echo "feat: x"; cat "$1"; } >"$1.new"; mv "$1.new" "$1"; }; f' run git commit -v
  [ "$status" -eq 0 ]
  [ "$(git log -1 --format=%s)" = "feat: x" ]
}

@test "merges and default reverts are accepted" {
  adopt
  git switch -qc other
  echo x >other.txt && git add . && git commit -qm "feat: other"
  git switch -q main && commit "fix: main"
  run git merge --no-ff other
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  run git revert --no-edit HEAD^2
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  run .standard/bin/devstd ci
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "fixup commits are accepted locally and rejected in CI" {
  adopt
  commit "feat: a"
  run try "fixup! feat: a"
  [ "$status" -eq 0 ]
  run .standard/bin/devstd ci
  [ "$status" -ne 0 ]
  contains COMMIT-6
}

@test "make commit builds the message" {
  adopt
  echo x >x && git add x
  run make -s commit < <(printf '%s\n' 1 api "add search" "removes /find" "First line." "Second line." "")
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(git log -1 --format=%B)" = "feat(api)!: add search

First line.
Second line.

BREAKING CHANGE: removes /find" ]
}

@test "make commit needs staged changes" {
  adopt
  run make -s commit
  [ "$status" -ne 0 ]
  contains "nothing is staged"
}
