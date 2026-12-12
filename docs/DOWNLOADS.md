# Downloads

[Overview](../README.md) · [txAdmin installation](TXADMIN.md) · [Manual installation](INSTALLATION.md)

| Choose | Use it for |
| --- | --- |
| **[Latest release ZIP](https://github.com/JrsCoreDev/jrscore/releases/latest/download/jrscore.zip)** | A published, versioned pack for manual installation. |
| **[Install with txAdmin](TXADMIN.md)** | A new server with database and configuration setup. |
| [Release notes and checksums](https://github.com/JrsCoreDev/jrscore/releases/latest) | Changes, the exact version and `SHA256SUMS.txt`. |
| [Development source ZIP](https://github.com/JrsCoreDev/jrscore/archive/refs/heads/main.zip) | Contributions and testing changes that may follow the latest release. |

## ZIP layout

Extract `jrscore.zip`. It contains one `jrscore/` folder with:

```text
jrscore/
  resources/       JRS resources, dependencies and CFX base resources
  sql/jrscore.sql  Fresh-install schemas and item catalog
  server.cfg       Configuration template
  icon.png         Server icon
  recipe/          txAdmin recipe
  docs/            English installation and resource guides
  README.md
```

The archive contains source and resource assets. It does not include FXServer,
private credentials, player accounts, inventory saves or database backups.

## Check the download

Download `SHA256SUMS.txt` from the same release. Compare its `jrscore.zip` entry
with `Get-FileHash jrscore.zip -Algorithm SHA256` on PowerShell, or
`sha256sum jrscore.zip` on Linux. Compare files from the same release.

For an existing server, back up your configuration and data and follow
[Upgrading](UPGRADING.md). A release ZIP is not an automatic data migration.
