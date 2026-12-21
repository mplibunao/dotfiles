# Dotfiles Mapping

How configuration files reach the home directory through Home Manager, and which files stay outside it. [`CODING_STANDARDS.md`](../../CODING_STANDARDS.md#home-manager-modules-and-file-mappings) says which mechanism to choose.

---

## Mechanisms

Home Manager writes a configuration file in one of three ways:

- A **program module** (`programs.<name>`) generates the file from typed options. It gives type-checked settings, sensible defaults, integration with other modules, and documentation through `man home-configuration.nix`.
- **`xdg.configFile`** maps a file under `~/.config/`.
- **`home.file`** maps any other file under the home directory.

By default a mapped file is copied into the Nix store at build time, and the home-directory path is a read-only link to that copy. `config.lib.file.mkOutOfStoreSymlink` instead links the path straight to this checkout, so an edit takes effect without a rebuild. [ADR-019](../decisions/019-store-managed-file-mappings-by-default.md) sets the criteria for that exception.

LaunchAgent plists follow a separate mechanism, described under [LaunchAgent plists](#launchagent-plists).

---

## Dotfile Locations

### Files Managed by Program Modules

| Dotfile | Module | File |
|---------|--------|------|
| `~/.config/git/config` | `programs.git`, `programs.delta` | `modules/git/default.nix` |
| `~/.config/fish/*` | `programs.fish` | `modules/fish/default.nix` |
| `~/.config/starship.toml` | `programs.starship`, reading `starship.toml` beside the module | `modules/starship/default.nix` |
| `~/.ssh/config` | `programs.ssh` | `modules/ssh/default.nix` |
| `~/.config/bat/*` | `programs.bat` | `modules/bat/default.nix` |
| `~/.config/kitty/kitty.conf` | `programs.kitty` | `modules/kitty/default.nix` ([Kitty](kitty.md)) |
| `~/.config/aerospace/aerospace.toml` | `programs.aerospace`, reading `aerospace.toml` beside the module | `modules/aerospace/default.nix` ([AeroSpace](aerospace.md)) |

### Files Managed via xdg.configFile and home.file

| Dotfile | Source | Mapping |
|---------|--------|---------|
| `~/.config/opencode/opencode.jsonc` | `modules/llm-tools/opencode.jsonc` | `xdg.configFile` in `modules/llm-tools/default.nix` |
| `~/.cursor/mcp.json` | `modules/llm-tools/cursor-mcp.json` | `home.file` in `modules/llm-tools/default.nix` |
| `~/.local/bin/opencode` | Pinned upstream package in `/nix/store` | `home.file` in `modules/llm-tools/default.nix` |

Home Manager store-manages only `~/.config/opencode/opencode.jsonc` through `xdg.configFile`; its local authentication file and configuration directory remain outside Home Manager ownership. The exact-file mapping retains non-secret model defaults, and per-session choices stay with the operator. Cursor's exact-file mapping preserves the existing direct RepoPrompt entry and adds Executor. See [ADR-023](../decisions/023-opencode-cursor-client-config-ownership.md) for the ownership boundary and activation sequence.

The OpenCode executable entry is a store-managed link to the same immutable executable installed by Tier 1. It is a RepoPrompt GUI discovery bridge, not a wrapper or second package. Unlike ADR-012's `mkOutOfStoreSymlink` shims for frequently edited repository scripts, this mapping follows ADR-019's store-managed default. The [OpenCode runbook](runbooks/opencode-repoprompt.md#opencode-prerequisites-collisions) has the checks to run before activating it.

### Files Linked out of the Store

These paths point into a working checkout through `mkOutOfStoreSymlink`, so editing the repository file changes the live one. All but the last row point into this repository:

| Path | Repository file | Module |
|------|-----------------|--------|
| `~/.config/karabiner` | `modules/karabiner/config/` | `modules/karabiner/default.nix` |
| `~/.config/fish/functions` | `modules/fish/functions/` ([Fish](fish.md)) | `modules/fish/default.nix` |
| `~/.config/tinycast/settings.json` | `modules/tinycast/settings.json` ([TinyCast](tinycast.md)) | `modules/tinycast/default.nix` |
| `~/.cloudflared/config.yml` | `modules/cloudflared/config.yml` | `modules/cloudflared/default.nix` |
| `~/.local/bin/nix-ops`, `nix-verify`, `nix-locate`, `claude-proxy-route`, `cli-proxy-dashboard-setup` | `scripts/` | `modules/nix-ops-tools/default.nix` |
| `~/.local/bin/claude-launch`, `codex-launch` | `scripts/` in the claude-toolkit checkout, `~/Projects/personal/ai/claude-toolkit` | `modules/llm-tools/default.nix` |

### Forced Mappings

A mapping with `force = true` skips Home Manager's collision check, but activation still applies `backupFileExtension = "backup"` from `hosts/m5-mbp/configuration.nix`. A file or directory at the target moves to `<target>.backup`, and activation replaces a symlink without a backup. The move doesn't check for an existing `<target>.backup`: it overwrites a backup file, and a directory target lands inside an old backup directory. This happens on any switch where something other than Home Manager's link occupies the target, so before you apply, move aside any `<target>.backup` you want to keep. Functions saved with `funcsave` into a real `~/.config/fish/functions` directory end up in `~/.config/fish/functions.backup`. Each row links to the line that sets `force = true`:

| Path | Declaration |
|------|-------------|
| `~/.cloudflared/config.yml` | [`modules/cloudflared/default.nix`](../../modules/cloudflared/default.nix#L20) |
| `~/.config/fish/functions` (directory) | [`modules/fish/default.nix`](../../modules/fish/default.nix#L53) |
| `~/.config/karabiner` (directory) | [`modules/karabiner/default.nix`](../../modules/karabiner/default.nix#L27) |
| `~/.local/bin/claude-launch` | [`modules/llm-tools/default.nix`](../../modules/llm-tools/default.nix#L75) |
| `~/.local/bin/codex-launch` | [`modules/llm-tools/default.nix`](../../modules/llm-tools/default.nix#L79) |
| `~/.local/bin/nix-locate` | [`modules/nix-ops-tools/default.nix`](../../modules/nix-ops-tools/default.nix#L38) |
| `~/.local/bin/nix-verify` | [`modules/nix-ops-tools/default.nix`](../../modules/nix-ops-tools/default.nix#L42) |
| `~/.local/bin/nix-ops` | [`modules/nix-ops-tools/default.nix`](../../modules/nix-ops-tools/default.nix#L46) |
| `~/.local/bin/cli-proxy-dashboard-setup` | [`modules/nix-ops-tools/default.nix`](../../modules/nix-ops-tools/default.nix#L50) |
| `~/.local/bin/claude-proxy-route` | [`modules/nix-ops-tools/default.nix`](../../modules/nix-ops-tools/default.nix#L54) |

To check this list against the code, search `modules/` and `home/` for `force = true` and skip the matches in comments. Recovery from an ordinary collision is in [Troubleshooting](troubleshooting.md#file-is-in-the-way).

### LaunchAgent plists

launchd reads `~/Library/LaunchAgents` at login, which can be before the `/nix/store` volume mounts. At that login, a plist that links into the store can fail to load, and so can a program that runs from the store before the volume mounts. Each of the five LaunchAgents below has a regular plist outside the store, and its program starts only after `/bin/wait4path /nix/store` returns. `wait4path` is a macOS command that returns once the path exists.

| Agents | Plist installed by |
|--------|--------------------|
| `com.mp.cli-proxy-env`, `org.nix-community.home.aerospace` | Home Manager's `launchd.agents`, which writes the regular file and adds the wait |
| `com.mp.cli-proxy-api`, `com.mp.cli-proxy-dashboard`, `com.mp.executor` | An activation entry in each module, described below |

`launchd.agents` reloads an agent whose plist changed, which would restart a running Executor and start a stopped one. Because of that, the modules in the second row load their own jobs and use [`modules/launch-agent-file.nix`](../../modules/launch-agent-file.nix) only for the plist:

- It renders the plist with the program run as `/bin/sh -c '/bin/wait4path /nix/store && exec <program and arguments>'`.
- Each module's install entry copies the plist to `~/Library/LaunchAgents/<label>.plist` with mode `0444`. It replaces a link, such as the store link an older generation made, or a file whose content differs, and leaves a file whose content already matches. The entry runs between Home Manager's `linkGeneration` and `onFilesChange` steps, before any of the three loaders, so a loader that fails the switch can't leave a plist unwritten.
- Each module's loader then loads the job. The proxies reload a job whose plist changed ([CLIProxyAPI runbook](runbooks/cli-proxy-api.md#switch)). Executor's loader bootstraps a job that launchd doesn't have. It never restarts or starts a loaded job. When the job needs one of those, the switch prints the commands to run. A later switch has no record that the definition changed, so keep the printed commands until you restart Executor ([`modules/executor/launch-agent.nix`](../../modules/executor/launch-agent.nix)).
- Setting a module's `enable` option to `false` makes the next switch boot the job out and remove the plist.

[`modules/kokoro-tts/default.nix`](../../modules/kokoro-tts/default.nix) is off on this host and still maps its plist with `home.file`.

If one of the three agents in the second row isn't loaded after a reboot, follow [A LaunchAgent is missing after a reboot](troubleshooting.md#a-launchagent-is-missing-after-a-reboot).

---

## Program Module Examples

The modules named in the tables above are the current configuration. Each shows how to write that program's options:

- [`modules/git/default.nix`](../../modules/git/default.nix) sets the identity under `programs.git.settings.user` and configures Delta through the separate `programs.delta` module.
- [`modules/fish/default.nix`](../../modules/fish/default.nix) sets abbreviations, init scripts, and plugins through `programs.fish`.
- [`modules/starship/default.nix`](../../modules/starship/default.nix) reads its settings from the TOML file beside the module.

---

## File Mapping Example

For an app with no Home Manager module, map its file from the module folder or write it inline:

```nix
# modules/myapp/default.nix
{ config, ... }:
{
  # Option 1: source from a file beside the module
  xdg.configFile."myapp/config".source = ./config;

  # Option 2: inline text
  xdg.configFile."myapp/config".text = ''
    setting = value
  '';

  # A file outside ~/.config
  home.file.".myapprc".source = ./myapprc;
}
```

---

## Adding a Mapping

1. **Find the file.** Check which configuration file the app reads, for example `~/.config/myapp/config`.
2. **Check for a Home Manager module.** Search the options with `man home-configuration.nix | grep -i myapp`, or at https://home-manager-options.extranix.com/.
3. **Write the module** in `modules/myapp/default.nix`, using `programs.myapp` when a module exists and a file mapping otherwise.
4. **Import it** in `home/mp/darwin.nix`:

   ```nix
   imports = [
     ../../modules/myapp
   ];
   ```

5. **Stage and build** it with the [command ladder](command-ladder.md).

If activation stops because a file is already in the way, follow [Activation Errors](troubleshooting.md#file-is-in-the-way) in Troubleshooting.

On a fresh machine, don't create configuration files by hand for things Home Manager will manage. Let it generate them first, and add local overrides through Home Manager options.

---

## What NOT to Manage via HM

Some files should remain manual:

| File | Reason |
|------|--------|
| `~/.ssh/id_*` | Private keys, generate per-machine |
| `~/.config/gh/hosts.yml` | Auth tokens, per-machine |
| `~/.config/gcloud/...` | Auth, per-machine |
| `.env` files | Secrets |
| `${XDG_DATA_HOME:-$HOME/.local/share}/opencode/opencode.db` | OpenCode-owned credentials (`credential` table) and session data; must not enter Git or the Nix store |
| `~/.config/opencode` directory and project `opencode.json`/`.jsonc`/`.opencode` | App-owned and project configuration; only the global `opencode.jsonc` file has exact-file Home Manager ownership under ADR-023 |
| `~/.executor` | Executor-owned database and service access key; created by the service |
| `~/.local/share/executor` | Executor-owned upstream OAuth token store; back up and restore together with `~/.executor` |
| `~/.config/executor-gateway/scope`, `~/.local/state/executor` | Executor workspace and service logs; `modules/executor/default.nix` only creates the folders (mode 0700) |
| IDE project settings | Local preferences |

The [OpenCode runbook](runbooks/opencode-repoprompt.md#opencode-ephemeral-mcp) covers how RepoPrompt's OpenCode launches supply their MCP entry and how to clean up a persistent one.

---

## Quick Reference

| Config Type | HM Mechanism | Example |
|-------------|--------------|---------|
| Has HM module | `programs.<name>` | `programs.git.enable = true;` |
| `~/.config/*` | `xdg.configFile` | `xdg.configFile."app/config".source = ./config;` |
| `~/*` | `home.file` | `home.file.".somerc".source = ./somerc;` |
| Inline text | `.text` | `home.file.".somerc".text = "";` |
| Live link to this checkout | `config.lib.file.mkOutOfStoreSymlink` | ADR-019 exceptions only |
