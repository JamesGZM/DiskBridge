## Summary

Describe the user-visible problem or improvement and the resulting behavior. Link a related issue if applicable.

## Validation

List the checks run and their results:

- [ ] `swift Tools/PrivacyCheck.swift`
- [ ] `swift test`
- [ ] `./scripts/build-app.sh`
- [ ] UI changes verified via `swift run DiskBridge --preview` (attach sanitized screenshots if applicable)

State what was verified and what remains unverified (for example, physical external drive or cold-boot tests).

## Documentation & compatibility

Note any changes to storage format, mount options, CLI flags, settings, or documentation. Remove this section if not applicable.

## Checklist

- [ ] The change is minimal, focused, and keeps zero third-party dependencies.
- [ ] Failure and recovery paths include regression coverage where appropriate.
- [ ] Diff and screenshots contain no personal paths, device UUIDs, credentials, certificates, or local build artifacts.
