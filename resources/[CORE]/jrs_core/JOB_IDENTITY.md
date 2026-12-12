# Employment identity requirement

Enabled by default: `Config.JobIdentity.Required = true` in `config/config.lua`.

Every guarded job assignment requires a `jrs_idcard` record for the employee's character ID. An inventory card belonging to someone else does not qualify. Database/export failures deny employment. `unemployed` is allowed without a card so quitting and firing remain possible. Existing jobs are not removed retroactively.

## Central integration

`server/job_identity.lua` loads before core.lua. Trusted server resources can call:

```lua
local allowed, reason = exports.jrs_core:CanAssignCharacterJob(characterId, jobName)
```

`Character.setJob`, legacy/server APIs, the direct SetJob export and server compatibility events enforce the rule. API cache/client success updates only happen after acceptance. Job and job-grade compatibility events are server-only.

## Direct and deferred paths covered

- Multijob: board acquisition, inactive employee hires, rank updates, job activation, offline replacements, and its direct SQL fallback. Explicit core rejection stops fallback. Firing without identity chooses unemployed rather than another saved job.
- Business: online and offline character assignment.
- Stable administration: direct SQL job/rank assignment.
- Doctors: acceptance of offline employment applications and pending employee records, plus normal core assignment.
- Police: recruitment, administration and duty transitions stop before success/equipment side effects when the setter refuses.
- Other existing callers using the core setter inherit the check (including ranch and administration).

New scripts that write employment directly to SQL must call the policy before writing. This does not install database triggers and does not impose an identity requirement on unrelated activity/minigame sessions that never assign a character job.

## Verification and deployment

Run `python tests/test_job_identity.py` from this resource (requires lupa.lua54). Tests cover no identity, foreign identity, valid identity, unavailable SQL, unemployed, changed character, rejected API cache updates, multijob denial fallback, offline business and pending medical hires. Syntax checks cover 16 edited Lua files, with existing RedM hash literals normalized only for the standard-Lua config syntax check.

No live database mutations or server restarts were performed. Restart the full server in a maintenance window to load core and all changed consumers together. Test one hire without identity, issue identity through jrs_idcard, repeat the hire, then verify firing to unemployed. Include offline medical/business hiring and inactive multijob hiring.

Backup of pre-change files: `_jrs/archive/backups/job_identity_20260827_090738` (server root). Newly added files: server/job_identity.lua, tests/test_job_identity.py, this document.
