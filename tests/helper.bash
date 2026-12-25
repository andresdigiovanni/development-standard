# Each test runs in a new project with its own bare remote.

SOURCE_ROOT=$(cd "$BATS_TEST_DIRNAME/.." && pwd -P)
DEVSTD="$SOURCE_ROOT/.standard/bin/devstd"

setup() {
  # Hooks export these, and the tests must not touch the real repository.
  # shellcheck disable=SC2046
  unset $(git rev-parse --local-env-vars) DEVSTD_RELEASING DEVSTD_BASE DEVSTD_PR_TITLE MAKEFLAGS MAKELEVEL
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 NO_COLOR=1
  export GIT_AUTHOR_NAME=Test GIT_AUTHOR_EMAIL=test@example.com
  export GIT_COMMITTER_NAME=Test GIT_COMMITTER_EMAIL=test@example.com
  export GIT_EDITOR=true
  mkdir "$BATS_TEST_TMPDIR/project"
  cd "$BATS_TEST_TMPDIR/project" || return 1
  git init -q
  git symbolic-ref HEAD refs/heads/main
}

# A project that has adopted the standard, with its hooks and a remote.
adopt() {
  echo old >old.txt
  git add . && git commit -qm "Old message without a convention"
  printf 'check:\n\t@echo ok\ntest:\n\t@test ! -e broken\n' >Makefile
  "$DEVSTD" init "$@" 2>/dev/null
  make -s setup 2>/dev/null
  git add . && git commit -qm "chore: adopt development-standard" 2>/dev/null
  git init -q --bare "$BATS_TEST_TMPDIR/remote.git"
  git -C "$BATS_TEST_TMPDIR/remote.git" symbolic-ref HEAD refs/heads/main
  git remote add origin "$BATS_TEST_TMPDIR/remote.git"
  git push -q -u origin main 2>/dev/null
}

commit() { # MESSAGE...
  local message
  for message in "$@"; do
    echo "$message" >>log.txt
    git add log.txt
    git commit -qm "$message" 2>/dev/null
  done
}

set_config() { # KEY VALUE
  sed "s|^$1=.*|$1=$2|" .standard/config >config.new
  cat config.new >.standard/config
  rm config.new
}

contains() { # TEXT
  case $output in *"$1"*) ;; *) echo "missing: $1"; echo "output: $output"; return 1 ;; esac
}
