# Known integration limits

[Pack overview](../README.md) · [Resource directory](RESOURCES.md)

## Core bank-tax integration

The current Core README identifies an income-tax query against
`jrs_bank_users.status`, while the included banking resource uses `bank_users`
without that field. Validate or adapt that optional collection path before
relying on bank collection. Publishing the resources does not migrate balances
or change the tax implementation.

## Administrative horse and wagon grants

The administration resource's permanent grants need a stable provider matching
its configured export contract. The presence of `jrs_stables` alone does not
prove every optional provider call matches. Verify that integration before use.

## Payment boundaries

Lottery, banking and weapon-store transactions coordinate independent persistence
services. A hard crash or ambiguous result can require reconciliation. Follow
each resource's payment-recovery instructions rather than replaying held records.

## Runtime verification

Static source and documentation checks do not execute RedM natives or a live
database. Resource-specific tests and acceptance steps are documented alongside
the source. Check game rendering, appearance, NPC placement and fresh/existing
database flows in your deployment environment.

## Optional identity-card integration

Job identity checks are disabled in the public defaults because an ID-card
issuing resource is not bundled. Install and configure an issuer before enabling
`Config.JobIdentity.Required`. A compatibility table alone cannot issue cards.
