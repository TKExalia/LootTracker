# Working on LootTracker

- Before implementing changes, read [DEVELOPMENT.md](DEVELOPMENT.md) and [CHANGELOG.md](CHANGELOG.md). Start with the workflow constraints, latest handover and newest release entries. Use [README.md](README.md) for expected behavior.
- Follow the existing architecture, coding conventions and WoW Forever compatibility constraints. Keep changes focused on the agreed task.
- Work autonomously through validation and delivery. Ask only when progress genuinely requires user input. Reuse documented findings, search selectively and keep updates concise. Revisit earlier investigations when new evidence warrants it.
- Before committing code changes, run the relevant regression tests using the commands in the [Lua CI workflow](.github/workflows/lua-tests.yml). Report what passed and identify any checks still requiring the game client.
- Follow the existing release conventions. For runtime changes, update the version in `LootTracker.toc` and add a matching entry at the top of [CHANGELOG.md](CHANGELOG.md).
- Keep [DEVELOPMENT.md](DEVELOPMENT.md) current with decisions, verified results, open issues and next steps so a new session can resume without chat history.
- Review the diff and stage only intended changes. Commit and push completed, validated work to `main`, then verify the remote commit. Never force-push or overwrite unrelated changes.
