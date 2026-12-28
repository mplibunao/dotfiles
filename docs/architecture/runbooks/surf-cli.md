# Surf CLI setup and upgrades

## Ownership

Install the official [`surf-cli` npm package](https://www.npmjs.com/package/surf-cli), published from [nicobailon/surf-cli](https://github.com/nicobailon/surf-cli). npm owns the CLI and extension files. Chrome loads the extension, and Surf's bundled installer registers the native host that connects Chrome to the CLI.

Use npm for Surf to keep upgrades aligned with upstream installation instructions. Node comes from mise under the [Node runtime decision](../../decisions/020-nodejs-via-mise.md). Nix owns the surrounding shell configuration. npm owns this global package. Nix switches and generation rollbacks don't change the installed Surf version.

The verified installation on 2026-11-30 uses CLI version **2.26.0** with mise Node **24**. Update this version record after a verified upgrade. Pinning the CLI version records the intended release. It doesn't lock every transitive dependency for a future reinstall.

| Component | Location |
| --- | --- |
| CLI executable | `~/.npm-global/bin/surf` |
| Official package | `~/.npm-global/lib/node_modules/surf-cli` |
| Chrome extension folder | `~/.npm-global/lib/node_modules/surf-cli/dist` |
| Native host launcher | `~/Library/Application Support/surf-cli/host-wrapper.sh` |
| Chrome registration | `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/surf.browser.host.json` |
| Agent skill | `~/.npm-global/lib/node_modules/surf-cli/skills/surf` |

## Fresh machine setup

Complete the dotfiles bootstrap and mise Node setup first. From the home directory, check `node --version`, `npm prefix -g`, and `npm config get ignore-scripts`. The global npm prefix should be `~/.npm-global`; the current setup suppresses package install scripts, so native host registration is explicit.

Install the recorded release:

```sh
npm install -g surf-cli@2.26.0
surf --version
SURF_NODE_PATH="$(command -v surf-host-node)" surf install --browser chrome
```

The bundled installer writes Chrome's registration and a launcher with the Node executable path. `SURF_NODE_PATH` makes that path `surf-host-node`, a command from `modules/surf` that puts ffmpeg on PATH and runs mise's Node. Without it, `surf video.start` fails with `ffmpeg_missing`, because Chrome starts the host with launchd's PATH, which has no ffmpeg. Since 2.26.0 every Surf build has the extension ID `oaclimdkkglbnpekeignmjenkodkaaka`, and the installer registers that ID by default.

In Chrome, open `chrome://extensions`, enable Developer mode, choose **Load unpacked**, and select the extension folder in the table. Then run the verification steps below and create the skill links as [Agent skill and separate services](#agent-skill-and-separate-services) describes. If the Node executable or package location changes later, repeat registration and reload the extension.

## Upgrade or restore an earlier release

1. Record `surf --version` and read the target release's [release notes](https://github.com/nicobailon/surf-cli/releases) and installation instructions. Inspect source when a packaging change or failure needs explanation.
2. Confirm the executable with `command -v surf` and the global directory with `npm prefix -g`. The package directory should contain the official package rather than a link to a development checkout.
3. Run `npm install -g surf-cli@VERSION`, replacing `VERSION` with the chosen release. Use the same command with the previously recorded version to restore it.
4. Reload Surf at `chrome://extensions` so Chrome loads the updated files. Register the native host again as well when the release notes ask for it, when the Node or package path changed, or when the change crosses 2.26.0 in either direction, because releases before 2.26.0 have a different extension ID.
   - To 2.26.0 or later: run `SURF_NODE_PATH="$(command -v surf-host-node)" surf install --browser chrome` before the reload.
   - To a release before 2.26.0: follow that release's installation instructions. The procedure recorded for 2.22.0 is to reload, check that the enabled Surf entry is the one loaded from the extension folder in the table, copy its extension ID, run `surf install EXTENSION_ID --browser chrome`, and reload again. If no enabled entry comes from that folder, load it with **Load unpacked** first. I haven't run this since the upgrade to 2.26.0.
5. After an upgrade across 2.26.0, `chrome://extensions` lists two Surf cards, and the card under the old extension ID is off. Remove that card before Chrome next starts. Otherwise Chrome keeps the old ID saved for the same folder, skips the folder at startup because that ID no longer matches the manifest's, and Surf doesn't load. A downgrade across 2.26.0 should leave the card under the fixed ID as the stale one, but I haven't checked a downgrade. If Chrome has already restarted, follow [Surf missing after a Chrome restart](#surf-missing-after-a-chrome-restart).
6. Run the verification below. Update the verified version record after a successful upgrade.

The package stays at the same npm location across upgrades. Chrome's displayed extension version comes from `dist/manifest.json`. Since 2.24.0 it matches `surf --version`, and `surf doctor` prints the CLI, native host, and extension versions on one line.

The npm release-age policy is seven days. If an explicitly approved upgrade needs an exception, scope it to that invocation and package:

```sh
npm install -g surf-cli@VERSION --min-release-age-exclude=surf-cli
```

This leaves the age rule in place for dependencies. Confirm `npm config get min-release-age` still returns `7` and `npm config get min-release-age-exclude` has no persistent exception after the operation.

## Verification

```sh
surf --version
surf doctor
surf session.ensure surf-install-check https://example.com
surf --session surf-install-check page.text
```

Expect the selected CLI version, a passing doctor report, and the Example Domain page text. `session.ensure` opens the page in a Chrome window of its own. A `page.text` that runs before the page has loaded fails with "Content script not loaded". Run it again. After the read succeeds, or when you abandon the check, close the session and its window with `surf session.close surf-install-check`. A passing doctor report checks the connection and registration; the page read checks an actual browser operation.

Release 2.22.0 takes the third command as `surf --session surf-install-check session.ensure surf-install-check https://example.com --tab`. It opens a tab instead of a window. Close that tab with `surf tab.close TAB_ID`, using the tab ID that `session.ensure` returned.

For a registration failure, compare Chrome's extension ID with the manifest's allowed origins and check that the launcher's Node and host paths exist. For unexpected command behavior, confirm that `surf` resolves to the official global package before investigating upstream changes.

### Surf missing after a Chrome restart

If Chrome restarts after an upgrade across 2.26.0, `surf doctor` reports that `/tmp/surf.sock` doesn't exist, and `chrome://extensions` has no Surf card, Chrome still holds a saved entry for the old extension ID. It skips the extension folder at startup and doesn't report an error. No card is listed for that entry, so no Remove button can delete it.

1. **Until the next restart:** load the extension folder from the table with **Load unpacked**.
2. **Across restarts:** quit Chrome and copy `~/Library/Application Support/Google/Chrome/Default/Secure Preferences` to a backup. `Default` is the Chrome profile that loads Surf. Before 2.26.0, Chrome derived the ID from the folder path, and for the folder in the table the old ID is `jnldnilmecjepfmlgmceiafgkkelekob`. Delete that ID's key from `extensions.settings` and from `protection.macs.extensions.settings` in the file, with `jq -c 'del(.extensions.settings[$id], .protection.macs.extensions.settings[$id])' --arg id OLD_ID`, writing to a temporary file and moving it into place. Start Chrome and check that `surf doctor` passes without **Load unpacked**, then delete the backup. On 2026-12-01, Chrome 158 accepted this edit and kept the other settings.

## Agent skill and separate services

The installed package supplies the agent skill in `skills/surf/`. Claude Toolkit's `codex-sync-skills` has that folder as a source and links it into each harness's skills folder, so the skill changes with the package. `surf install` makes the same link at `~/.claude/skills/surf`. The links keep working across upgrades, because the package stays at the same path. `~/.claude/skills/surf`, `~/.codex/skills/surf`, and `~/.agents/skills/surf` should each be a link to the package's folder. Where one isn't, as on a fresh machine, run `pnpm sync:skills -- --apply --skills-only` in Claude Toolkit after installing Surf. Toolkit's `docs/workflows/codex-skill-sync.md` describes the tool. The skill isn't edited on this machine.

The fork repository in `~/references/ai/surf-cli`, the global CloakBrowser package, and `~/.surf` browser data have separate ownership. Surf package upgrades preserve them.
