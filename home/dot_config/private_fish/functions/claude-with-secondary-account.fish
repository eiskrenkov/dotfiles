function claude-with-secondary-account --description "Run a Claude Code launcher on the secondary account, with its token from 1Password"
    # Shared by the `-2` launchers: claude-with-secondary-account <launcher> [args].
    # `op run` resolves the reference at launch, so the token is never on disk.
    # It can only start real executables, hence `fish -c` to reach the launcher
    # functions; the `--` after it keeps fish from parsing claude's flags.
    # --no-masking stops op from filtering the TUI's output.
    # CLAUDE_ACCOUNT is for the status line label: Claude Code strips the token
    # from the status line's environment, so it can't be detected directly.
    CLAUDE_ACCOUNT=secondary CLAUDE_CODE_OAUTH_TOKEN="op://TDS/xcd5gmvibsdvpc4nmxl7rzcomm/credential" \
        op run --no-masking -- fish -c '$argv' -- $argv
end
