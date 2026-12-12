# Database installation

For a fresh installation, import [jrscore.sql](jrscore.sql) into your selected
empty UTF-8 database before starting the framework. The consolidated schema
contains framework/resource tables and item/MDT catalogue seeds. It does not
contain player accounts, characters or balances.

The additional legacy SQL files remain for historical reference. Do not import
them after the consolidated base. Resource-level schemas remain alongside their
scripts for standalone setup and documented upgrades.

Back up existing data and use resource-specific migrations when upgrading.
See [installation](../docs/INSTALLATION.md) and [upgrade notes](../docs/UPGRADING.md).
