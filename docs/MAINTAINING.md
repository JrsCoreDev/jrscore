# Publishing a release

The asset builder requires Git and Python 3.11 or newer.

1. Update resources and English guides. Add the release changes to `CHANGELOG.md`.
2. Set the new version in `recipe/jrscore.yaml` and its fixed download URL.
3. Commit and push the reviewed changes, then create a matching version tag.
4. Run `python scripts/build-release.py --output ../release-assets` from the
   checkout. It builds the committed tree, not uncommitted local files.
5. Create a GitHub Release for that tag. Upload `jrscore.zip` and `SHA256SUMS.txt`
   from the output directory, write the release notes, then publish it.
6. Check the public ZIP and raw recipe URL before announcing the release.

Keep the asset name `jrscore.zip` in every release. The documented
`releases/latest/download/jrscore.zip` link then continues to work.
The public recipe on `main` selects a specific version; its download URL and
version must agree with an available release.

The fresh-install SQL should contain schemas and item definitions only. Never
publish exported player accounts, wallets, inventories, private settings or
database backups. Verify the schema with a randomly named empty database and
check both English and Arabic item text before publishing.
