# Install with txAdmin

[Overview](../README.md) · [Downloads](DOWNLOADS.md) · [Manual installation](INSTALLATION.md)

## Requirements

- A host or VPS capable of running RedM FXServer and txAdmin.
- A current recommended RedM server artifact, with OneSync enabled.
- A reachable MySQL/MariaDB server. MariaDB 10.11 or newer is recommended.
- An empty database, or permission for txAdmin to create a new database.
- Your own Cfx server registration key and Steam Web API key.

The pack does not include FXServer binaries or a server registration key.
All repository downloads are public; no GitHub account or access token is needed.

## Recipe URL

Copy this raw URL:

```text
https://raw.githubusercontent.com/JrsCoreDev/jrscore/main/recipe/jrscore.yaml
```

## Deployment steps

1. Start FXServer with txAdmin and sign in as the server administrator.
2. Create a new server profile and choose **Remote URL Template** as the deployment type.
3. Paste the recipe URL above and continue. Use a new, empty server data folder.
4. Review the recipe. Enter your Cfx registration key, Steam Web API key and
   database host, port, username and password in txAdmin's setup form.
5. Choose an empty database or allow txAdmin to create one. Run the recipe.
6. Review the generated `server.cfg`, save it and start the server.
7. Join, select a language and create a character. Check inventory, appearance,
   one purchase and administrator access before inviting players.

UI wording can differ between txAdmin versions. Your secrets belong in the
private setup form and local configuration, not in GitHub or support messages.

Current FXServer builds manage public server-listing metadata in the Cfx Portal.
Set your server name, description, tags, locale and icon there. The configuration
template keeps commented examples for older artifacts that still support them.

## What the recipe does

The stable recipe downloads **v1.0.1** from this repository's Releases,
extracts the pack, prepares the selected database, copies resources and guides,
and fills the configuration using txAdmin's setup values. The SQL contains
51 schemas and 2,069 item definitions, with no player records or balances.
The database name is selected by txAdmin; the SQL never switches databases.

The pack contains 14 main JRS resources, their dependencies and the optional
updater. JRS resources start in dependency order. The deploying administrator
receives the supported `group.admin` permissions through txAdmin.

This recipe installs a fixed release so a later source change cannot silently
change the downloaded version. Check [Releases](https://github.com/JrsCoreDev/jrscore/releases) when upgrading.

## Public defaults

The identity-card requirement for assigning jobs is disabled until an ID-card
issuing resource is installed. Core still requires Steam and a Discord
identifier; players should have Steam and Discord running. Loading-screen guild
membership checks remain optional and need your own community configuration.
First-account ownership is enabled for a fresh database: join before public players.
The first accepted account is persisted as `owner`; later accounts are ordinary users.
The claim is one-time and survives restarts. Existing databases do not auto-promote
a new account. txAdmin / ACE owners are also persisted without hardcoded IDs.

## Common setup problems

| Problem | Check |
| --- | --- |
| Download failed | The host must reach GitHub and its release-asset domains over HTTPS. Retry the failed deployment after fixing connectivity. |
| Database connection failed | Verify host, port, credentials, database permissions and remote access rules on the database host. |
| Existing database selected | Cancel and choose an empty database. Follow [Upgrading](UPGRADING.md) for an existing server. |
| Missing Steam key | Enter a valid Steam Web API key when txAdmin requests it. |
| No administrator permissions | Confirm the deploying account has a linked game identifier and that `group.admin` is assigned to it. |

## Remote recipe versus Popular Recipes

The raw URL works through **Remote URL Template**. Inclusion in txAdmin's
**Popular Recipes** menu is managed by the txAdmin maintainers and requires
their review and acceptance. A published recipe URL alone does not add a project
to that menu.

## References

- [Official recipe format](https://github.com/citizenfx/txAdmin/blob/master/docs/recipe.md)
- [Official recipe list and submission guidelines](https://github.com/citizenfx/txAdmin-recipes)
