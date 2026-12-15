{ config, lib, ... }:
{
  programs.worktrunk = {
    enable = true;

    settings = {
      # Keep worktrees inside the repo: <repo>/.worktrees/<branch>
      worktree-path = "{{ repo_path }}/.worktrees/{{ branch | sanitize }}";

      # LLM commit messages during `wt merge` / `wt step commit`.
      commit.generation.command = "CLAUDECODE= MAX_THINKING_TOKENS=0 claude -p --no-session-persistence --model=haiku --tools='' --disable-slash-commands --setting-sources='' --system-prompt=''";

      post-switch.herdr = "herdr worktree open --cwd {{ repo_path }} --path {{ worktree_path }} --label {{ branch }}";

      projects."github.com/CareerPlug/ats".pre-start.claude =
        "rm -rf .claude && ln -s {{ primary_worktree_path }}/.claude .claude && ln -s {{ primary_worktree_path }}/CLAUDE.local.md CLAUDE.local.md && ln -s {{ primary_worktree_path }}/.mcp.json .mcp.json";
      projects."github.com/CareerPlug/ats".post-start.assets = "yarn build";
    };
  };

  # The fish wrapper runs whichever wt is first on PATH, and a dev shell's older
  # version ignores the cd protocol this version's wrapper uses.
  programs.fish.shellInit = ''
    set -g WORKTRUNK_BIN ${lib.getExe config.programs.worktrunk.package}
  '';
}
