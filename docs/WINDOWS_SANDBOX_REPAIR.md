# Windows Codex sandbox repair — 2026-12-15

Status: **LOCAL_VERIFIED for default CLI and both live Builder/Reviewer sessions**. Owner explicitly authorized complete repair. Host: Windows 11 build 26300; Codex CLI/managed daemon 0.177.4.

The legacy `elevated` sandbox failed before even `Get-Location` could launch, with `orchestrator_helper_exit_nonzero`. The sandbox log repeatedly reported missing/incompatible sandbox-user marker state. Both legacy sandbox users existed/enabled and the sandbox service was running; absence of the accounts was ruled out. The deeper reason for the legacy-state mismatch is unproven and was not addressed by deleting/recreating accounts or modifying ACLs/firewall rules.

## Applied configuration

In the existing user Codex config, changed `windows.sandbox` from `elevated` to `mxc`; after successful sandbox checks, added root `allow_login_shell = false` to avoid PowerShell profile/registry startup errors inside the sandbox. Parsed TOML comparisons confirmed exactly these intended setting changes. Approval policy and configured file/network permissions were preserved; Windows ExecutionPolicy and user profile scripts were untouched. Commands normally provided only by shell profiles now need their explicit executable path in Codex.

Original configurations were backed up privately under the user's Codex home, outside the repository. Backups can contain private configuration and must never be copied into Git, app assets or logs. No secret values are part of this report. References: [OpenAI Windows sandbox guidance](https://learn.chatgpt.com/docs/windows/windows-sandbox), [allow_login_shell reference](https://learn.chatgpt.com/docs/config-file/config-reference).

## Verification and safe runtime reload

| Check | Actual result |
|---|---|
| One-command explicit MXC probe, without changing saved selection | `MXC_OK`, exit 0 |
| Default CLI after saving MXC, without a backend override | `DEFAULT_SANDBOX_OK`, exit 0 |
| PowerShell reads project in MXC | Correct cwd, PROJECT_CONTEXT.md exists, exit 0 |
| Workspace read/write and attempted unique file creation outside workspace | Workspace PASS, Documents write denied, exit 0; generated probe files cleaned up |
| Managed Codex daemon restart | Exit 0; post-restart default CLI probe exit 0 |
| Existing Builder default exec, no escalation, login:false | DEFAULT_SANDBOX_PASS, exit 0, clean output |
| Existing Reviewer default exec, no escalation, login:false | DEFAULT_SANDBOX_PASS, exit 0, clean output |

Both peer sessions saved checkpoints and yielded before the managed daemon restart. One preexisting Flutter test was hanging at +286 without final result; its exact verified process tree was stopped, while source changes and its log were preserved. That run is **INTERRUPTED**, never PASS. Maintenance did not restart Herdr, Windows, the emulator or the peer TUI panes, change models, or edit application source.

Detailed role checkpoints are local/ignored under `.agents/coordination/`; restart/probe scripts, receipts and the preserved test log are under ignored scratch. All maintenance processes exited. Builder resumes its existing authorized work; Reviewer waits for a stable handoff and agreed check slot. No Cloud/provider call, migration, Git commit/push or phase acceptance occurred.

The lead maintenance turn itself originated with the stale context. A fresh-turn check still failed on Lead despite both peer/default-CLI passes; therefore its remaining stale TUI execution context requires one targeted clean exit/resume of the same saved thread. Reviewer coordinates this after Lead yields idle, preserving the pane/cwd/history/model and other agents. Lead PASS remains pending until its actual default exec probe succeeds after reload. Successful peer/default-CLI evidence does not justify another daemon restart or legacy sandbox cleanup. The operational fix selects the functioning supported sandbox; it does not claim the unused legacy backend was repaired.
