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
surf install --browser chrome
```

The bundled installer writes Chrome's registration and a launcher with the Node executable path. Since 2.26.0 every Surf build has the extension ID `oaclimdkkglbnpekeignmjenkodkaaka`, and the installer registers that ID by default.

In Chrome, open `chrome://extensions`, enable Developer mode, choose **Load unpacked**, and select the extension folder in the table. Then run the verification steps below. If the Node executable or package location changes later, repeat registration and reload the extension.

## Upgrade or restore an earlier release

1. Record `surf --version` and read the target release's [release notes](https://github.com/nicobailon/surf-cli/releases) and installation instructions. Inspect source when a packaging change or failure needs explanation.
2. Confirm the executable with `command -v surf` and the global directory with `npm prefix -g`. The package directory should contain the official package rather than a link to a development checkout.
3. Run `npm install -g surf-cli@VERSION`, replacing `VERSION` with the chosen release. Use the same command with the previously recorded version to restore it.
4. Repeat native host registration with `surf install --browser chrome` if the release notes ask for it, the Node or package path changed, or the upgrade starts from a release before 2.26.0, which had a different extension ID. Then reload Surf at `chrome://extensions` so Chrome loads the updated files.
5. Run the verification below. Update the verified version record after a successful upgrade.

The package stays at the same npm location across upgrades. Chrome's displayed extension version comes from `dist/manifest.json`. Since 2.24.0 it matches `surf --version`, and `surf doctor` prints the CLI, native host, and extension versions on one line. After an upgrade from a release before 2.26.0, Chrome lists the copy under the old extension ID as off until the browser restarts.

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
surf session.close surf-install-check
```

Expect the selected CLI version, a passing doctor report, and the Example Domain page text. `session.ensure` opens the page in a Chrome window of its own, and `session.close` closes that window. A `page.text` that runs before the page has loaded fails with "Content script not loaded". Run it again. A passing doctor report checks the connection and registration; the page read checks an actual browser operation.

For a registration failure, compare Chrome's extension ID with the manifest's allowed origins and check that the launcher's Node and host paths exist. For unexpected command behavior, confirm that `surf` resolves to the official global package before investigating upstream changes.

## Agent skill and separate services

The installed package supplies the agent skill in `skills/surf/`. Claude Toolkit's `codex-sync-skills` has that folder as a source and links it into each harness's skills folder, so the skill changes with the package. `surf install` makes the same link at `~/.claude/skills/surf`. After an upgrade, run `pnpm sync:skills -- --check` in Claude Toolkit to confirm the links. The skill isn't edited on this machine.

The fork repository, its OpenAI gateway, the global CloakBrowser package, and `~/.surf` browser data have separate ownership. Surf package upgrades preserve them. TD-041 in `~/references/ai/surf-cli/docs/tech-debt-tracker.md` tracks the gateway's future retirement.
