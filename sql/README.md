# Clean database installation

`jrscore.sql` contains the schemas required by the included JRS resources and the
shared item catalog. It contains no player accounts, characters, inventories,
wallet balances, owned weapons, horses, wagons, bans, identity cards or audit
records. No fixed Steam, license or Discord owner is included.

1. Create and select an empty UTF-8 database, or let your installer create one.
2. Import `jrscore.sql` and configure the server's private database connection.
3. Start the supplied resources in their documented dependency order.
4. With `set jrs_first_player_owner 1`, the first accepted account is persisted
   as `owner`. Join the fresh server before allowing public players.

Core records the one-time claim in `jrs_core_bootstrap`. Later accounts retain
normal permissions. A configured txAdmin / ACE owner is also recognized and
persisted without hardcoded account IDs. Set `jrs_first_player_owner` to `0`
to disable first-account ownership while retaining explicit owner access.

This is a fresh-install file, not a cleanup command for a running database.
Importing it into an existing database does not delete existing player records.
For existing servers, apply the resource migrations and preserve your data.
