-- Rex: https://www.superlogical.com/rex/docs/customize/config
--
-- Mirrors the Ghostty → tmux bindings (~/.config/ghostty/config) and Muxify's
-- palettes (~/.config/muxify/config.yaml), using Rex's own sessions/tabs/panes
-- instead of tmux. After changing this file: `rex config reload`.

local HOME = os.getenv("HOME")
local FISH = "/opt/homebrew/bin/fish"
local REX = "/opt/homebrew/bin/rex"
local SHELL = "com.superlogical.terminal.shell"
local TERMINAL = "com.superlogical.terminal"

-- -- helpers -----------------------------------------------------------------

-- Working directory of the focused pane. Rex reports it as a file:// URL when
-- the shell uses OSC 7 (fish does), as a plain path otherwise.
local function pane_dir()
  local r = rex.block.call(TERMINAL, "pwd", {})
  local pwd = r and r.pwd
  if not pwd then return HOME end
  local path = pwd:match("^file://[^/]*(/.*)$")
  if not path then return pwd end
  return (path:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

-- Run a fish snippet with the pane's directory as $argv[1]. Goes through fish
-- because the Rex server doesn't have the shell's PATH or $GUI_EDITOR.
local function fish_action(name, title, code)
  rex.action{
    name = name,
    title = title,
    run = function()
      local r, err = rex.exec({ FISH, "-c", code, pane_dir() }, { timeout = 20 })
      if not r then error(err, 0) end
      if not r.ok then error(r.stderr ~= "" and r.stderr or (name .. " failed"), 0) end
    end,
  }
end

-- Run a fish command in a floating pane that closes with it (tmux display-popup).
local function popup_action(name, title, code)
  rex.action{
    name = name,
    title = title,
    run = function()
      local _, err = rex.session.new_layer{
        bounds = { 0.05, 0.05, 0.9, 0.9 },
        focus = true,
        layout = rex.layout.block{
          flavor = SHELL,
          options = { command = { FISH, "-c", code }, cwd = pane_dir() },
        },
      }
      if err then error(err, 0) end
    end,
  }
end

-- -- project switcher --------------------------------------------------------

-- Same roots as Muxify's sessions.paths, plus every git worktree of the repos
-- in them. Prints "<kind>\t<path>\t<repo>"; roots that don't exist are skipped,
-- so ~/tds needs no per-machine templating.
local SCAN = [[
cd "$HOME" || exit 1
for d in .local/share/chezmoi dev/* dev tds/* tds; do
  [ -d "$d" ] || continue
  if [ -f "$d/.git" ]; then kind=worktree; else kind=project; fi
  printf '%s\t%s\t\n' "$kind" "$HOME/$d"
done
for g in .local/share/chezmoi/.git/worktrees/*/gitdir dev/*/.git/worktrees/*/gitdir tds/*/.git/worktrees/*/gitdir; do
  [ -f "$g" ] || continue
  IFS= read -r p < "$g"
  p=${p%/.git}
  [ -d "$p" ] || continue
  repo=${g%/.git/worktrees/*}
  printf 'worktree\t%s\t%s\n' "$p" "${repo##*/}"
done
exit 0
]]

local function tilde(path)
  if path:sub(1, #HOME + 1) == HOME .. "/" then return "~" .. path:sub(#HOME + 1) end
  return path
end

local function basename(path) return path:match("([^/]+)/*$") end

-- Projects in scan order. `label` doubles as the Rex session's label, which is
-- how a running project is recognised — so it has to be unique.
local function list_projects()
  local r, err = rex.exec({ "/bin/sh", "-c", SCAN }, { timeout = 10 })
  if not r then error(err, 0) end
  if not r.ok then error(r.stderr, 0) end

  local projects, seen, count = {}, {}, {}
  for kind, path, repo in r.stdout:gmatch("([^\t\n]*)\t([^\t\n]*)\t([^\t\n]*)\n") do
    if not seen[path] then
      seen[path] = true
      local label = basename(path)
      if repo ~= "" then label = repo .. "/" .. label end
      count[label] = (count[label] or 0) + 1
      projects[#projects + 1] = { kind = kind, path = path, label = label }
    end
  end
  -- Same name under two roots: fall back to the path, e.g. "~/dev/foo".
  for _, p in ipairs(projects) do
    if count[p.label] > 1 then p.label = tilde(p.path) end
  end
  return projects
end

-- Sessions on this machine, or on `host`. Goes through the CLI because rex.call
-- talks to whichever server owns the focused session, which may be remote.
-- The short timeout keeps an offline host from holding up the picker.
local function list_sessions(host)
  local argv = { REX, "--timeout", "2s", "ls", "--json" }
  if host then argv[#argv + 1] = "-S"; argv[#argv + 1] = host end
  local r, err = rex.exec(argv, { timeout = 5 })
  if not r then return nil, err end
  if not r.ok then return nil, r.stderr end
  local listed, decode_err = rex.json.decode(r.stdout)
  if not listed then return nil, decode_err end
  return listed.sessions or {}
end

rex.action{
  name = "projects",
  title = "Go to Project…",
  description = "Switch to a running session on any host, or start one here in a project or worktree",
  keywords = "session worktree pop muxify",
  args = { path = "string?" }, -- skips the picker: rex do projects path=~/dev/foo
  run = function(ctx, args)
    local projects = list_projects()
    local sessions, err = list_sessions()
    if not sessions then error(err, 0) end

    local by_label, by_path = {}, {}
    for _, p in ipairs(projects) do
      by_label[p.label] = p
      by_path[p.path] = p
    end

    -- Live sessions first (this machine's, then other hosts'), then everything
    -- that isn't running here yet. Only local sessions count as `live`: helix
    -- running on M1 must not hide or replace helix on this machine.
    local items, live, is_remote = {}, {}, {}
    for _, s in ipairs(sessions) do
      local p = by_label[s.label]
      if p and not live[p.path] then live[p.path] = s.session_id end
      items[#items + 1] = {
        id = s.session_id,
        title = s.label,
        subtitle = p and tilde(p.path) or nil,
        icon = "terminal",
        detail = s.session_id == ctx.session_id and "current" or "running",
      }
    end
    for _, host in ipairs(rex.servers()) do
      local remote, remote_err = list_sessions(host)
      if not remote then rex.log("warn", "projects: skipping " .. host .. ": " .. remote_err) end
      for _, s in ipairs(remote or {}) do
        is_remote[s.session_id] = true
        items[#items + 1] = {
          id = s.session_id,
          title = s.label,
          subtitle = "on " .. host,
          icon = "server",
          detail = s.session_id == ctx.session_id and "current" or "running",
        }
      end
    end
    for _, p in ipairs(projects) do
      if not live[p.path] and #items < 2000 then
        items[#items + 1] = {
          id = p.path,
          title = p.label,
          subtitle = tilde(p.path),
          icon = p.kind == "worktree" and "branch" or "folder",
        }
      end
    end

    local choice = args.path and args.path:gsub("^~", HOME):gsub("(.)/+$", "%1")
    if not choice then
      local why, detail
      choice, why, detail = rex.ui.pick{
        title = "Go to…",
        placeholder = "Filter projects",
        items = items,
      }
      if not choice then
        if why == "cancelled" or why == "timeout" then return end
        error(detail or why, 0)
      end
    end

    local session_id = live[choice]
    if not session_id and choice:find("^session:") then session_id = choice end
    if not session_id then
      local p = by_path[choice]
      if not p then error("not a project: " .. choice, 0) end
      -- CLI for the same reason as list_sessions: always create it here.
      local r, create_err = rex.exec({ REX, "new", p.label, "-c", p.path, "--json" }, { timeout = 15 })
      if not r then error(create_err, 0) end
      if not r.ok then error(r.stderr, 0) end
      local created, decode_err = rex.json.decode(r.stdout)
      if not created then error(decode_err, 0) end
      session_id = created.session_id
    end

    if ctx.client_id then
      if is_remote[session_id] then
        -- session.select fails for other hosts' sessions ("no host lists it"),
        -- so open what the sidebar's Copy Session Link gives.
        local r, open_err = rex.exec({ "/usr/bin/open", "rex://session/" .. session_id }, { timeout = 5 })
        if not r then error(open_err, 0) end
        if not r.ok then error(r.stderr, 0) end
      else
        rex.client.queue("session.select", { session_id = session_id })
      end
    end
    return { session_id = session_id }
  end,
}

rex.bind("cmd+p", "projects")
rex.bind("cmd+k", "projects")
rex.bind("cmd+i", "pane.view_activity") -- Muxify's Agents palette

-- -- panes -------------------------------------------------------------------
-- Already Rex defaults, same as Ghostty/tmux: cmd+t, cmd+1…9, cmd+w,
-- cmd+shift+d (split down), cmd+shift+enter (zoom), cmd+shift+p (commands).

rex.bind("cmd+shift+r", "pane.split", { direction = "right" })
rex.bind("cmd+shift+u", "pane.split", { direction = "up" })
rex.bind("cmd+shift+l", "pane.split", { direction = "left" })

-- Rex splits on these by default; in tmux they move focus.
for _, direction in ipairs({ "left", "right", "up", "down" }) do
  rex.bind("cmd+shift+" .. direction, "pane.focus", { direction = direction })
end

-- Rex jumps between prompts on these by default; in tmux they scroll.
rex.bind("cmd+up", "client.scroll.pages", { count = -0.5 })
rex.bind("cmd+down", "client.scroll.pages", { count = 0.5 })

-- -- tools -------------------------------------------------------------------
-- Same fish functions and scripts the tmux bindings call.

popup_action("lazygit", "Git: Lazygit", "lazygit")
-- CMD_PALETTE_POPUP: plain fzf rather than `fzf --tmux`.
popup_action("git_log", "Git: Browse Commit Log", "CMD_PALETTE_POPUP=1 glo")
fish_action("sublime_merge", "Git: Open Sublime Merge", "open-in-sublime-merge $argv[1]")
fish_action("github", "Git: Open Repo on GitHub", "open-in-github $argv[1]")
fish_action("gui_editor", "Open Project in GUI Editor",
  "~/.config/tmux/scripts/sync-editor.sh --focus $argv[1]")

rex.action{
  name = "commit_this",
  title = "Claude: Commit This",
  run = function()
    -- Enter goes in a separate write a beat later: in one burst Claude Code
    -- takes it as pasted text and doesn't submit (see tmux pane-send-prompt.sh).
    -- rex.sleep doesn't exist in config files, hence the exec.
    local _, err = rex.block.call(TERMINAL, "write", { data = "commit this" })
    if err then error(err, 0) end
    rex.exec({ "/bin/sleep", "0.15" })
    _, err = rex.block.call(TERMINAL, "write", { data = "\r" })
    if err then error(err, 0) end
  end,
}

rex.bind("cmd+g", "lazygit")
rex.bind("cmd+l", "git_log")
rex.bind("cmd+shift+m", "sublime_merge")
rex.bind("cmd+shift+k", "github")
rex.bind("cmd+shift+e", "gui_editor")
rex.bind("cmd+.", "commit_this")

-- -- app settings ------------------------------------------------------------

-- Rex can't take app settings from this file yet (rex.set only covers resume
-- rules), but each one is also a client action. Run "Apply Dotfiles Settings"
-- from the command palette once per machine, and again after editing the list.
local SETTINGS = {
  { "terminal.typography.font", "TX-02" },
  { "terminal.typography.size", 14 },
  { "terminal.advanced_fonts.smoothing", true }, -- Ghostty's font-thicken
  { "terminal.colors.display_p3", true },        -- window-colorspace
  { "interface.undo_close.confirm", "never" },   -- confirm-close-surface
  { "interface.panes.headers", "always_show" },  -- pane-border-status
}

rex.action{
  name = "apply_settings",
  title = "Apply Dotfiles Settings",
  description = "Font, colors, pane headers and closing behaviour from init.lua",
  run = function()
    for _, s in ipairs(SETTINGS) do
      rex.client.queue("client.setting." .. s[1], { value = s[2] })
    end
  end,
}
