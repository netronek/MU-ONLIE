First GR requirement: 75 resets instead of 50.
Run Nastavit75.ps1 for an existing Active reset-system installation.
The script backs up and patches only the Lua policy and the native GR minimum
in both GameServer Command configurations. The original rollback receipt is updated.
Reload Command, then Reload Script in both servers. Do not reset during reloads.
Points remain 300 per reset. GR bases remain 10000 / 20000 / 40000.
Subsequent stages remain 100 / 150 / 200 resets; final points remain 100000.
Full route now requires 525 lifetime resets. Existing counters and stats are unchanged.
Tests passed in PowerShell fixtures and Lua progression checks, including rollback
receipt checks, repeated invocation and protection against later manual edits.
