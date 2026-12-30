function claude-trust-folder --description "Mark the current folder as trusted in Claude Code's config"
    # Called by the skip-permissions launcher, so agents spawned without a person
    # watching don't stop at "Trust this folder?". On any problem it changes
    # nothing, and Claude Code shows its prompt as usual.
    set -l config $HOME/.claude.json
    set -q CLAUDE_CONFIG_DIR; and set config $CLAUDE_CONFIG_DIR/.claude.json
    set config (path resolve $config)
    set -l folder (pwd -P)

    # Trust covers subfolders, so never record it for the home folder or above.
    string match -q -- "$folder/*" (path resolve $HOME)/; and return 0
    test "$folder" = /; and return 0
    test -s $config; and type -q jq; or return 0
    jq -e --arg dir $folder '.projects[$dir].hasTrustDialogAccepted == true' $config >/dev/null 2>&1; and return 0

    # Running sessions rewrite this file under the same lock directory.
    set -l lock $config.lock
    set -l tries 0
    while not mkdir $lock 2>/dev/null
        set tries (math $tries + 1)
        test $tries -ge 20; and return 0
        sleep 0.1
    end

    set -l tmp (mktemp $config.XXXXXX)
    and jq --arg dir $folder '.projects[$dir].hasTrustDialogAccepted = true' $config >$tmp 2>/dev/null
    and test -s $tmp
    and mv -f $tmp $config
    or rm -f $tmp
    rmdir $lock 2>/dev/null
    return 0
end
