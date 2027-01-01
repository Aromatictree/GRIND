# Security policy

GRIND is a public beta. Security reports are welcome; the maintainers do not promise that every vulnerability has been found. Do not test other users, their sessions or accounts without their authorization.

## Report a vulnerability

Use GitHub's private vulnerability reporting on the [GRIND security page](https://github.com/Aromatictree/GRIND/security). If it is unavailable, contact the maintainer privately and ask for a secure reporting channel; do not disclose secrets or actionable exploit details in public issues. Share the version, affected component, impact and a minimal synthetic reproduction. Do not attach raw session logs, credentials or personal data.

## Verify a download

Use the official GRIND GitHub release or maintainer's itch.io page. Compare the downloaded installer's or ZIP's SHA-256 with the independent published checksum for the exact version. A checksum detects differences from the published bytes, not malicious code in an authentic build. Use Windows Properties > Digital Signatures or Get-AuthenticodeSignature to check executable signatures. .18 is unsigned; do not bypass system security protections for GRIND. A signed release must identify the verified signing publisher, without asking users to install a private root certificate.

## Release requirements

Record exact source revision, toolchain/dependencies, build commands and output hashes; publish all necessary build and installer source after reviewing for private data. Verify every executable, DLL, script, archive entry, embedded installer payload and resource pack; include source and history secret scans and dependency review. Run regression tests with synthetic data, no real accounts, and no audio. Test the install/update/uninstall in clean Windows and check network/process behavior at rest and for each opt-in integration. Use an independent malware scan, signing and timestamps when available. Publish the remaining limitations honestly. Never publish a new build while a confirmed security blocker remains unresolved.
