function claude-dangerously-skip-permissions-opus-2 --description "Launch Claude Code (Opus) on the secondary account, skipping permission prompts"
    # Behind the `cldo-2` alias. Same as `cldo`, but on the secondary account.
    claude-with-secondary-account claude-dangerously-skip-permissions-opus $argv
end
