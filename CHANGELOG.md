# Changelog

## 1.0.2

- Fix shared NUI controller startup when the host page has no Arabic catalog.
- Supply safe Arabic keyboard labels for missing, null or partial catalogs.
- Pick up translations loaded after the controller script initializes.
- Preserve English/Arabic rendering and the consumer-ready callback.
- Update core to 2.6.2, the stable txAdmin recipe and public Discord defaults.

## 1.0.1

- Clean installation SQL: 51 schemas, 2,069 item definitions, no player data.
- One-time first-account owner registration in a single database transaction.
- Persistent txAdmin / ACE owner recognition and full JRS owner permissions.
- Empty public owner allowlist; no fixed Steam or license accounts.
- Explicit Cfx join-link setting and native counts/capacity on unavailable data.
- Bounded Cfx requests, stale-data handling and automatic recovery.
- Updated English setup/upgrade guides and resource version metadata.

## 1.0.0

First versioned release of the JrsCoreDev resource collection.

- 14 JRS resources with English setup guides and English/Arabic interfaces.
- Stable txAdmin recipe using this repository's published release archive.
- Fresh-install SQL with 50 schemas and all 2,069 item definitions.
- Corrected Arabic item encoding and SQL quote formatting.
- Public startup order, owner access and optional identity-card defaults.
- Clear release downloads, checksums and manual / txAdmin setup guides.

Database import and deployment-file checks are automated. Live RedM rendering,
native behavior and gameplay acceptance still require an in-game check.
