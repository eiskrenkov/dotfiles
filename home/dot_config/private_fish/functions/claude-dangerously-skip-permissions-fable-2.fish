function claude-dangerously-skip-permissions-fable-2 --description "Launch Claude Code (Fable) on the secondary account, skipping permission prompts"
    # Behind the `cldf-2` alias. Same as `cldf`, but on the secondary account.
    claude-with-secondary-account claude-dangerously-skip-permissions-fable $argv
end
