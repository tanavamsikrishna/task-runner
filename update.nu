#!/opt/homebrew/bin/nu

use std/dirs

def jj-run [directory: path, args: list<string>] {
  let result = (
    do {
      cd $directory
      ^jj --no-pager ...$args
    } | complete
  )
  if $result.exit_code != 0 {
    let stderr = $result.stderr | str trim
    let stdout = $result.stdout | str trim
    let detail = if ($stderr | is-not-empty) { $stderr } else { $stdout }
    error make {msg: $"jj ($args | str join ' ') failed in ($directory)(if ($detail | is-not-empty) { $': ($detail)' } else { '' })"}
  }
  $result
}

def is-jj-repo [directory: path] {
  let result = (
    do {
      cd $directory
      ^jj --no-pager root
    } | complete
  )
  $result.exit_code == 0
}

# Dirty unless `@` is the idle placeholder: empty of file changes and
# undescribed. jj has no index; that pair is the git "uncommitted" equivalent.
def is-working-copy-dirty [directory: path] {
  (
    jj-run $directory [--quiet --color never log -r @ --no-graph -T '!empty || description']
    | get stdout
    | str trim
  ) == "true"
}

def bookmark-names-at [directory: path, rev: string] {
  jj-run $directory [
    --quiet
    --color
    never
    bookmark
    list
    -r
    $rev
    -T
    'name ++ "\n"'
  ]
  | get stdout
  | lines
  | each {|n| $n | str trim }
  | where {|n| $n | is-not-empty }
}

# After `jj commit`, the described change is `@-`. Advance lagged bookmarks
# there, create one if missing (colocated git branch name, else `master`),
# and push with `-b` so a first push auto-tracks.
def push-after-commit [directory: path] {
  try {
    jj-run $directory [bookmark advance --to @-]
  } catch { }
  mut names = bookmark-names-at $directory "@-"
  if ($names | is-empty) {
    let git_branch = (
      do {
        cd $directory
        ^git branch --show-current
      } | complete
    )
    let name = if $git_branch.exit_code == 0 and ($git_branch.stdout | str trim | is-not-empty) {
      $git_branch.stdout | str trim
    } else {
      "master"
    }
    jj-run $directory [bookmark set $name -r @-]
    $names = [$name]
  }
  let bookmark_flags = $names | each {|n| ["-b" $n] } | flatten
  jj-run $directory [git push ...$bookmark_flags]
}

def with-directory-status-check [directory: path, commit_message: string, closure_to_run_in_the_directory: closure] {
  let directory = $directory | path expand

  # Idle `@` only: a dirty working copy would be mixed into `jj commit -- .`.
  if not (is-jj-repo $directory) {
    print --stderr $"($directory) is not a jj repository"
  } else if (is-working-copy-dirty $directory) {
    print --stderr $"($directory) working copy is dirty"
  } else {
    dirs add $directory
    try {
      do $closure_to_run_in_the_directory
      if (is-working-copy-dirty $directory) {
        print -e $"Committing and pushing changes under ($directory)"
        jj-run $directory [commit --message $commit_message -- .]
        push-after-commit $directory
      }
    } finally {
      dirs drop
    }
  }
}

dirs add ~/repo
try {
  pnpm update
} finally {
  dirs drop
}
let task_runner_repo = '~/repo/task-runner/'
with-directory-status-check $task_runner_repo "Updated task runner dependencies" {
  bun update
}
