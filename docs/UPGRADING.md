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
