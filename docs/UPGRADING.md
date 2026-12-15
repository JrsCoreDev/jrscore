# Upgrading

[Pack overview](../README.md) · [Installation](INSTALLATION.md)

1. Back up resource configuration, database and resource KVP data.
2. Read the README for each resource being replaced. Compare configuration
   files and merge your settings into the new defaults.
3. Stop the resource and its active consumers before replacing files. Preserve
   resource names, inventory identifiers and existing ownership/storage keys.
4. Apply only the documented migrations for an existing database. The complete
   SQL file is intended for fresh installation, not automatic live-data migration.
5. Test character load/switch, inventory, saved appearance, language and payment
   flows in a development environment, then restart in dependency order.

## Free Editions

Barber, clothing and weapon stores document their included feature sets.
Replace the previous edition's folder instead of merging old handlers into the
new files. Existing data is not automatically removed just because an editor
or optional feature is absent from the Free Edition.

## Payments and persistence

Core wallets, inventory grants and resource-specific records are separate
systems. Preserve pending-payment evidence and KVP data. Review lottery, banking
and weapon-store reconciliation instructions before retrying an ambiguous payment.

## Deployment configuration

Published configuration omits personal owner and Discord identifiers. Retain
your own private configuration locally. This repository does not include a
production `server.cfg`, database credentials, database backups or player records.

## Version 1.0.2

Replace `jrs_core` with version 2.6.2 while retaining your private configuration.
This fixes repeated `jrs-pad.js` errors when character or inventory NUI pages
load the shared controller before an Arabic catalog is available. No SQL
migration is required for this patch. Restart the server and reconnect clients
to reload shared NUI assets.

## Version 1.0.1

Replace the Core and loading-screen files with their new versions and merge
your private configuration. Core installs `jrs_core_bootstrap` automatically;
the standalone schema is `jrs_core/sql/owner_bootstrap.sql`.

Existing databases retain their users, characters and groups. First-account
bootstrap does not promote a new player on an existing database, even when
`jrs_first_player_owner` is enabled. Do not import a player-data dump or reset
the bootstrap record as an upgrade step. The clean installer contains schemas
and item definitions only; it is not a command to erase an existing database.

To configure Cfx counts, add your own `cfxServerUrl` in the loading-screen
configuration. Leave it empty for native connected-player counts. Keep tokens,
community IDs and credentials in your private settings.
